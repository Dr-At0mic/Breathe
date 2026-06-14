#!/usr/bin/env python
"""
Live model accuracy — NOT the training dataset.

Protocol
--------
1. Fetch live hourly air + weather from Open-Meteo (last ~52 h, all 29 cities).
2. Build the 48-step input window whose **last row is 2 hours before now** (T-2h).
3. Run ONNX student → predicts the **next hour** (T-1h): PM2.5, PM10, NO2.
4. Compare predictions against:
   - **Current** Open-Meteo readings at **now** (T) — what the user asked for.
   - **Aligned** readings at T-1h (fair 1-step-ahead baseline).

Run from repo root or model-serving/:
  python scripts/live_accuracy_2h.py
"""

from __future__ import annotations

import asyncio
import datetime as dt
import json
import math
import os
import sys

import httpx
import numpy as np

# Allow importing app package when run from scripts/
_ROOT = os.path.dirname(os.path.dirname(os.path.abspath(__file__)))
sys.path.insert(0, _ROOT)

from app.inference import Predictor  # noqa: E402
from app.openmeteo import _AIR_VARS, _WEATHER_VARS, _ffill_bfill, _temporal_row  # noqa: E402
from app import settings  # noqa: E402

ARTIFACTS = os.environ.get("ARTIFACTS_DIR", os.path.join(_ROOT, "artifacts"))
LAG_HOURS = int(os.environ.get("EVAL_LAG_HOURS", "2"))
TARGETS = ["PM2.5", "PM10", "NO2"]


def _metrics(pred: np.ndarray, actual: np.ndarray) -> dict:
    pred = np.asarray(pred, dtype=float)
    actual = np.asarray(actual, dtype=float)
    mask = np.isfinite(pred) & np.isfinite(actual) & (actual >= 0)
    if mask.sum() == 0:
        return {"n": 0}
    p, a = pred[mask], actual[mask]
    err = p - a
    mae = float(np.abs(err).mean())
    rmse = float(np.sqrt((err ** 2).mean()))
    ss_res = float(((a - p) ** 2).sum())
    ss_tot = float(((a - a.mean()) ** 2).sum())
    r2 = float(1 - ss_res / ss_tot) if ss_tot > 1e-9 else float("nan")
    mape = float((np.abs(err) / np.maximum(a, 1.0)).mean() * 100)
    return {"n": int(mask.sum()), "mae": mae, "rmse": rmse, "r2": r2, "mape_pct": mape}


async def _fetch_multi(client: httpx.AsyncClient, url: str, lats: str, lons: str,
                       hourly: str, past_hours: int = 54) -> list:
    params = {
        "latitude": lats, "longitude": lons,
        "hourly": hourly,
        "timezone": settings.TIMEZONE,
        "past_hours": past_hours,
        "forecast_hours": 1,
    }
    r = await client.get(url, params=params, timeout=60)
    r.raise_for_status()
    data = r.json()
    return data if isinstance(data, list) else [data]


def _build_window_at_lag(
    predictor: Predictor,
    air_list: list,
    wx_list: list,
    lag_hours: int,
) -> tuple[np.ndarray, list[str], str, str]:
    """Build (C,W,F) raw window ending at now-lag_hours; return time labels."""
    C = len(predictor.cities)
    W = predictor.window_size
    F = predictor.num_features
    base_cols = predictor.base_feature_cols
    temporal_cols = predictor.temporal_cols
    now = dt.datetime.now().astimezone()
    # truncate to hour
    now = now.replace(minute=0, second=0, microsecond=0)

    raw = np.zeros((C, W, F), dtype=np.float32)
    end_label = ""
    pred_for_label = ""

    for ci in range(C):
        ah = air_list[ci]["hourly"]
        wh = wx_list[ci]["hourly"]
        times = ah["time"]
        w_idx = {t: j for j, t in enumerate(wh["time"])}

        # find index for now - lag_hours
        target_end = now - dt.timedelta(hours=lag_hours)
        end_i = None
        for j in range(len(times) - 1, -1, -1):
            ts = dt.datetime.fromisoformat(times[j])
            if ts.tzinfo is None:
                ts = ts.replace(tzinfo=now.tzinfo)
            if ts <= target_end and ah["pm2_5"][j] is not None:
                end_i = j
                break
        if end_i is None:
            end_i = len(times) - 1 - lag_hours

        start_i = max(0, end_i - W + 1)
        idxs = list(range(start_i, end_i + 1))
        while len(idxs) < W:
            idxs.insert(0, idxs[0])

        sel_times = [times[j] for j in idxs]
        if ci == 0:
            end_label = sel_times[-1]
            pred_for_label = times[min(end_i + 1, len(times) - 1)]

        col_arrays = {}
        for ov, feat in _AIR_VARS.items():
            vals = np.array(
                [ah[ov][j] if ah[ov][j] is not None else np.nan for j in idxs],
                dtype=np.float64,
            )
            col_arrays[feat] = _ffill_bfill(vals)
        for ov, feat in _WEATHER_VARS.items():
            vals = np.array(
                [wh[ov][w_idx[t]] if t in w_idx and wh[ov][w_idx[t]] is not None else np.nan
                 for t in sel_times],
                dtype=np.float64,
            )
            col_arrays[feat] = _ffill_bfill(vals)

        for fi, feat in enumerate(base_cols):
            raw[ci, :, fi] = col_arrays[feat]

        for wi, ts in enumerate(sel_times):
            trow = _temporal_row(dt.datetime.fromisoformat(ts))
            for k, feat in enumerate(temporal_cols):
                raw[ci, wi, len(base_cols) + k] = trow[feat]

    return raw, sel_times if C else [], end_label, pred_for_label


def _actual_at_time(air_list: list, cities: list[str], time_label: str) -> dict[str, np.ndarray]:
    """Per-city actual PM2.5/PM10/NO2 at a given ISO hour string."""
    out = {t: np.zeros(len(cities)) for t in TARGETS}
    for ci, city in enumerate(cities):
        ah = air_list[ci]["hourly"]
        times = ah["time"]
        try:
            j = times.index(time_label)
        except ValueError:
            # nearest hour
            j = len(times) - 1
        mapping = {"PM2.5": "pm2_5", "PM10": "pm10", "NO2": "nitrogen_dioxide"}
        for tgt, ov in mapping.items():
            v = ah[ov][j]
            out[tgt][ci] = float(v) if v is not None else math.nan
    return out


async def run_eval() -> dict:
    predictor = Predictor(ARTIFACTS)
    coords = predictor.city_coords
    lats = ",".join(str(c["lat"]) for c in coords)
    lons = ",".join(str(c["lon"]) for c in coords)

    async with httpx.AsyncClient(headers={"User-Agent": "breathe-live-eval/1.0"}) as client:
        air = await _fetch_multi(
            client, settings.OPEN_METEO_AIR_URL, lats, lons, ",".join(_AIR_VARS.keys())
        )
        wx = await _fetch_multi(
            client, settings.OPEN_METEO_WEATHER_URL, lats, lons, ",".join(_WEATHER_VARS.keys())
        )

    raw, _, window_end, pred_for = _build_window_at_lag(predictor, air, wx, LAG_HOURS)
    result = predictor.predict_from_raw(raw)
    pred_phys = result["physical"]  # (C, 3)

    now = dt.datetime.now().astimezone().replace(minute=0, second=0, microsecond=0)
    now_label = now.strftime("%Y-%m-%dT%H:00")
    pred_label = pred_for if pred_for else (now - dt.timedelta(hours=LAG_HOURS - 1)).strftime("%Y-%m-%dT%H:00")

    actual_now = _actual_at_time(air, predictor.cities, now_label)
    actual_pred_h = _actual_at_time(air, predictor.cities, pred_label)

    per_city = []
    for ci, city in enumerate(predictor.cities):
        per_city.append({
            "city": city,
            "predicted_pm25": round(float(pred_phys[ci, 0]), 2),
            "predicted_pm10": round(float(pred_phys[ci, 1]), 2),
            "predicted_no2": round(float(pred_phys[ci, 2]), 2),
            "actual_now_pm25": round(float(actual_now["PM2.5"][ci]), 2) if np.isfinite(actual_now["PM2.5"][ci]) else None,
            "actual_now_pm10": round(float(actual_now["PM10"][ci]), 2) if np.isfinite(actual_now["PM10"][ci]) else None,
            "actual_now_no2": round(float(actual_now["NO2"][ci]), 2) if np.isfinite(actual_now["NO2"][ci]) else None,
            "actual_at_pred_hour_pm25": round(float(actual_pred_h["PM2.5"][ci]), 2) if np.isfinite(actual_pred_h["PM2.5"][ci]) else None,
        })

    summary = {
        "evaluated_at": dt.datetime.now().isoformat(),
        "lag_hours": LAG_HOURS,
        "window_end": window_end,
        "model_predicts_for_hour": pred_label,
        "actual_current_hour": now_label,
        "model_version": predictor.model_version,
        "note": (
            f"Input window ends {LAG_HOURS}h before now. Model outputs 1-step-ahead "
            f"(~{pred_label}). 'vs_current' compares that prediction to readings at {now_label}."
        ),
        "vs_current": {
            tgt: _metrics(pred_phys[:, i], actual_now[tgt])
            for i, tgt in enumerate(TARGETS)
        },
        "vs_current_overall": _metrics(
            pred_phys.reshape(-1), np.stack([actual_now[t] for t in TARGETS], axis=1).reshape(-1)
        ),
        "vs_aligned_1step": {
            tgt: _metrics(pred_phys[:, i], actual_pred_h[tgt])
            for i, tgt in enumerate(TARGETS)
        },
        "cities": per_city,
    }
    return summary


def main() -> None:
    if hasattr(sys.stdout, "reconfigure"):
        sys.stdout.reconfigure(encoding="utf-8", errors="replace")
    out = asyncio.run(run_eval())
    print(json.dumps(out, indent=2))
    # human summary
    print("\n=== LIVE 2h-LAG ACCURACY (Open-Meteo, not training data) ===")
    print(f"Window ends: {out['window_end']}  |  Predicts for: {out['model_predicts_for_hour']}")
    print(f"Compared to CURRENT hour: {out['actual_current_hour']}\n")
    for tgt in TARGETS:
        m = out["vs_current"][tgt]
        if m.get("n"):
            print(f"  {tgt:6} vs CURRENT  MAE={m['mae']:.2f}  RMSE={m['rmse']:.2f}  R²={m['r2']:.3f}  MAPE={m['mape_pct']:.1f}%")
    o = out["vs_current_overall"]
    if o.get("n"):
        print(f"  {'ALL':6} vs CURRENT  MAE={o['mae']:.2f}  RMSE={o['rmse']:.2f}  R²={o['r2']:.3f}  MAPE={o['mape_pct']:.1f}%")
    print("\n  (Fair 1-step baseline vs actual at predicted hour:)")
    for tgt in TARGETS:
        m = out["vs_aligned_1step"][tgt]
        if m.get("n"):
            print(f"  {tgt:6} vs T-1h     MAE={m['mae']:.2f}  RMSE={m['rmse']:.2f}  R²={m['r2']:.3f}")


if __name__ == "__main__":
    main()
