#!/usr/bin/env python
"""
scripts/export_serving_artifacts.py
===================================
Phase 1 — export the inference contract for the ML serving microservice.

Reads the trained student ONNX + the preprocessing cache and writes two
versioned, framework-agnostic JSON artifacts plus a copy of the ONNX into
``model-serving/artifacts/`` so the FastAPI service (and any client) can
reproduce training normalization exactly without importing torch/sklearn.

Outputs
-------
  model-serving/artifacts/student_air_quality.onnx   (copied)
  model-serving/artifacts/scalers.json               (per-city MinMax min/max)
  model-serving/artifacts/model_metadata.json         (I/O contract + cities)

The scaler math replicates sklearn MinMaxScaler(feature_range=(0,1)):
  data_range = max(data_max - data_min, eps→1)   # sklearn _handle_zeros_in_scale
  x_scaled   = (x - data_min) / data_range
  x          = x_scaled * data_range + data_min   # inverse

Usage
-----
  python scripts/export_serving_artifacts.py
  inv export-serving        (see tasks.py)
"""

from __future__ import annotations

import argparse
import datetime as _dt
import glob
import hashlib
import json
import os
import pickle
import sys

sys.path.insert(0, os.path.dirname(os.path.dirname(os.path.abspath(__file__))))

import numpy as np

from src.utils.config import load_config


def _latest_cache(cfg: dict) -> str:
    pattern = os.path.join(cfg["data"]["cache_dir"], "preprocessed_*.pkl")
    matches = sorted(glob.glob(pattern))
    if not matches:
        raise SystemExit(
            f"No preprocessing cache under {cfg['data']['cache_dir']}. Run training first."
        )
    return matches[-1]


def _sha256(path: str) -> str:
    h = hashlib.sha256()
    with open(path, "rb") as f:
        for chunk in iter(lambda: f.read(1 << 20), b""):
            h.update(chunk)
    return h.hexdigest()


def main() -> None:
    ap = argparse.ArgumentParser(description="Export serving artifacts (scalers + metadata)")
    ap.add_argument("--config", default="config.yaml")
    ap.add_argument(
        "--out",
        default=os.path.join("..", "..", "model-serving", "artifacts"),
        help="Output artifacts directory (default: repo-root model-serving/artifacts)",
    )
    args = ap.parse_args()

    cfg = load_config(args.config)
    cache_path = _latest_cache(cfg)
    with open(cache_path, "rb") as f:
        cache = pickle.load(f)

    cities = list(cache["cities"])
    feature_cols = list(cache["feature_cols"])
    target_cols = list(cache["target_cols"])
    target_indices = [int(i) for i in cache["target_indices"]]
    window_size = int(cache["window_size"])

    cfg_cities = {c["name"]: c for c in cfg["data"]["cities"]}

    # ── scalers.json ──────────────────────────────────────────────────
    scalers_out: dict[str, dict] = {}
    for city in cities:
        sk = cache["scalers"][city].scaler  # underlying sklearn MinMaxScaler
        data_min = np.asarray(sk.data_min_, dtype=float)
        data_max = np.asarray(sk.data_max_, dtype=float)
        if len(data_min) != len(feature_cols):
            raise SystemExit(
                f"{city}: scaler has {len(data_min)} features, expected {len(feature_cols)}"
            )
        scalers_out[city] = {
            "data_min": [round(float(x), 8) for x in data_min],
            "data_max": [round(float(x), 8) for x in data_max],
        }

    out_dir = os.path.abspath(args.out)
    os.makedirs(out_dir, exist_ok=True)

    scalers_doc = {
        "schema_version": 1,
        "normalization": "minmax",
        "feature_range": [0.0, 1.0],
        "feature_cols": feature_cols,
        "target_cols": target_cols,
        "target_indices": target_indices,
        "window_size": window_size,
        "cities": cities,
        "scalers": scalers_out,
    }
    scalers_path = os.path.join(out_dir, "scalers.json")
    with open(scalers_path, "w", encoding="utf-8") as f:
        json.dump(scalers_doc, f, indent=2)

    # ── copy ONNX ─────────────────────────────────────────────────────
    onnx_src = cfg["output"]["onnx_path"]
    onnx_dst = os.path.join(out_dir, "student_air_quality.onnx")
    onnx_sha = None
    if os.path.isfile(onnx_src):
        import shutil

        shutil.copyfile(onnx_src, onnx_dst)
        onnx_sha = _sha256(onnx_dst)
    else:
        print(f"WARNING: ONNX not found at {onnx_src}; run 'inv export' first.")

    # ── model_metadata.json ───────────────────────────────────────────
    date_tag = _dt.date.today().strftime("%Y%m%d")
    model_version = f"9.0-{len(cities)}c-{date_tag}"
    city_nodes = []
    for idx, city in enumerate(cities):
        cc = cfg_cities.get(city, {})
        city_nodes.append(
            {
                "node_index": idx,
                "name": city,
                "lat": cc.get("lat"),
                "lon": cc.get("lon"),
            }
        )

    metadata = {
        "schema_version": 1,
        "model_version": model_version,
        "framework": "onnxruntime",
        "onnx_file": "student_air_quality.onnx",
        "onnx_sha256": onnx_sha,
        "input_name": "input_window",
        "output_name": "pollutant_forecast",
        "input_shape": [1, len(cities), window_size, len(feature_cols)],
        "output_shape": [1, len(cities), len(target_cols)],
        "num_cities": len(cities),
        "window_size": window_size,
        "feature_cols": feature_cols,
        "base_feature_cols": feature_cols[: len(feature_cols) - 6],
        "temporal_cols": feature_cols[len(feature_cols) - 6:],
        "target_cols": target_cols,
        "target_indices": target_indices,
        "forecast_steps": int(cfg["data"].get("forecast_steps", 1) or 1),
        "trained_window": {
            "time_start": cfg["data"].get("time_start"),
            "time_end": cfg["data"].get("time_end"),
        },
        "cities": city_nodes,
        "generated_at": _dt.datetime.now().isoformat(timespec="seconds"),
        "source_cache": os.path.basename(cache_path),
    }
    meta_path = os.path.join(out_dir, "model_metadata.json")
    with open(meta_path, "w", encoding="utf-8") as f:
        json.dump(metadata, f, indent=2)

    print("Serving artifacts written:")
    print(f"  {scalers_path}")
    print(f"  {meta_path}")
    print(f"  {onnx_dst}  (sha256={onnx_sha[:12] + '…' if onnx_sha else 'MISSING'})")
    print(f"  model_version = {model_version} | cities = {len(cities)} | W = {window_size}")


if __name__ == "__main__":
    main()
