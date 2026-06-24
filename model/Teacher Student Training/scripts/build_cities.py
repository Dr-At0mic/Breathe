"""
scripts/build_cities.py
=======================
Phase 9.0 — national-coverage data ingestion (vayu-only strategy).

Builds per-city hourly CSVs in the pipeline schema from a single clean,
feature-rich source (HuggingFace ``rachitgoyell/vayu-raw``), and fills the one
missing input feature (temperature) with real Open-Meteo ERA5 reanalysis.

Source
------
  rachitgoyell/vayu-raw : aqi_india_38cols_knn_final.csv
    29 cities, hourly, 2022-08-05 -> 2025-11-26, ~99.5% coverage, KNN-imputed.
    Provides: pm2_5, pm10, no2, so2, co, o3 (ugm3), humidity_percent, lat/lon.
  Open-Meteo ERA5 archive (no key) : hourly temperature_2m per city.

Output
------
  data/raw/<city>.csv  with columns:
    datetime, PM2.5, PM10, NO2, SO2, CO, O3, temperature, humidity
  (exactly the schema src/data/preprocessing.py:BASE_FEATURE_COLS expects.)

This script is ADDITIVE — it does not modify the existing download/merge
scripts. It overwrites data/raw/*.csv with the new 29-city set when run.

Usage
-----
  inv data-cities                       (recommended; see tasks.py)
  python scripts/build_cities.py
  python scripts/build_cities.py --skip-temperature   (use dew-point proxy)
  python scripts/build_cities.py --min-coverage 0.5
"""

from __future__ import annotations

import argparse
import sys
import time
from pathlib import Path

import numpy as np
import pandas as pd
import urllib.request
import urllib.error
import json

PROJECT_ROOT = Path(__file__).resolve().parent.parent
RAW_DIR = PROJECT_ROOT / "data" / "raw"
CACHE_DIR = PROJECT_ROOT / "data" / "cache"
VAYU_DIR = CACHE_DIR / "vayu"
ERA5_DIR = CACHE_DIR / "era5"
VAYU_FILE = VAYU_DIR / "aqi_india_38cols_knn_final.csv"
VAYU_URL = (
    "https://huggingface.co/datasets/rachitgoyell/vayu-raw/"
    "resolve/main/aqi_india_38cols_knn_final.csv"
)

# Output schema expected by the preprocessing pipeline.
OUT_COLS = ["PM2.5", "PM10", "NO2", "SO2", "CO", "O3", "temperature", "humidity"]

# vayu source column -> pipeline column (temperature handled separately).
VAYU_MAP = {
    "pm2_5_ugm3": "PM2.5",
    "pm10_ugm3": "PM10",
    "no2_ugm3": "NO2",
    "so2_ugm3": "SO2",
    "co_ugm3": "CO",
    "o3_ugm3": "O3",
    "humidity_percent": "humidity",
}

# Title-case display names for cities; ranchi lat is missing in the source.
RANCHI_LATLON = (23.3441, 85.3096)


# ── Step 0: ensure source CSV is present ────────────────────────────────────

def ensure_vayu() -> pd.DataFrame:
    VAYU_DIR.mkdir(parents=True, exist_ok=True)
    if not VAYU_FILE.exists():
        print(f"  Downloading vayu source -> {VAYU_FILE} ...")
        urllib.request.urlretrieve(VAYU_URL, VAYU_FILE)
    size_mb = VAYU_FILE.stat().st_size / 1024 / 1024
    print(f"  vayu source: {VAYU_FILE.name} ({size_mb:.1f} MB)")
    df = pd.read_csv(VAYU_FILE, low_memory=False)
    df["datetime"] = pd.to_datetime(df["datetime"], errors="coerce")
    df = df.dropna(subset=["datetime"])
    return df


# ── Step 1: Open-Meteo ERA5 hourly temperature per city ─────────────────────

def fetch_era5_temperature(
    city: str, lat: float, lon: float, start: str, end: str
) -> pd.Series | None:
    """Return an hourly temperature_2m Series (IST-local naive index), cached."""
    ERA5_DIR.mkdir(parents=True, exist_ok=True)
    cache = ERA5_DIR / f"{city}.csv"
    if cache.exists():
        s = pd.read_csv(cache, index_col=0, parse_dates=True)["temperature"]
        s.index = pd.to_datetime(s.index)
        return s

    url = (
        "https://archive-api.open-meteo.com/v1/archive"
        f"?latitude={lat}&longitude={lon}"
        f"&start_date={start}&end_date={end}"
        "&hourly=temperature_2m&timezone=Asia%2FKolkata"
    )
    for attempt in range(3):
        try:
            with urllib.request.urlopen(url, timeout=120) as resp:
                payload = json.loads(resp.read().decode())
            hourly = payload["hourly"]
            idx = pd.to_datetime(hourly["time"])
            s = pd.Series(hourly["temperature_2m"], index=idx, name="temperature")
            s.to_frame().to_csv(cache)
            return s
        except (urllib.error.URLError, KeyError, TimeoutError) as e:
            wait = 3 * (attempt + 1)
            print(f"    [{city}] ERA5 attempt {attempt + 1} failed ({e}); retry in {wait}s")
            time.sleep(wait)
    print(f"    [{city}] ERA5 fetch FAILED — temperature will be NaN")
    return None


def magnus_temperature(dew_c: pd.Series, rh_pct: pd.Series) -> pd.Series:
    """Approximate air temperature from dew point + relative humidity (Magnus)."""
    a, b = 17.625, 243.04
    rh = rh_pct.clip(1, 100) / 100.0
    gamma = (a * dew_c) / (b + dew_c)
    # invert: Td = b*g/(a-g) with g = a*T/(b+T) + ln(rh)  ->  solve for T
    g = gamma - np.log(rh)
    t = (b * g) / (a - g)
    return t


# ── Step 2: build one city ──────────────────────────────────────────────────

def build_city(
    name: str,
    sub: pd.DataFrame,
    use_era5: bool,
    span: tuple[str, str],
) -> tuple[pd.DataFrame, dict]:
    sub = sub.sort_values("datetime").drop_duplicates("datetime")
    out = pd.DataFrame(index=pd.DatetimeIndex(sub["datetime"], name="datetime"))

    for src, dst in VAYU_MAP.items():
        out[dst] = pd.to_numeric(sub[src].values, errors="coerce")

    # 999 sentinel -> NaN (rare in KNN-final, but be safe)
    out = out.replace(999, np.nan)

    # temperature
    temp_source = "none"
    if use_era5:
        lat = sub["latitude"].iloc[0]
        lon = sub["longitude"].iloc[0]
        if name == "ranchi" and (pd.isna(lat) or pd.isna(lon)):
            lat, lon = RANCHI_LATLON
        t = fetch_era5_temperature(name, float(lat), float(lon), span[0], span[1])
        if t is not None:
            out["temperature"] = t.reindex(out.index).values
            temp_source = "era5"
    if "temperature" not in out.columns or out["temperature"].isna().all():
        out["temperature"] = magnus_temperature(
            pd.to_numeric(sub["dew_point_c"].values, errors="coerce"),
            pd.to_numeric(sub["humidity_percent"].values, errors="coerce"),
        ).values
        temp_source = "magnus(dewpoint)"

    out = out[OUT_COLS]

    # hourly grid + short-gap fill (preprocessing does heavier cleaning later)
    out = out.resample("1h").mean()
    out = out.ffill(limit=6).bfill(limit=6)

    # physical clipping
    for c in ["PM2.5", "PM10", "NO2", "SO2", "CO", "O3"]:
        out[c] = out[c].clip(lower=0)
    out["humidity"] = out["humidity"].clip(0, 100)
    out["temperature"] = out["temperature"].clip(-20, 55)

    coverage = out["PM2.5"].notna().mean()
    meta = {
        "rows": len(out),
        "coverage": coverage,
        "temp_source": temp_source,
        "start": out.index.min(),
        "end": out.index.max(),
    }
    return out, meta


# ── Main ─────────────────────────────────────────────────────────────────────

def main() -> None:
    ap = argparse.ArgumentParser(description="Build 29-city raw CSVs (Phase 9.0)")
    ap.add_argument("--skip-temperature", action="store_true",
                    help="Use dew-point/Magnus proxy instead of Open-Meteo ERA5")
    ap.add_argument("--min-coverage", type=float, default=0.5,
                    help="Drop cities with PM2.5 non-missing fraction below this")
    args = ap.parse_args()

    print("\n" + "=" * 64)
    print("  Phase 9.0 — National-coverage data build (vayu + ERA5)")
    print("=" * 64 + "\n")

    df = ensure_vayu()
    span = (df["datetime"].min().strftime("%Y-%m-%d"),
            df["datetime"].max().strftime("%Y-%m-%d"))
    cities = sorted(df["city"].dropna().unique().tolist())
    print(f"  Source span: {span[0]} -> {span[1]} | {len(cities)} cities\n")

    RAW_DIR.mkdir(parents=True, exist_ok=True)
    use_era5 = not args.skip_temperature
    if use_era5:
        print("  Temperature: Open-Meteo ERA5 (hourly, per city, cached)\n")
    else:
        print("  Temperature: dew-point/Magnus proxy (no network)\n")

    kept, dropped, latlon = [], [], {}
    for i, name in enumerate(cities, 1):
        sub = df[df["city"] == name]
        out, meta = build_city(name, sub, use_era5, span)
        lat = sub["latitude"].iloc[0]
        lon = sub["longitude"].iloc[0]
        if name == "ranchi" and pd.isna(lat):
            lat, lon = RANCHI_LATLON

        if meta["coverage"] < args.min_coverage:
            dropped.append((name, meta["coverage"]))
            print(f"  [{i:>2}/{len(cities)}] {name:<20} DROPPED "
                  f"(coverage {meta['coverage']*100:.1f}% < {args.min_coverage*100:.0f}%)")
            continue

        path = RAW_DIR / f"{name}.csv"
        out.to_csv(path)
        latlon[name] = (float(lat), float(lon))
        kept.append(name)
        print(f"  [{i:>2}/{len(cities)}] {name:<20} {meta['rows']:>6,} rows | "
              f"cov {meta['coverage']*100:5.1f}% | temp={meta['temp_source']:<16} | "
              f"{meta['start'].date()}->{meta['end'].date()}")

    # invalidate stale preprocessing cache (city set changed)
    for pkl in CACHE_DIR.glob("preprocessed*.pkl"):
        pkl.unlink()
        print(f"\n  Cleared stale cache: {pkl.name}")

    print("\n" + "=" * 64)
    print(f"  DONE — {len(kept)} cities written to data/raw/  ({len(dropped)} dropped)")
    print("=" * 64)

    # Emit a ready-to-paste config.yaml cities block.
    print("\n  config.yaml  data.cities block:\n")
    title = {"ranchi": "Ranchi"}
    for name in kept:
        disp = title.get(name, name.title())
        lat, lon = latlon[name]
        print(f"    - name: \"{disp}\"")
        print(f"      lat: {lat}")
        print(f"      lon: {lon}")
    print()


if __name__ == "__main__":
    main()
