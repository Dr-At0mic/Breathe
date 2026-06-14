#!/usr/bin/env python
"""
predict.py — Run inference using the trained Teacher or Student model.

Usage examples:

  # Predict for all 8 cities using random/synthetic input (quick test):
  python predict.py --mode test

  # Predict using a CSV file with 20 hours of readings for one city:
  python predict.py --city Delhi --input data/raw/delhi.csv

  # Predict using manually entered sensor values (last 20 hours):
  python predict.py --city Delhi --manual

  # Use the student model instead of teacher:
  python predict.py --mode test --model student
"""

import sys
import os
import argparse
import pickle
import numpy as np

sys.path.insert(0, os.path.dirname(os.path.abspath(__file__)))

import torch
from src.utils.config import load_config
from src.models.gcn_transgru import GCNTRANSGRUTeacher, GCNTRANSGRUStudent, build_normalised_adj
from src.data.graph_builder import build_graph

# Sensor columns the user provides
BASE_FEATURE_COLS = ["PM2.5", "PM10", "NO2", "SO2", "CO", "O3", "temperature", "humidity"]
TEMPORAL_COLS = ["hour_sin", "hour_cos", "dow_sin", "dow_cos", "month_sin", "month_cos"]
FEATURE_COLS = BASE_FEATURE_COLS + TEMPORAL_COLS
TARGET_COLS  = ["PM2.5", "PM10", "NO2"]


def load_model(cfg: dict, model_type: str, device: torch.device):
    """Load teacher or student from checkpoint."""
    cfg["teacher_model"]["gcn_in_channels"] = len(FEATURE_COLS)  # 14

    if model_type == "teacher":
        model = GCNTRANSGRUTeacher(cfg)
        ckpt_path = cfg["output"]["teacher_ckpt"]
    else:
        model = GCNTRANSGRUStudent(cfg)
        ckpt_path = cfg["output"]["student_ckpt"]

    if not os.path.exists(ckpt_path):
        print(f"ERROR: Checkpoint not found at '{ckpt_path}'")
        print("       Run 'python main.py' first to train the model.")
        sys.exit(1)

    ckpt = torch.load(ckpt_path, map_location=device, weights_only=False)
    model.load_state_dict(ckpt["model_state"])
    model = model.to(device).eval()
    print(f"Loaded {model_type} model from: {ckpt_path}")
    return model


def load_scalers(cfg: dict) -> tuple:
    """Load the fitted MinMax scalers and window size from cache."""
    import glob
    pattern = os.path.join(cfg["data"]["cache_dir"], "preprocessed_*.pkl")
    matches = sorted(glob.glob(pattern))
    if not matches:
        print("ERROR: Preprocessed cache not found.")
        print("       Run 'python main.py' first to generate the cache.")
        sys.exit(1)

    cache_path = matches[-1]
    print(f"Loading cache from: {cache_path}")
    with open(cache_path, "rb") as f:
        preprocessed = pickle.load(f)
    return preprocessed["scalers"], preprocessed["window_size"]


def inverse_transform_targets(
    scaled_predictions: np.ndarray,   # (C, 3) — scaled
    scalers: dict,
    cities: list,
) -> np.ndarray:
    """
    Convert scaled model outputs back to original µg/m³ units.
    We extract just the target columns (PM2.5, PM10, NO2) from the scaler.
    """
    target_indices = [FEATURE_COLS.index(t) for t in TARGET_COLS]
    results = np.zeros_like(scaled_predictions)  # (C, 3)

    for ci, city in enumerate(cities):
        scaler = scalers[city]
        # Build a dummy full-feature array, fill only targets
        dummy = np.zeros((1, len(FEATURE_COLS)))
        dummy[0, target_indices] = scaled_predictions[ci]
        # Inverse transform full array, then extract targets
        inv = scaler.inverse_transform(dummy)
        results[ci] = inv[0, target_indices]

    return results


def predict_from_window(
    model: torch.nn.Module,
    adj:   torch.Tensor,
    window: np.ndarray,    # (C, W, F)  — C cities, W timesteps, F features
    device: torch.device,
) -> np.ndarray:
    """
    Run one forward pass.

    Args:
        window: normalised (C, W, F) numpy array

    Returns:
        (C, 3) numpy array — scaled predictions for PM2.5, PM10, NO2
    """
    # Add batch dim: (1, C, W, F)
    X = torch.from_numpy(window[np.newaxis]).float().to(device)
    with torch.no_grad():
        logits, _ = model(X, adj.to(device))   # (1, C, 3)
    return logits.squeeze(0).cpu().numpy()      # (C, 3)


# ─────────────────────────────────────────────────────────────────────────────
# Mode 1: Quick test with random data
# ─────────────────────────────────────────────────────────────────────────────

def run_test_mode(model, adj, scalers, cities, device, window_size: int):
    """Generate a random window and predict — quick sanity check."""
    print(f"\n[Test Mode] Using random normalised input (values in [0,1], W={window_size})")
    C = len(cities)
    window = np.random.rand(C, window_size, len(FEATURE_COLS)).astype(np.float32)

    scaled_preds = predict_from_window(model, adj, window, device)
    real_preds   = inverse_transform_targets(scaled_preds, scalers, cities)

    print_predictions(cities, real_preds, source="random test input")


# ─────────────────────────────────────────────────────────────────────────────
# Mode 2: Predict from a CSV file
# ─────────────────────────────────────────────────────────────────────────────

def _add_temporal_features(df):
    """Add cyclical temporal columns expected by the model."""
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


def run_csv_mode(model, adj, scalers, cities, device, city_name: str,
                 csv_path: str, window_size: int):
    """
    Read a CSV with ≥W rows (hourly), add temporal features, normalise,
    use the last W rows as the input window, predict next hour.
    """
    import pandas as pd

    if city_name not in cities:
        print(f"ERROR: '{city_name}' not in cities list: {cities}")
        sys.exit(1)

    print(f"\n[CSV Mode] City={city_name} | File={csv_path} | W={window_size}")
    df = pd.read_csv(csv_path)

    for dcol in ("datetime", "date", "timestamp", "time", "Date"):
        if dcol in df.columns:
            df["datetime"] = pd.to_datetime(df[dcol])
            df = df.set_index("datetime")
            break

    for col in BASE_FEATURE_COLS:
        if col not in df.columns:
            print(f"  WARNING: Column '{col}' missing — filling with 0")
            df[col] = 0.0

    df = df[BASE_FEATURE_COLS].ffill().bfill().clip(lower=0)
    df = _add_temporal_features(df)
    df = df[FEATURE_COLS]

    if len(df) < window_size:
        print(f"ERROR: CSV has only {len(df)} rows, need at least {window_size}.")
        sys.exit(1)

    raw_window = df.tail(window_size).values.astype(np.float32)

    scaler = scalers[city_name]
    norm_window = scaler.transform(raw_window)

    C = len(cities)
    city_idx = cities.index(city_name)
    full_window = np.zeros((C, window_size, len(FEATURE_COLS)), dtype=np.float32)
    full_window[city_idx] = norm_window

    scaled_preds = predict_from_window(model, adj, full_window, device)
    real_preds   = inverse_transform_targets(scaled_preds, scalers, cities)

    print_predictions([city_name], real_preds[[city_idx]], source=f"last {window_size}h from CSV")


# ─────────────────────────────────────────────────────────────────────────────
# Mode 3: Manual entry
# ─────────────────────────────────────────────────────────────────────────────

def run_manual_mode(model, adj, scalers, cities, device, city_name: str,
                    window_size: int):
    """
    Prompt the user to enter sensor readings.
    Temporal features are auto-computed from the current time.
    """
    import datetime

    if city_name not in cities:
        print(f"ERROR: '{city_name}' not in {cities}")
        sys.exit(1)

    print(f"\n[Manual Mode] City={city_name}")
    print(f"Enter the CURRENT hour's sensor readings (latest values).")
    print(f"The model will use these readings repeated for all {window_size} timesteps.")
    print()

    readings = {}
    for feat in BASE_FEATURE_COLS:
        while True:
            try:
                val = float(input(f"  {feat:15s}: "))
                readings[feat] = val
                break
            except ValueError:
                print("  Please enter a valid number.")

    now = datetime.datetime.now()
    readings["hour_sin"]  = float(np.sin(2 * np.pi * now.hour / 24))
    readings["hour_cos"]  = float(np.cos(2 * np.pi * now.hour / 24))
    readings["dow_sin"]   = float(np.sin(2 * np.pi * now.weekday() / 7))
    readings["dow_cos"]   = float(np.cos(2 * np.pi * now.weekday() / 7))
    readings["month_sin"] = float(np.sin(2 * np.pi * now.month / 12))
    readings["month_cos"] = float(np.cos(2 * np.pi * now.month / 12))

    raw_row = np.array([readings[f] for f in FEATURE_COLS], dtype=np.float32)
    raw_window = np.tile(raw_row, (window_size, 1))

    scaler = scalers[city_name]
    norm_window = scaler.transform(raw_window)

    C = len(cities)
    city_idx = cities.index(city_name)
    full_window = np.zeros((C, window_size, len(FEATURE_COLS)), dtype=np.float32)
    full_window[city_idx] = norm_window

    scaled_preds = predict_from_window(model, adj, full_window, device)
    real_preds   = inverse_transform_targets(scaled_preds, scalers, cities)

    print_predictions([city_name], real_preds[[city_idx]], source="manual input")


# ─────────────────────────────────────────────────────────────────────────────
# Output formatter
# ─────────────────────────────────────────────────────────────────────────────

def print_predictions(cities: list, predictions: np.ndarray, source: str = ""):
    """Pretty-print predicted pollutant concentrations."""
    print()
    print("=" * 58)
    print(f"  NEXT-HOUR FORECAST   (source: {source})")
    print("=" * 58)
    print(f"  {'City':<15} {'PM2.5':>10} {'PM10':>10} {'NO2':>10}")
    print(f"  {'':15} {'(µg/m³)':>10} {'(µg/m³)':>10} {'(µg/m³)':>10}")
    print("  " + "-" * 54)

    for i, city in enumerate(cities):
        pm25, pm10, no2 = predictions[i]
        print(f"  {city:<15} {pm25:>10.2f} {pm10:>10.2f} {no2:>10.2f}")

    print("=" * 58)

    # AQI-style alert for PM2.5
    print("\n  PM2.5 Air Quality Alerts:")
    for i, city in enumerate(cities):
        pm25 = predictions[i, 0]
        if pm25 < 12:
            level, color = "Good", "✅"
        elif pm25 < 35.4:
            level, color = "Moderate", "🟡"
        elif pm25 < 55.4:
            level, color = "Unhealthy for Sensitive Groups", "🟠"
        elif pm25 < 150.4:
            level, color = "Unhealthy", "🔴"
        elif pm25 < 250.4:
            level, color = "Very Unhealthy", "🟣"
        else:
            level, color = "Hazardous", "⚫"
        print(f"  {color} {city:<15} {pm25:.1f} µg/m³ — {level}")

    print()


# ─────────────────────────────────────────────────────────────────────────────
# Main
# ─────────────────────────────────────────────────────────────────────────────

def main():
    parser = argparse.ArgumentParser(description="Air Quality Inference Script")
    parser.add_argument("--config", default="config.yaml")
    parser.add_argument("--model",  default="teacher", choices=["teacher", "student"],
                        help="Which model to use (default: teacher)")
    parser.add_argument("--mode",   default="test",    choices=["test", "csv", "manual"],
                        help="Input mode: test=random, csv=from file, manual=type values")
    parser.add_argument("--city",   default="Delhi",
                        help="City name (for csv/manual mode)")
    parser.add_argument("--input",  default=None,
                        help="Path to CSV file (for csv mode)")
    args = parser.parse_args()

    cfg    = load_config(args.config)
    device = torch.device("cuda" if torch.cuda.is_available() else "cpu")
    cities = [c["name"] for c in cfg["data"]["cities"]]

    print(f"\nDevice : {device}")
    print(f"Model  : {args.model}")
    print(f"Cities : {cities}")

    # Build graph adjacency
    edge_index, edge_weight = build_graph(cfg["data"]["cities"])
    adj = build_normalised_adj(edge_index, edge_weight, num_nodes=len(cities))

    # Load model
    model = load_model(cfg, args.model, device)

    # Load scalers + window size from cache
    scalers, window_size = load_scalers(cfg)
    print(f"Window : {window_size}")

    # Run selected mode
    if args.mode == "test":
        run_test_mode(model, adj, scalers, cities, device, window_size)

    elif args.mode == "csv":
        if args.input is None:
            print("ERROR: --input <path_to_csv> is required for csv mode.")
            sys.exit(1)
        run_csv_mode(model, adj, scalers, cities, device,
                     city_name=args.city, csv_path=args.input,
                     window_size=window_size)

    elif args.mode == "manual":
        run_manual_mode(model, adj, scalers, cities, device,
                        city_name=args.city, window_size=window_size)


if __name__ == "__main__":
    main()
