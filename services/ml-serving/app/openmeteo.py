"""Build the (C, W, F) model input window from live Open-Meteo data.

Fetches recent hourly air-quality + weather for every city (in the metadata
city order), assembles the 8 base features and the 6 cyclical temporal features
exactly as in training, and returns the most recent W-hour window.
"""

from __future__ import annotations

import datetime as dt
import math
from dataclasses import dataclass

import httpx
import numpy as np

from .inference import Predictor
from . import settings

# Open-Meteo variable name -> base feature name
_AIR_VARS = {
    "pm2_5": "PM2.5",
    "pm10": "PM10",
    "nitrogen_dioxide": "NO2",
    "sulphur_dioxide": "SO2",
    "carbon_monoxide": "CO",
    "ozone": "O3",
}
_WEATHER_VARS = {
    "temperature_2m": "temperature",
    "relative_humidity_2m": "humidity",
}


@dataclass
class WindowResult:
    raw: np.ndarray            # (C, W, F)
    times: list[str]           # W timestamps (latest window)
    asof: str                  # last timestamp used


def _ffill_bfill(col: np.ndarray) -> np.ndarray:
    """Forward then backward fill NaNs in a 1-D array; 0 if all NaN."""
    n = len(col)
    out = col.astype(np.float64).copy()
    last = np.nan
    for i in range(n):
        if math.isnan(out[i]):
            out[i] = last
        else:
            last = out[i]
    nxt = np.nan
    for i in range(n - 1, -1, -1):
        if math.isnan(out[i]):
            out[i] = nxt
        else:
            nxt = out[i]
    out[np.isnan(out)] = 0.0
    return out


def _temporal_row(t: dt.datetime) -> dict[str, float]:
    """Cyclical temporal features matching src/data/preprocessing.add_temporal_features."""
    hour = t.hour
    dow = t.weekday()        # Monday=0 .. Sunday=6 (== pandas dayofweek)
    month = t.month
    return {
        "hour_sin": math.sin(2 * math.pi * hour / 24),
        "hour_cos": math.cos(2 * math.pi * hour / 24),
        "dow_sin": math.sin(2 * math.pi * dow / 7),
        "dow_cos": math.cos(2 * math.pi * dow / 7),
        "month_sin": math.sin(2 * math.pi * month / 12),
        "month_cos": math.cos(2 * math.pi * month / 12),
    }


async def _get_json(client: httpx.AsyncClient, url: str, params: dict) -> object:
    last_exc = None
    for _ in range(max(1, settings.HTTP_RETRIES)):
        try:
            r = await client.get(url, params=params, timeout=settings.HTTP_TIMEOUT)
            r.raise_for_status()
            return r.json()
        except Exception as exc:  # noqa: BLE001
            last_exc = exc
    raise RuntimeError(f"Open-Meteo request failed: {url}: {last_exc}")


def _as_list(payload: object) -> list:
    """Open-Meteo returns a list for multi-location, a dict for single."""
    if isinstance(payload, list):
        return payload
    return [payload]


async def build_window(predictor: Predictor, client: httpx.AsyncClient) -> WindowResult:
    coords = predictor.city_coords
    lats = ",".join(str(c["lat"]) for c in coords)
    lons = ",".join(str(c["lon"]) for c in coords)
    W = predictor.window_size
    base_cols = predictor.base_feature_cols
    temporal_cols = predictor.temporal_cols
    F = predictor.num_features
    C = len(predictor.cities)

    air = _as_list(await _get_json(client, settings.OPEN_METEO_AIR_URL, {
        "latitude": lats, "longitude": lons,
        "hourly": ",".join(_AIR_VARS.keys()),
        "timezone": settings.TIMEZONE,
        "past_days": 4, "forecast_days": 1,
    }))
    wx = _as_list(await _get_json(client, settings.OPEN_METEO_WEATHER_URL, {
        "latitude": lats, "longitude": lons,
        "hourly": ",".join(_WEATHER_VARS.keys()),
        "timezone": settings.TIMEZONE,
        "past_days": 4, "forecast_days": 1,
    }))

    if len(air) != C or len(wx) != C:
        raise RuntimeError(
            f"Open-Meteo returned {len(air)} air / {len(wx)} weather entries, expected {C}")

    now = dt.datetime.now()
    raw = np.zeros((C, W, F), dtype=np.float32)
    window_times: list[str] = []

    for ci in range(C):
        ah = air[ci]["hourly"]
        wh = wx[ci]["hourly"]
        a_time = ah["time"]
        w_time = wh["time"]

        # index weather by timestamp for alignment with air timeline
        w_idx = {t: j for j, t in enumerate(w_time)}

        # last index whose hour is not in the future and has a pm2_5 value
        last = None
        for j in range(len(a_time) - 1, -1, -1):
            ts = dt.datetime.fromisoformat(a_time[j])
            if ts <= now and ah["pm2_5"][j] is not None:
                last = j
                break
        if last is None:
            last = len(a_time) - 1
        start = max(0, last - W + 1)
        idxs = list(range(start, last + 1))
        # left-pad by repeating earliest if not enough history
        while len(idxs) < W:
            idxs.insert(0, idxs[0])

        sel_times = [a_time[j] for j in idxs]
        if ci == 0:
            window_times = sel_times

        # base features
        col_arrays = {}
        for ov, feat in _AIR_VARS.items():
            vals = np.array([ah[ov][j] if ah[ov][j] is not None else np.nan for j in idxs],
                            dtype=np.float64)
            col_arrays[feat] = _ffill_bfill(vals)
        for ov, feat in _WEATHER_VARS.items():
            vals = np.array(
                [wh[ov][w_idx[t]] if t in w_idx and wh[ov][w_idx[t]] is not None else np.nan
                 for t in sel_times], dtype=np.float64)
            col_arrays[feat] = _ffill_bfill(vals)

        for fi, feat in enumerate(base_cols):
            raw[ci, :, fi] = col_arrays[feat]

        # temporal features
        for wi, ts in enumerate(sel_times):
            trow = _temporal_row(dt.datetime.fromisoformat(ts))
            for k, feat in enumerate(temporal_cols):
                raw[ci, wi, len(base_cols) + k] = trow[feat]

    return WindowResult(raw=raw, times=window_times, asof=window_times[-1] if window_times else "")
