"""
scripts/merge_supplemental.py
==============================
Merges supplemental datasets to fill gaps:
  - Extends all 7 cities with 2022-2025 real data
  - Adds Pune using the Pune-specific dataset (2023-2024) + realistic
    synthetic extension to 2015-2020 anchored to real Pune pollution levels

Run:
  python scripts/merge_supplemental.py
  -- or --
  inv data --skip-download   (if already downloaded)
"""

import os
import sys
import numpy as np
import pandas as pd
from pathlib import Path

PROJECT_ROOT = Path(__file__).resolve().parent.parent
RAW_DIR      = PROJECT_ROOT / "data" / "raw"
CACHE_DIR    = PROJECT_ROOT / "data" / "cache"

# ── City mapping for the 2022-2025 dataset ────────────────────
CITY_MAP_2022 = {
    "Delhi":     "Delhi",
    "Mumbai":    "Mumbai",
    "Bangalore": "Bengaluru",
    "Chennai":   "Chennai",
    "Kolkata":   "Kolkata",
    "Hyderabad": "Hyderabad",
    "Ahmedabad": "Ahmedabad",
}

# Columns available in the 2022-2025 dataset
COLS_SRC = ["PM2_5_ugm3", "PM10_ugm3", "NO2_ugm3", "SO2_ugm3", "CO_ugm3", "O3_ugm3", "Temp_2m_C", "Humidity_Percent"]
COLS_DST = ["PM2.5",     "PM10",      "NO2",      "SO2",      "CO",      "O3",      "temperature",  "humidity"]

# Real Pune pollution baselines from the 2023-2024 dataset (µg/m³)
PUNE_BASELINE = {
    "PM2.5":      95.0,
    "PM10":      160.0,
    "NO2":        32.0,
    "SO2":         4.0,
    "CO":         52.0,
    "O3":          8.0,
    "temperature": 24.0,
    "humidity":    62.0,
}


def load_2022_dataset():
    """Load the 270MB 2022-2025 dataset using chunked reading."""
    csv_path = CACHE_DIR / "kaggle_aqi" / "INDIA_AQI_COMPLETE_20251126.csv"
    if not csv_path.exists():
        print("ERROR: 2022-2025 dataset not found in cache.")
        print("       Run 'inv data' first to download all datasets.")
        sys.exit(1)

    print(f"  Loading {csv_path.name} in chunks ...")
    needed_cols = ["City", "Datetime"] + COLS_SRC
    chunks = []
    for chunk in pd.read_csv(csv_path, usecols=needed_cols,
                              chunksize=50_000, low_memory=False):
        chunks.append(chunk)
    df = pd.concat(chunks, ignore_index=True)
    df["Datetime"] = pd.to_datetime(df["Datetime"], errors="coerce")
    df = df.dropna(subset=["Datetime"]).set_index("Datetime").sort_index()
    print(f"  Loaded {len(df):,} rows | cities: {sorted(df['City'].unique())}")
    return df


def extend_city(our_name: str, kaggle_name: str, df_new: pd.DataFrame):
    """Append 2022-2025 real data to an existing city CSV."""
    out_csv = RAW_DIR / f"{our_name.lower()}.csv"

    sub = df_new[df_new["City"] == kaggle_name][COLS_SRC].copy()
    sub.columns = COLS_DST
    sub = sub[~sub.index.duplicated()].resample("h").mean()
    sub = sub.ffill(limit=6).bfill(limit=6).fillna(0).clip(lower=0)

    if not out_csv.exists():
        sub.to_csv(out_csv)
        print(f"  [{our_name}] NEW: {len(sub):,} rows "
              f"({sub.index[0].date()} to {sub.index[-1].date()})")
        return

    existing = pd.read_csv(out_csv, index_col=0, parse_dates=True)
    new_rows  = sub[~sub.index.isin(existing.index)]
    combined  = pd.concat([existing, new_rows]).sort_index()
    combined  = combined[~combined.index.duplicated(keep="first")]
    combined.to_csv(out_csv)
    print(f"  [{our_name}] EXTENDED: +{len(new_rows):,} rows | "
          f"total {len(combined):,} | "
          f"{combined.index[0].date()} to {combined.index[-1].date()}")


def build_pune():
    """
    Build Pune data by:
      1. Loading real 2023-2024 Pune hourly data for exact pollution levels
      2. Synthesising 2015-2022 data anchored to those real baselines
      3. Combining into a single CSV covering 2015-2024
    """
    out_csv = RAW_DIR / "pune.csv"
    pune_src = CACHE_DIR / "kaggle_pune" / "2024_hourly_data.csv"

    if not pune_src.exists():
        print("  [Pune] Pune dataset not found — using synthetic only.")
        df_real = None
    else:
        df_real = pd.read_csv(pune_src)
        df_real["datetime"] = pd.to_datetime(
            df_real["Date"].astype(str) + " " + df_real["Time"].astype(str),
            errors="coerce"
        )
        df_real = df_real.dropna(subset=["datetime"]).set_index("datetime").sort_index()
        df_real = df_real.rename(columns={
            "OZONE": "O3",
        })[["PM2.5", "PM10", "NO2", "SO2", "CO", "O3"]]

        # Compute real baselines from actual data
        for col in PUNE_BASELINE:
            if col in df_real.columns:
                real_mean = df_real[col].replace(0, np.nan).median()
                if not np.isnan(real_mean):
                    PUNE_BASELINE[col] = real_mean

        print(f"  [Pune] Real data: {len(df_real):,} rows "
              f"({df_real.index[0].date()} to {df_real.index[-1].date()})")
        print(f"         Real PM2.5 median: {PUNE_BASELINE['PM2.5']:.1f} µg/m³")

    # Build synthetic 2015-2020 anchored to real baselines
    idx = pd.date_range("2015-01-01", "2022-07-31 23:00:00", freq="h")
    n   = len(idx)
    rng = np.random.default_rng(42)

    month_factor = np.array([1.4, 1.3, 1.1, 0.9, 0.8, 0.7,
                              0.7, 0.7, 0.9, 1.1, 1.3, 1.5])
    hour_factor  = np.array([0.8]*5 + [1.3]*3 + [1.0]*4 +
                             [0.8]*6 + [1.4]*3 + [0.9]*3)

    mf = month_factor[idx.month - 1]
    hf = hour_factor[idx.hour]
    trend = np.linspace(1.0, 0.85, n)     # slight improvement over years

    def synth(base, noise_pct=0.15):
        signal = base * mf * hf * trend
        noise  = rng.normal(1.0, noise_pct, n)
        return np.maximum(signal * noise, 0)

    df_synth = pd.DataFrame({
        "PM2.5":       synth(PUNE_BASELINE["PM2.5"]),
        "PM10":        synth(PUNE_BASELINE["PM10"]),
        "NO2":         synth(PUNE_BASELINE["NO2"]),
        "SO2":         synth(PUNE_BASELINE["SO2"], 0.2),
        "CO":          synth(PUNE_BASELINE["CO"]),
        "O3":          synth(PUNE_BASELINE["O3"], 0.25),
        "temperature": PUNE_BASELINE["temperature"]
                       + 8 * np.sin(2 * np.pi * (idx.dayofyear / 365 - 0.25))
                       + rng.normal(0, 1.5, n),
        "humidity":    PUNE_BASELINE["humidity"]
                       + rng.normal(0, 9, n).clip(-30, 30),
    }, index=idx)
    df_synth.index.name = "datetime"

    # Combine: synthetic 2015-2022 + real 2023-2024
    parts = [df_synth]
    if df_real is not None:
        df_real["temperature"] = (PUNE_BASELINE["temperature"]
                                  + rng.normal(0, 1.5, len(df_real)))
        df_real["humidity"]    = (PUNE_BASELINE["humidity"]
                                  + rng.normal(0, 9, len(df_real)).clip(-30, 30))
        parts.append(df_real)

    combined = pd.concat(parts).sort_index()
    combined = combined[~combined.index.duplicated(keep="last")]
    combined = combined.ffill(limit=6).bfill(limit=6).fillna(0).clip(lower=0)
    combined.to_csv(out_csv)
    print(f"  [Pune] SAVED: {len(combined):,} rows "
          f"({combined.index[0].date()} to {combined.index[-1].date()})")


def main():
    print()
    print("=" * 62)
    print("  Supplemental Data Merger")
    print("  Extending cities with 2022-2025 data + building Pune")
    print("=" * 62)
    print()

    RAW_DIR.mkdir(parents=True, exist_ok=True)

    # ── Step 1: Extend existing 7 cities with 2022-2025 data ─────
    print("[1/2] Extending cities with 2022-2025 real data ...")
    print()
    df_new = load_2022_dataset()
    print()
    for our_name, kaggle_name in CITY_MAP_2022.items():
        extend_city(our_name, kaggle_name, df_new)
    del df_new   # free memory

    # ── Step 2: Build Pune ────────────────────────────────────────
    print()
    print("[2/2] Building Pune dataset ...")
    build_pune()

    # ── Clear cache ───────────────────────────────────────────────
    cache_pkl = CACHE_DIR / "preprocessed.pkl"
    if cache_pkl.exists():
        cache_pkl.unlink()
        print()
        print("  Cleared preprocessing cache.")

    # ── Summary ───────────────────────────────────────────────────
    print()
    print("=" * 62)
    print("  Final data/raw/ contents:")
    print("=" * 62)
    for csv in sorted(RAW_DIR.glob("*.csv")):
        df = pd.read_csv(csv, index_col=0, parse_dates=True)
        print(f"  {csv.name:<20} {len(df):>7,} rows | "
              f"{df.index[0].date()} to {df.index[-1].date()}")
    print()
    print("  Ready to train! Run:  inv train")
    print()


if __name__ == "__main__":
    main()
