"""Build the model input window from live Open-Meteo data (no API key).

Fetches the last `window_size` hours of pollutants (air-quality API) + weather
(forecast API) for every city in one batched request each, then assembles the
``(C, W, F)`` raw tensor in the exact training feature order. Missing values are
forward/back-filled; out-of-range values are clamped later by the scaler.
"""

from __future__ import annotations

import datetime as dt
import logging
from dataclasses import dataclass
from zoneinfo import ZoneInfo

import httpx
import numpy as np

from .inference import Predictor
from .settings import settings

logger = logging.getLogger("model-serving.openmeteo")

# Training base feature -> Open-Meteo variable name.
_AIR_VARS = {
    "PM2.5": "pm2_5",
    "PM10": "pm10",
    "NO2": "nitrogen_dioxide",
    "SO2": "sulphur_dioxide",
    "CO": "carbon_monoxide",
    "O3": "ozone",
}
_WEATHER_VARS = {
    "temperature": "temperature_2m",
    "humidity": "relative_humidity_2m",
}


@dataclass
class WindowResult:
    raw: np.ndarray            # (C, W, F)
    window_end: str            # ISO timestamp of the last window hour (local tz)
    next_hour: str             # ISO timestamp the forecast refers to (window_end + 1h)
    timezone: str
    missing_cities: list[str]  # cities with substantial gaps that were filled


def _ffill_bfill(col: np.ndarray) -> np.ndarray:
    a = col.astype(float).copy()
    last = np.nan
    for i in range(len(a)):
        if np.isnan(a[i]):
            a[i] = last
        else:
            last = a[i]
    nxt = np.nan
    for i in range(len(a) - 1, -1, -1):
        if np.isnan(a[i]):
            a[i] = nxt
        else:
            nxt = a[i]
    a[np.isnan(a)] = 0.0
    return a


def _as_list(payload):
    """Open-Meteo returns a list for multi-coord requests, an object for single."""
    return payload if isinstance(payload, list) else [payload]


def _temporal_row(t: dt.datetime) -> dict[str, float]:
    hour, dow, month = t.hour, t.weekday(), t.month
    return {
        "hour_sin": float(np.sin(2 * np.pi * hour / 24)),
        "hour_cos": float(np.cos(2 * np.pi * hour / 24)),
        "dow_sin": float(np.sin(2 * np.pi * dow / 7)),
        "dow_cos": float(np.cos(2 * np.pi * dow / 7)),
        "month_sin": float(np.sin(2 * np.pi * month / 12)),
        "month_cos": float(np.cos(2 * np.pi * month / 12)),
    }


async def _fetch(client: httpx.AsyncClient, url: str, params: dict) -> list:
    last_exc: Exception | None = None
    for attempt in range(1, settings.http_retries + 1):
        try:
            r = await client.get(url, params=params, timeout=settings.http_timeout_s)
            r.raise_for_status()
            return _as_list(r.json())
        except Exception as exc:  # noqa: BLE001
            last_exc = exc
            logger.warning("Open-Meteo fetch failed (attempt %d/%d): %s", attempt, settings.http_retries, exc)
    raise RuntimeError(f"Open-Meteo request failed after {settings.http_retries} attempts: {last_exc}")


async def build_window(predictor: Predictor, client: httpx.AsyncClient) -> WindowResult:
    cities = predictor.cities
    W = predictor.window_size
    feature_cols = predictor.feature_cols

    lats = ",".join(str(predictor.city_coords[c][0]) for c in cities)
    lons = ",".join(str(predictor.city_coords[c][1]) for c in cities)
    tz = settings.timezone

    air_params = {
        "latitude": lats,
        "longitude": lons,
        "hourly": ",".join(_AIR_VARS.values()),
        "past_days": 4,
        "forecast_days": 1,
        "timezone": tz,
    }
    weather_params = {
        "latitude": lats,
        "longitude": lons,
        "hourly": ",".join(_WEATHER_VARS.values()),
        "past_days": 4,
        "forecast_days": 1,
        "timezone": tz,
    }

    air = await _fetch(client, settings.open_meteo_air_url, air_params)
    weather = await _fetch(client, settings.open_meteo_weather_url, weather_params)

    if len(air) != len(cities) or len(weather) != len(cities):
        raise RuntimeError(
            f"Open-Meteo returned {len(air)} air / {len(weather)} weather entries "
            f"for {len(cities)} cities"
        )

    # Shared hourly grid (identical across cities for the same tz/params).
    times = [dt.datetime.fromisoformat(t) for t in air[0]["hourly"]["time"]]
    now_local = dt.datetime.now(ZoneInfo(tz)).replace(minute=0, second=0, microsecond=0, tzinfo=None)
    valid = [i for i, t in enumerate(times) if t <= now_local]
    if len(valid) < W:
        valid = list(range(len(times)))  # degrade: use whatever we have
    sel = valid[-W:]
    sel_times = [times[i] for i in sel]

    temporal = [_temporal_row(t) for t in sel_times]
    F = len(feature_cols)
    C = len(cities)
    raw = np.zeros((C, W, F), dtype=np.float64)
    missing: list[str] = []

    for ci in range(C):
        air_h = air[ci]["hourly"]
        wx_h = weather[ci]["hourly"]
        city_missing = False
        for fj, col in enumerate(feature_cols):
            if col in _AIR_VARS:
                series = np.asarray(air_h.get(_AIR_VARS[col], [None] * len(times)), dtype=float)
            elif col in _WEATHER_VARS:
                series = np.asarray(wx_h.get(_WEATHER_VARS[col], [None] * len(times)), dtype=float)
            else:
                # temporal feature
                raw[ci, :, fj] = [temporal[k][col] for k in range(W)]
                continue
            picked = series[sel]
            if np.isnan(picked).mean() > 0.5:
                city_missing = True
            raw[ci, :, fj] = _ffill_bfill(picked)
        if city_missing:
            missing.append(cities[ci])

    window_end = sel_times[-1]
    return WindowResult(
        raw=raw,
        window_end=window_end.isoformat(),
        next_hour=(window_end + dt.timedelta(hours=1)).isoformat(),
        timezone=tz,
        missing_cities=missing,
    )
