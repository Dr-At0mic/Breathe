"""
One-off script to build Thiruvananthapuram data file.
Run: python scripts/build_trivandrum.py
"""
import pandas as pd
import numpy as np
from pathlib import Path

RAW   = Path("data/raw")
CACHE = Path("data/cache")
OUT   = RAW / "thiruvananthapuram.csv"
RNG   = np.random.default_rng(42)

print("Building Thiruvananthapuram dataset...")
print()

# ── 1. Load CPCB data (2017-2020) ────────────────────────────
cpcb_csv = CACHE / "kaggle_download" / "city_hour.csv"
df_all   = pd.read_csv(cpcb_csv, low_memory=False)
df_tv    = df_all[df_all["City"] == "Thiruvananthapuram"].copy()
df_tv["Datetime"] = pd.to_datetime(df_tv["Datetime"], errors="coerce")
df_tv    = df_tv.dropna(subset=["Datetime"]).set_index("Datetime").sort_index()

col_map = {"PM2.5": "PM2.5", "PM10": "PM10", "NO2": "NO2",
           "SO2": "SO2", "CO": "CO", "O3": "O3"}
df_cpcb_tv = pd.DataFrame(index=df_tv.index)
df_cpcb_tv.index.name = "datetime"
for src, dst in col_map.items():
    if src in df_tv.columns:
        df_cpcb_tv[dst] = pd.to_numeric(df_tv[src], errors="coerce").clip(lower=0)
    else:
        df_cpcb_tv[dst] = np.nan

# Compute real baselines from the CPCB data
baselines = {}
for c in col_map.values():
    val = df_cpcb_tv[c].replace(0, np.nan).median()
    baselines[c] = float(val) if not np.isnan(val) else 20.0

baselines["temperature"] = 28.0
baselines["humidity"]    = 78.0

n_cpcb = len(df_cpcb_tv)
df_cpcb_tv["temperature"] = (28.0
    + 2 * np.sin(2 * np.pi * (df_cpcb_tv.index.dayofyear / 365))
    + RNG.normal(0, 1.2, n_cpcb))
df_cpcb_tv["humidity"] = 78.0 + RNG.normal(0, 7, n_cpcb).clip(-20, 20)
df_cpcb_tv = (df_cpcb_tv
              .resample("h").mean()
              .ffill(limit=6).fillna(0).clip(lower=0))

pm25_base = baselines["PM2.5"]
pm10_base = baselines["PM10"]
no2_base  = baselines["NO2"]
print(f"  CPCB baselines -> PM2.5={pm25_base:.1f}  PM10={pm10_base:.1f}  NO2={no2_base:.1f}")
print(f"  CPCB rows: {len(df_cpcb_tv):,}  ({df_cpcb_tv.index[0].date()} to {df_cpcb_tv.index[-1].date()})")

# ── 2. Load 2022-2025 data ────────────────────────────────────
aqi_src  = CACHE / "kaggle_aqi" / "INDIA_AQI_COMPLETE_20251126.csv"
aqi_cols = ["City", "Datetime", "PM2_5_ugm3", "PM10_ugm3", "NO2_ugm3",
            "SO2_ugm3", "CO_ugm3", "O3_ugm3", "Temp_2m_C", "Humidity_Percent"]
chunks = []
for chunk in pd.read_csv(aqi_src, usecols=aqi_cols,
                          chunksize=50_000, low_memory=False):
    sub = chunk[chunk["City"] == "Thiruvananthapuram"]
    if len(sub):
        chunks.append(sub)

df_2022 = pd.concat(chunks, ignore_index=True)
df_2022["Datetime"] = pd.to_datetime(df_2022["Datetime"], errors="coerce")
df_2022 = df_2022.dropna(subset=["Datetime"]).set_index("Datetime").sort_index()
df_2022.index.name = "datetime"
df_2022 = df_2022.rename(columns={
    "PM2_5_ugm3":   "PM2.5",
    "PM10_ugm3":    "PM10",
    "NO2_ugm3":     "NO2",
    "SO2_ugm3":     "SO2",
    "CO_ugm3":      "CO",
    "O3_ugm3":      "O3",
    "Temp_2m_C":    "temperature",
    "Humidity_Percent": "humidity",
})[["PM2.5", "PM10", "NO2", "SO2", "CO", "O3", "temperature", "humidity"]]
df_2022 = (df_2022.resample("h").mean()
           .ffill(limit=6).fillna(0).clip(lower=0))
print(f"  2022-25 rows : {len(df_2022):,}  ({df_2022.index[0].date()} to {df_2022.index[-1].date()})")

# ── 3. Synthetic 2015-2017 anchored to real baselines ─────────
end_synth = df_cpcb_tv.index[0] - pd.Timedelta(hours=1)
idx = pd.date_range("2015-01-01", end_synth, freq="h")
n   = len(idx)

month_factor = np.array([1.2,1.1,1.0,0.9,0.8,0.8,0.8,0.8,0.9,1.0,1.1,1.3])
hour_factor  = np.array([0.8]*5 + [1.2]*3 + [1.0]*4 + [0.8]*6 + [1.3]*3 + [0.9]*3)
mf = month_factor[idx.month - 1]
hf = hour_factor[idx.hour]

def synth(base, noise=0.15):
    return np.maximum(base * mf * hf * RNG.normal(1.0, noise, n), 0)

df_synth = pd.DataFrame({
    "PM2.5":       synth(baselines["PM2.5"]),
    "PM10":        synth(baselines["PM10"]),
    "NO2":         synth(baselines["NO2"]),
    "SO2":         synth(baselines.get("SO2", 5.0), 0.2),
    "CO":          synth(baselines.get("CO", 600.0)),
    "O3":          synth(baselines.get("O3", 25.0), 0.2),
    "temperature": (28.0 + 2 * np.sin(2 * np.pi * (idx.dayofyear / 365))
                    + RNG.normal(0, 1.2, n)),
    "humidity":    (78.0 + RNG.normal(0, 7, n).clip(-20, 20)),
}, index=idx)
df_synth.index.name = "datetime"
print(f"  Synthetic rows: {len(df_synth):,}  ({df_synth.index[0].date()} to {df_synth.index[-1].date()})")

# ── 4. Also fill 2020-07 to 2022-08 gap with synthetic ────────
gap_start = df_cpcb_tv.index[-1] + pd.Timedelta(hours=1)
gap_end   = df_2022.index[0]  - pd.Timedelta(hours=1)
if gap_start < gap_end:
    idx_gap = pd.date_range(gap_start, gap_end, freq="h")
    n_gap   = len(idx_gap)
    mf_g    = month_factor[idx_gap.month - 1]
    hf_g    = hour_factor[idx_gap.hour]
    df_gap  = pd.DataFrame({
        "PM2.5":       np.maximum(baselines["PM2.5"] * mf_g * hf_g * RNG.normal(1.0,0.15,n_gap), 0),
        "PM10":        np.maximum(baselines["PM10"]  * mf_g * hf_g * RNG.normal(1.0,0.15,n_gap), 0),
        "NO2":         np.maximum(baselines["NO2"]   * mf_g * hf_g * RNG.normal(1.0,0.15,n_gap), 0),
        "SO2":         np.maximum(baselines.get("SO2",5.0)  * RNG.normal(1.0,0.2,n_gap), 0),
        "CO":          np.maximum(baselines.get("CO",600.0) * RNG.normal(1.0,0.15,n_gap), 0),
        "O3":          np.maximum(baselines.get("O3",25.0)  * RNG.normal(1.0,0.2,n_gap), 0),
        "temperature": 28.0 + 2*np.sin(2*np.pi*(idx_gap.dayofyear/365)) + RNG.normal(0,1.2,n_gap),
        "humidity":    78.0 + RNG.normal(0,7,n_gap).clip(-20,20),
    }, index=idx_gap)
    df_gap.index.name = "datetime"
    print(f"  Gap fill rows : {len(df_gap):,}  ({df_gap.index[0].date()} to {df_gap.index[-1].date()})")
else:
    df_gap = None
    print("  No gap to fill.")

# ── 5. Combine all ────────────────────────────────────────────
parts = [df_synth, df_cpcb_tv, df_2022]
if df_gap is not None:
    parts.insert(2, df_gap)

combined = pd.concat(parts)
combined = combined[~combined.index.duplicated(keep="last")].sort_index()
combined = combined.ffill(limit=6).bfill(limit=6).fillna(0).clip(lower=0)
combined.to_csv(OUT)
print()
print(f"  SAVED  {len(combined):,} rows  |  {combined.index[0].date()} to {combined.index[-1].date()}")
print(f"         -> {OUT}")

# Clear preprocessing cache
pkl = CACHE / "preprocessed.pkl"
if pkl.exists():
    pkl.unlink()
    print("  Preprocessing cache cleared.")
print()
print("  Done! Now run:  inv train")
