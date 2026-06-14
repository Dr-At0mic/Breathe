"""
scripts/build_cities.py
=======================
Phase 9.0 — national-coverage data ingestion (vayu-raw strategy).

Builds the 29-city training dataset under ``data/raw/<city>.csv`` with the schema
the training pipeline expects:

    datetime, PM2.5, PM10, NO2, SO2, CO, O3, temperature, humidity

Source
------
* Pollutants + humidity: HuggingFace dataset ``rachitgoyell/vayu-raw``
  (single file ``aqi_india_38cols_knn_final.csv``, hourly, 29 Indian cities,
  2022-08 → 2025-11). Cached locally at ``data/vayu_raw.csv``.
* temperature: the vayu file has no air temperature, only dew point. We fetch
  real hourly ERA5 ``temperature_2m`` from the Open-Meteo archive API per city.
  With ``--skip-temperature`` we instead derive it from dew point + relative
  humidity via the inverse Magnus formula (no network needed).

Usage
-----
    inv data-cities                       # full build (ERA5 temperature)
    python scripts/build_cities.py --skip-temperature
    python scripts/build_cities.py --min-coverage 0.5
"""

from __future__ import annotations

import argparse
import math
import os
import sys
import time

import numpy as np
import pandas as pd
import requests

HF_URL = ("https://huggingface.co/datasets/rachitgoyell/vayu-raw/"
          "resolve/main/aqi_india_38cols_knn_final.csv")
CACHE = os.path.join("data", "vayu_raw.csv")
RAW_DIR = os.path.join("data", "raw")
ARCHIVE_API = "https://archive-api.open-meteo.com/v1/archive"

# vayu column -> training schema column
COLMAP = {
    "pm2_5_ugm3": "PM2.5",
    "pm10_ugm3":  "PM10",
    "no2_ugm3":   "NO2",
    "so2_ugm3":   "SO2",
    "co_ugm3":    "CO",
    "o3_ugm3":    "O3",
    "humidity_percent": "humidity",
}
OUT_COLS = ["PM2.5", "PM10", "NO2", "SO2", "CO", "O3", "temperature", "humidity"]


def download_source() -> None:
    if os.path.exists(CACHE) and os.path.getsize(CACHE) > 10_000_000:
        print(f"[build-cities] Using cached source: {CACHE} "
              f"({os.path.getsize(CACHE)//(1024*1024)} MB)")
        return
    os.makedirs("data", exist_ok=True)
    print(f"[build-cities] Downloading vayu-raw → {CACHE} ...")
    for attempt in range(3):
        try:
            r = requests.get(HF_URL, stream=True, timeout=120)
            r.raise_for_status()
            with open(CACHE, "wb") as f:
                for chunk in r.iter_content(1 << 20):
                    if chunk:
                        f.write(chunk)
            print(f"[build-cities] Downloaded {os.path.getsize(CACHE)//(1024*1024)} MB")
            return
        except Exception as e:  # noqa: BLE001
            print(f"  download attempt {attempt+1} failed: {e}")
            time.sleep(3)
    raise SystemExit("Failed to download vayu-raw after 3 attempts")


def magnus_temperature(dew_c: pd.Series, rh_pct: pd.Series) -> pd.Series:
    """Inverse Magnus formula: recover air temperature (°C) from dew point + RH."""
    a, b = 17.625, 243.04
    rh = rh_pct.clip(lower=1.0, upper=100.0) / 100.0
    gamma = (a * dew_c) / (b + dew_c) - np.log(rh)
    return (b * gamma) / (a - gamma)


def fetch_era5_temperature(lat: float, lon: float,
                           start: str, end: str) -> pd.Series:
    """Hourly ERA5 temperature_2m from Open-Meteo archive, indexed by local time."""
    params = {
        "latitude": lat,
        "longitude": lon,
        "start_date": start,
        "end_date": end,
        "hourly": "temperature_2m",
        "timezone": "Asia/Kolkata",
    }
    for attempt in range(4):
        try:
            r = requests.get(ARCHIVE_API, params=params, timeout=90)
            r.raise_for_status()
            j = r.json()["hourly"]
            idx = pd.to_datetime(j["time"])
            return pd.Series(j["temperature_2m"], index=idx, dtype="float64")
        except Exception as e:  # noqa: BLE001
            print(f"    ERA5 attempt {attempt+1} failed ({lat},{lon}): {e}")
            time.sleep(2 + attempt * 2)
    print(f"    WARNING: ERA5 unavailable for ({lat},{lon}); leaving temperature NaN")
    return pd.Series(dtype="float64")


def build(min_coverage: float, skip_temperature: bool) -> None:
    download_source()
    os.makedirs(RAW_DIR, exist_ok=True)

    print("[build-cities] Reading source CSV (this may take a minute) ...")
    usecols = ["city", "latitude", "longitude", "datetime", "dew_point_c"] + list(COLMAP.keys())
    df = pd.read_csv(CACHE, usecols=usecols)
    df = df.dropna(subset=["city", "datetime"])
    df["datetime"] = pd.to_datetime(df["datetime"])

    cities = sorted(df["city"].unique())
    print(f"[build-cities] {len(cities)} cities, {len(df):,} rows "
          f"({df['datetime'].min()} → {df['datetime'].max()})")

    summary = []
    kept = []
    for city in cities:
        sub = df[df["city"] == city].sort_values("datetime").set_index("datetime")
        lat = float(sub["latitude"].iloc[0])
        lon = float(sub["longitude"].iloc[0])

        out = sub.rename(columns=COLMAP)[[c for c in OUT_COLS if c != "temperature"]].copy()

        # PM2.5 coverage gate
        cov = out["PM2.5"].notna().mean()

        # temperature
        if skip_temperature:
            out["temperature"] = magnus_temperature(sub["dew_point_c"], sub["humidity_percent"])
            tsrc = "magnus"
        else:
            start = sub.index.min().strftime("%Y-%m-%d")
            end = sub.index.max().strftime("%Y-%m-%d")
            era5 = fetch_era5_temperature(lat, lon, start, end)
            if len(era5):
                out["temperature"] = era5.reindex(out.index)
                # fall back to Magnus for any gaps
                gap = out["temperature"].isna()
                if gap.any():
                    out.loc[gap, "temperature"] = magnus_temperature(
                        sub["dew_point_c"], sub["humidity_percent"]
                    )[gap]
                tsrc = "era5"
            else:
                out["temperature"] = magnus_temperature(sub["dew_point_c"], sub["humidity_percent"])
                tsrc = "magnus(fallback)"

        out = out[OUT_COLS]
        out.index.name = "datetime"

        if cov < min_coverage:
            print(f"  - {city:<20} coverage={cov:.2f} < {min_coverage} → DROPPED")
            summary.append((city, lat, lon, len(out), cov, tsrc, "dropped"))
            continue

        path = os.path.join(RAW_DIR, f"{city}.csv")
        out.to_csv(path)
        kept.append((city, lat, lon))
        summary.append((city, lat, lon, len(out), cov, tsrc, "kept"))
        print(f"  ✓ {city:<20} rows={len(out):>6} cov={cov:.2f} temp={tsrc} → {path}")

    print("\n[build-cities] Summary:")
    print(f"  kept {len(kept)} / {len(cities)} cities")

    # Print a config-ready cities block for reference.
    print("\n# --- config.yaml cities block (reference) ---")
    for city, lat, lon in kept:
        print(f'    - name: "{city.title()}"')
        print(f"      lat: {lat}")
        print(f"      lon: {lon}")


def main() -> None:
    ap = argparse.ArgumentParser(description="Phase 9.0 — build 29-city dataset")
    ap.add_argument("--min-coverage", type=float, default=0.5,
                    help="Drop cities with PM2.5 non-missing fraction below this")
    ap.add_argument("--skip-temperature", action="store_true",
                    help="Use dew-point/Magnus proxy instead of Open-Meteo ERA5")
    args = ap.parse_args()
    build(args.min_coverage, args.skip_temperature)


if __name__ == "__main__":
    if hasattr(sys.stdout, "reconfigure"):
        sys.stdout.reconfigure(encoding="utf-8", errors="replace")
    main()
