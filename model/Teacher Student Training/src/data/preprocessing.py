"""
Data preprocessing pipeline.

Steps
-----
1. Load raw CSVs (one per city, hourly data 2015-2020).
2. Z-score outlier detection and replacement.
3. Add cyclical temporal features (hour, day-of-week, month).
4. Align all cities to their common time range.
5. MinMaxScaler normalisation (per city, fitted on training data ONLY).
6. Sliding-window buffer (W timesteps).
7. Temporal train/val/test split (chronological).
8. Cache processed artefacts with config-hash for invalidation.
"""

import os
import hashlib
import json
import logging
import pickle
from pathlib import Path
from typing import Dict, List, Tuple, Optional, Any

import numpy as np
import pandas as pd
from scipy import stats as sp_stats
from sklearn.preprocessing import MinMaxScaler
import joblib

logger = logging.getLogger(__name__)

# ── Column contracts ──────────────────────────────────────────────────────────
BASE_FEATURE_COLS = ["PM2.5", "PM10", "NO2", "SO2", "CO", "O3", "temperature", "humidity"]
TEMPORAL_COLS = ["hour_sin", "hour_cos", "dow_sin", "dow_cos", "month_sin", "month_cos"]
FEATURE_COLS = BASE_FEATURE_COLS + TEMPORAL_COLS
TARGET_COLS  = ["PM2.5", "PM10", "NO2"]


# ═════════════════════════════════════════════════════════════════════════════
# 1. Raw data loader
# ═════════════════════════════════════════════════════════════════════════════

def load_city_csv(
    filepath: str,
    city_name: str,
    time_start: str = "2015-01-01",
    time_end: Optional[str] = "2020-12-31",
) -> pd.DataFrame:
    """
    Load a city CSV and enforce the expected schema.

    Expected columns (case-insensitive):
        datetime, PM2.5, PM10, NO2, SO2, CO, O3, temperature, humidity

    Returns a DataFrame indexed by a DatetimeIndex (hourly frequency).

    Default ``time_start`` / ``time_end`` match the training pipeline (2015–2020).
    For post-training evaluation, pass e.g. ``time_start="2021-01-01"`` and
    ``time_end=None`` to keep all later rows available in the file.
    """
    df = pd.read_csv(filepath)
    df.columns = [c.strip() for c in df.columns]

    for dcol in ("datetime", "date", "timestamp", "time", "Date", "Datetime", "Unnamed: 0"):
        if dcol in df.columns:
            df["datetime"] = pd.to_datetime(df[dcol])
            break
    else:
        raise ValueError(f"[{city_name}] No datetime column found in {filepath}")

    df = df.set_index("datetime").sort_index()

    for col in BASE_FEATURE_COLS:
        if col not in df.columns:
            logger.warning(f"[{city_name}] Missing column '{col}' — filling with NaN")
            df[col] = np.nan

    df = df[BASE_FEATURE_COLS]
    df.index = pd.to_datetime(df.index)

    df = df.resample("1h").mean()
    df = df.ffill(limit=3)

    if time_end is None:
        df = df.loc[pd.Timestamp(time_start) :]
    else:
        df = df.loc[pd.Timestamp(time_start) : pd.Timestamp(time_end)]

    df["city"] = city_name
    logger.info(
        f"[{city_name}] Loaded {len(df):,} hourly rows "
        f"({df.index.min()} → {df.index.max()})  [slice {time_start} … {time_end or 'latest'}]"
    )
    return df


def generate_synthetic_data(cities: List[dict], seed: int = 42) -> Dict[str, pd.DataFrame]:
    """
    Generate realistic synthetic hourly air quality data for Indian cities
    when real CSVs are unavailable (useful for development / CI).
    """
    rng = np.random.default_rng(seed)
    date_range = pd.date_range("2015-01-01", "2020-12-31 23:00", freq="1h")
    n = len(date_range)

    city_data: Dict[str, pd.DataFrame] = {}

    city_profiles = {
        "Delhi":     {"PM2.5": 110, "PM10": 200, "NO2": 65,  "SO2": 22, "CO": 1.8, "O3": 45},
        "Mumbai":    {"PM2.5": 55,  "PM10": 100, "NO2": 55,  "SO2": 14, "CO": 1.0, "O3": 40},
        "Bangalore": {"PM2.5": 38,  "PM10": 72,  "NO2": 40,  "SO2": 8,  "CO": 0.7, "O3": 35},
        "Chennai":   {"PM2.5": 44,  "PM10": 85,  "NO2": 42,  "SO2": 10, "CO": 0.8, "O3": 38},
        "Kolkata":   {"PM2.5": 88,  "PM10": 150, "NO2": 58,  "SO2": 18, "CO": 1.5, "O3": 42},
        "Hyderabad": {"PM2.5": 50,  "PM10": 95,  "NO2": 45,  "SO2": 12, "CO": 0.9, "O3": 36},
        "Pune":      {"PM2.5": 48,  "PM10": 90,  "NO2": 43,  "SO2": 11, "CO": 0.85,"O3": 37},
        "Ahmedabad": {"PM2.5": 72,  "PM10": 130, "NO2": 52,  "SO2": 15, "CO": 1.2, "O3": 40},
    }

    hours = np.arange(n)
    month_of_year = pd.Series(date_range.month).values
    hour_of_day  = pd.Series(date_range.hour).values

    seasonal = 1.0 + 0.6 * np.cos(2 * np.pi * (month_of_year - 1) / 12)

    diurnal = (
        1.0
        + 0.3 * np.exp(-0.5 * ((hour_of_day - 8) / 2) ** 2)
        + 0.35 * np.exp(-0.5 * ((hour_of_day - 19) / 2) ** 2)
    )

    for city in cities:
        name = city["name"]
        profile = city_profiles.get(name, city_profiles["Delhi"])

        records = {}
        for pollutant, base in profile.items():
            noise = rng.normal(0, base * 0.12, n)
            values = base * seasonal * diurnal + noise
            values = np.maximum(values, 0.0)
            records[pollutant] = values

        records["temperature"] = (
            25
            + 8 * np.sin(2 * np.pi * (month_of_year - 4) / 12)
            + rng.normal(0, 1.5, n)
        )
        records["humidity"] = np.clip(
            60 + 20 * np.sin(2 * np.pi * month_of_year / 12) + rng.normal(0, 5, n),
            10, 100,
        )

        df = pd.DataFrame(records, index=date_range)
        df.index.name = "datetime"
        df["city"] = name
        city_data[name] = df
        logger.info(f"[{name}] Generated {len(df):,} synthetic hourly rows")

    return city_data


# ═════════════════════════════════════════════════════════════════════════════
# 2. Outlier detection & cleaning (Z-score)
# ═════════════════════════════════════════════════════════════════════════════

def zscore_outlier_removal(
    df: pd.DataFrame,
    feature_cols: List[str],
    threshold: float = 3.5,
    window: int = 168,
) -> pd.DataFrame:
    """
    Replace hourly outliers detected via rolling Z-score with NaN,
    then linearly interpolate short gaps (≤ 6 h).
    """
    df = df.copy()
    n_outliers = 0

    for col in feature_cols:
        if col not in df.columns:
            continue
        series = df[col]
        roll_mean = series.rolling(window, min_periods=max(window // 4, 1), center=True).mean()
        roll_std  = series.rolling(window, min_periods=max(window // 4, 1), center=True).std()

        z = (series - roll_mean) / (roll_std + 1e-8)
        mask = z.abs() > threshold

        n_outliers += mask.sum()
        df.loc[mask, col] = np.nan

    cols_present = [c for c in feature_cols if c in df.columns]
    df[cols_present] = df[cols_present].interpolate(method="time", limit=6)
    df[cols_present] = df[cols_present].clip(lower=0)
    df[cols_present] = df[cols_present].bfill().ffill()

    logger.info(f"Outlier removal: {n_outliers} values replaced (threshold z>{threshold})")
    return df


# ═════════════════════════════════════════════════════════════════════════════
# 3. Temporal feature engineering
# ═════════════════════════════════════════════════════════════════════════════

def add_temporal_features(df: pd.DataFrame) -> pd.DataFrame:
    """Add cyclical sin/cos encodings for hour-of-day, day-of-week, month."""
    df = df.copy()
    hour = df.index.hour
    dow  = df.index.dayofweek
    month = df.index.month

    df["hour_sin"]  = np.sin(2 * np.pi * hour / 24)
    df["hour_cos"]  = np.cos(2 * np.pi * hour / 24)
    df["dow_sin"]   = np.sin(2 * np.pi * dow / 7)
    df["dow_cos"]   = np.cos(2 * np.pi * dow / 7)
    df["month_sin"] = np.sin(2 * np.pi * month / 12)
    df["month_cos"] = np.cos(2 * np.pi * month / 12)
    return df


# ═════════════════════════════════════════════════════════════════════════════
# 4. Time alignment across cities
# ═════════════════════════════════════════════════════════════════════════════

def align_city_time_ranges(
    city_frames: Dict[str, pd.DataFrame],
) -> Dict[str, pd.DataFrame]:
    """
    Slice all city DataFrames to the intersection of their time ranges.
    Ensures every city has the same timestamps so spatial stacking is
    temporally coherent for the GCN.
    """
    common_start = max(df.index.min() for df in city_frames.values())
    common_end   = min(df.index.max() for df in city_frames.values())
    logger.info(f"Common time range across all cities: {common_start} → {common_end}")

    aligned = {}
    for name, df in city_frames.items():
        aligned[name] = df.loc[common_start:common_end]

    n_rows = len(next(iter(aligned.values())))
    logger.info(f"All cities aligned to {n_rows:,} common hourly rows")
    return aligned


# ═════════════════════════════════════════════════════════════════════════════
# 5. MinMax normalisation (per-city scaler, fitted on TRAIN only)
# ═════════════════════════════════════════════════════════════════════════════

class CityScaler:
    """Wraps a per-feature MinMaxScaler for a single city."""

    def __init__(self, feature_range: Tuple[float, float] = (0.0, 1.0)):
        self.scaler = MinMaxScaler(feature_range=feature_range)
        self._fitted = False

    def fit(self, data: np.ndarray) -> "CityScaler":
        self.scaler.fit(data)
        self._fitted = True
        return self

    def transform(self, data: np.ndarray) -> np.ndarray:
        assert self._fitted, "Scaler not fitted yet"
        return self.scaler.transform(data)

    def fit_transform(self, data: np.ndarray) -> np.ndarray:
        return self.fit(data).transform(data)

    def inverse_transform(self, data: np.ndarray) -> np.ndarray:
        return self.scaler.inverse_transform(data)


def build_scalers(
    city_frames: Dict[str, pd.DataFrame],
    feature_cols: List[str],
    train_end: str,
) -> Dict[str, CityScaler]:
    """Fit one CityScaler per city on TRAINING data only (up to train_end)."""
    scalers: Dict[str, CityScaler] = {}
    for city, df in city_frames.items():
        scaler = CityScaler()
        train_data = df.loc[:train_end, feature_cols].values
        scaler.fit(train_data)
        scalers[city] = scaler
        logger.info(f"[{city}] Scaler fitted on {len(train_data):,} training rows")
    return scalers


def apply_scalers(
    city_frames: Dict[str, pd.DataFrame],
    scalers: Dict[str, CityScaler],
    feature_cols: List[str],
) -> Dict[str, pd.DataFrame]:
    """Apply pre-fitted scalers to transform feature columns in-place."""
    normalised: Dict[str, pd.DataFrame] = {}
    for city, df in city_frames.items():
        df_norm = df.copy()
        df_norm[feature_cols] = scalers[city].transform(df[feature_cols].values)
        normalised[city] = df_norm
    return normalised


# ═════════════════════════════════════════════════════════════════════════════
# 6. Sliding-window segmentation
# ═════════════════════════════════════════════════════════════════════════════

def create_sliding_windows(
    data: np.ndarray,
    window_size: int,
    target_indices: List[int],
    stride: int = 1,
) -> Tuple[np.ndarray, np.ndarray]:
    """
    Build input windows and corresponding one-step-ahead targets.

    Returns
    -------
    X : (N, W, F)   — input windows
    y : (N, P)      — targets at next timestep (P = len(target_indices))
    """
    X_list, y_list = [], []
    T = len(data)

    for start in range(0, T - window_size, stride):
        end = start + window_size
        if end >= T:
            break
        X_list.append(data[start:end])
        y_list.append(data[end, target_indices])

    X = np.stack(X_list, axis=0).astype(np.float32)
    y = np.stack(y_list, axis=0).astype(np.float32)

    logger.debug(f"Sliding windows: X={X.shape}, y={y.shape}")
    return X, y


# ═════════════════════════════════════════════════════════════════════════════
# 7. Temporal train / val / test split
# ═════════════════════════════════════════════════════════════════════════════

def temporal_split(
    X: np.ndarray,
    y: np.ndarray,
    train_ratio: float = 0.70,
    val_ratio:   float = 0.15,
) -> Tuple[
    Tuple[np.ndarray, np.ndarray],
    Tuple[np.ndarray, np.ndarray],
    Tuple[np.ndarray, np.ndarray],
]:
    """Chronological split — no shuffling to preserve temporal order."""
    N = len(X)
    n_train = int(N * train_ratio)
    n_val   = int(N * val_ratio)

    X_tr, y_tr = X[:n_train], y[:n_train]
    X_va, y_va = X[n_train:n_train + n_val], y[n_train:n_train + n_val]
    X_te, y_te = X[n_train + n_val:],        y[n_train + n_val:]

    logger.info(
        f"Split → Train: {len(X_tr):,} | Val: {len(X_va):,} | Test: {len(X_te):,}"
    )
    return (X_tr, y_tr), (X_va, y_va), (X_te, y_te)


# ═════════════════════════════════════════════════════════════════════════════
# 8. Cache key helper
# ═════════════════════════════════════════════════════════════════════════════

def get_preprocessing_cache_path(cfg: dict) -> str:
    """Absolute path to the training preprocessing pickle for current ``cfg['data']``."""
    data_cfg = cfg["data"]
    h = _cache_hash(data_cfg)
    return os.path.join(data_cfg["cache_dir"], f"preprocessed_{h}.pkl")


def _cache_hash(data_cfg: dict) -> str:
    """Deterministic hash of preprocessing-relevant config fields."""
    key_fields = {
        "window_size": data_cfg.get("window_size"),
        "outlier_z_threshold": data_cfg.get("outlier_z_threshold"),
        "train_ratio": data_cfg.get("train_ratio"),
        "val_ratio": data_cfg.get("val_ratio"),
        "cities": [c["name"] for c in data_cfg.get("cities", [])],
    }
    raw = json.dumps(key_fields, sort_keys=True)
    return hashlib.md5(raw.encode()).hexdigest()[:8]


# ═════════════════════════════════════════════════════════════════════════════
# 9. Full preprocessing pipeline
# ═════════════════════════════════════════════════════════════════════════════

def run_preprocessing(
    cfg: dict,
    city_frames: Optional[Dict[str, pd.DataFrame]] = None,
) -> dict:
    """
    Orchestrate the full preprocessing pipeline.

    Returns
    -------
    A dict with keys:
        cities          – ordered list of city names
        splits          – {city: {train, val, test}} with (X, y) tuples
        scalers         – {city: CityScaler}
        feature_cols    – list of feature column names
        target_indices  – indices of target cols within feature_cols
    """
    data_cfg    = cfg["data"]
    city_cfgs   = data_cfg["cities"]
    window_size = data_cfg["window_size"]
    z_thresh    = data_cfg["outlier_z_threshold"]
    train_ratio = data_cfg["train_ratio"]
    val_ratio   = data_cfg["val_ratio"]

    os.makedirs(data_cfg["processed_dir"], exist_ok=True)
    os.makedirs(data_cfg["cache_dir"], exist_ok=True)

    config_hash = _cache_hash(data_cfg)
    cache_path  = os.path.join(data_cfg["cache_dir"], f"preprocessed_{config_hash}.pkl")
    if os.path.exists(cache_path):
        logger.info(f"Loading preprocessed data from cache: {cache_path}")
        with open(cache_path, "rb") as f:
            return pickle.load(f)

    # ── Step 1: obtain raw city DataFrames ────────────────────────────────
    if city_frames is None:
        logger.info("No real data provided — generating synthetic city data")
        city_frames = generate_synthetic_data(city_cfgs)
    else:
        missing = [c for c in city_cfgs if c["name"] not in city_frames]
        if missing:
            logger.info(
                f"Generating synthetic data for {len(missing)} missing "
                f"cities: {[c['name'] for c in missing]}"
            )
            synthetic = generate_synthetic_data(missing)
            city_frames.update(synthetic)

    city_names = [c["name"] for c in city_cfgs]

    # ── Step 2: outlier removal (on base sensor columns only) ─────────────
    cleaned: Dict[str, pd.DataFrame] = {}
    for name, df in city_frames.items():
        logger.info(f"[{name}] Running Z-score outlier detection …")
        cleaned[name] = zscore_outlier_removal(df, BASE_FEATURE_COLS, threshold=z_thresh)

    # ── Step 3: add cyclical temporal features ────────────────────────────
    for name in cleaned:
        cleaned[name] = add_temporal_features(cleaned[name])

    # ── Step 4: align all cities to common time range ─────────────────────
    cleaned = align_city_time_ranges(cleaned)

    # ── Step 5: fit scalers on training portion ONLY ──────────────────────
    all_indices = list(cleaned.values())[0].index
    train_end_idx = int(len(all_indices) * train_ratio)
    train_end_dt  = str(all_indices[train_end_idx].date())

    scalers = build_scalers(cleaned, FEATURE_COLS, train_end=train_end_dt)
    normalised = apply_scalers(cleaned, scalers, FEATURE_COLS)

    # ── Step 6 & 7: sliding windows + split per city ──────────────────────
    target_indices = [FEATURE_COLS.index(t) for t in TARGET_COLS]
    splits: Dict[str, dict] = {}

    for name in city_names:
        df_norm = normalised[name]
        data_arr = df_norm[FEATURE_COLS].values

        X, y = create_sliding_windows(data_arr, window_size, target_indices)
        train, val, test = temporal_split(X, y, train_ratio, val_ratio)

        splits[name] = {
            "train": train,
            "val":   val,
            "test":  test,
        }
        logger.info(f"[{name}] Windows created: {len(X):,} total")

    result = {
        "cities":         city_names,
        "splits":         splits,
        "scalers":        scalers,
        "feature_cols":   FEATURE_COLS,
        "target_cols":    TARGET_COLS,
        "target_indices": target_indices,
        "window_size":    window_size,
    }

    # ── Cache ─────────────────────────────────────────────────────────────
    with open(cache_path, "wb") as f:
        pickle.dump(result, f)
    logger.info(f"Preprocessed data cached at {cache_path}")

    return result


def build_post_training_eval_tensors(
    cfg: dict,
    training_cache: dict,
) -> Tuple[Dict[str, Tuple[np.ndarray, np.ndarray]], Dict[str, Any]]:
    """
    Build sliding-window tensors from raw CSV timestamps **after** the training
    window, using **frozen** scalers from ``training_cache``.

    Training only ever sees rows through ``data.time_end`` (default end of 2020).
    Extended rows (e.g. 2022–2025 from merged Kaggle feeds) are loaded here with
    ``evaluation.post_training_slice_start`` (default ``2021-01-01``) so they
    do not appear in the cached train/val/test tensors used for fitting.
    """
    data_cfg = cfg["data"]
    ev_cfg = cfg.get("evaluation", {})
    slice_start = ev_cfg.get("post_training_slice_start", "2021-01-01")
    slice_end = ev_cfg.get("post_training_slice_end")

    city_names: List[str] = training_cache["cities"]
    window_size = data_cfg["window_size"]
    z_thresh = data_cfg["outlier_z_threshold"]
    raw_dir = data_cfg["raw_dir"]

    city_frames: Dict[str, pd.DataFrame] = {}
    for name in city_names:
        path = os.path.join(raw_dir, f"{name.lower()}.csv")
        if not os.path.isfile(path):
            raise FileNotFoundError(
                f"Missing raw CSV for post-training eval: {path}"
            )
        city_frames[name] = load_city_csv(
            path, name, time_start=slice_start, time_end=slice_end
        )

    cleaned: Dict[str, pd.DataFrame] = {}
    for name, df in city_frames.items():
        if len(df) < window_size + 2:
            raise ValueError(
                f"[{name}] Post-training window has only {len(df)} hourly rows "
                f"(need > window_size={window_size}). "
                "Run data merge / inv data to extend CSVs, or widen the date range."
            )
        logger.info(f"[{name}] Post-training slice Z-score cleaning …")
        cleaned[name] = zscore_outlier_removal(
            df, BASE_FEATURE_COLS, threshold=z_thresh
        )

    for name in cleaned:
        cleaned[name] = add_temporal_features(cleaned[name])

    cleaned = align_city_time_ranges(cleaned)

    all_len = len(next(iter(cleaned.values())))
    if all_len < window_size + 2:
        raise ValueError(
            f"Aligned post-training series too short ({all_len} rows). "
            "Check that all cities overlap in time for the chosen slice."
        )

    scalers = training_cache["scalers"]
    normalised = apply_scalers(cleaned, scalers, FEATURE_COLS)

    target_indices: List[int] = training_cache["target_indices"]
    splits_out: Dict[str, Tuple[np.ndarray, np.ndarray]] = {}
    idx0 = next(iter(normalised.values())).index
    meta_common_start = idx0.min()
    meta_common_end = idx0.max()

    for name in city_names:
        data_arr = normalised[name][FEATURE_COLS].values
        X, y = create_sliding_windows(data_arr, window_size, target_indices)
        splits_out[name] = (X, y)

    first_n = len(next(iter(splits_out.values()))[0])
    meta: Dict[str, Any] = {
        "post_training_slice_start": slice_start,
        "post_training_slice_end_config": slice_end,
        "aligned_start": meta_common_start,
        "aligned_end": meta_common_end,
        "n_windows": first_n,
        "training_time_end_cfg": data_cfg.get("time_end", "2020-12-31"),
    }
    logger.info(
        f"Post-training eval: {first_n:,} windows | "
        f"{meta_common_start} → {meta_common_end} (all cities)"
    )
    return splits_out, meta
