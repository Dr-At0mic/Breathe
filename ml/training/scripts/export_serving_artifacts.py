#!/usr/bin/env python
"""
scripts/export_serving_artifacts.py
===================================
Phase 1 — write the server-side inference contract to ``model-serving/artifacts``:

    student_air_quality.onnx   (student, adjacency baked in; input (1,C,W,F))
    scalers.json               (per-city MinMax data_min_/data_max_ for the 14 features)
    model_metadata.json        (I/O contract, city order, feature/target order, version)

The ONNX, scalers and metadata together fully reproduce the training
normalisation/denormalisation so the FastAPI service produces identical numbers.
"""

from __future__ import annotations

import datetime as dt
import glob
import json
import logging
import os
import pickle
import shutil
import sys

sys.path.insert(0, os.path.dirname(os.path.dirname(os.path.abspath(__file__))))

import numpy as np
import torch

from src.utils.config import load_config, get_device, setup_logging
from src.models.gcn_transgru import GCNTRANSGRUStudent, build_normalised_adj
from src.data.graph_builder import build_graph
from src.data.preprocessing import run_preprocessing
from src.export.tflite_exporter import export_to_onnx, resolve_n_features

logger = logging.getLogger(__name__)

MODEL_VERSION = "student-29city-v1"
# scripts/ → ml/training/ → ml/ → <repo root>
REPO_ROOT = os.path.dirname(os.path.dirname(os.path.dirname(
    os.path.dirname(os.path.abspath(__file__)))))
ARTIFACTS = os.path.join(REPO_ROOT, "services", "ml-serving", "artifacts")


def _load_cache(cfg: dict) -> dict:
    pattern = os.path.join(cfg["data"]["cache_dir"], "preprocessed_*.pkl")
    matches = sorted(glob.glob(pattern), key=os.path.getmtime)
    if not matches:
        logger.info("No preprocessing cache — rebuilding from raw CSVs …")
        return run_preprocessing(cfg)
    logger.info(f"Loading preprocessing cache: {matches[-1]}")
    with open(matches[-1], "rb") as f:
        return pickle.load(f)


def main() -> None:
    cfg = load_config("config.yaml")
    setup_logging(cfg["output"]["logs_dir"])
    device = get_device()
    os.makedirs(ARTIFACTS, exist_ok=True)

    pre = _load_cache(cfg)
    cities = pre["cities"]
    feature_cols = pre["feature_cols"]
    target_cols = pre["target_cols"]
    target_indices = pre["target_indices"]
    W = pre["window_size"]
    C = len(cities)
    n_feat = resolve_n_features(cfg, pre)
    cfg["teacher_model"]["gcn_in_channels"] = n_feat

    # ── student + adjacency ───────────────────────────────────────────────
    ckpt_path = cfg["output"]["student_ckpt"]
    student = GCNTRANSGRUStudent(cfg)
    ckpt = torch.load(ckpt_path, map_location=device, weights_only=False)
    student.load_state_dict(ckpt["model_state"])
    student = student.eval()

    edge_index, edge_weight = build_graph(
        cities=cfg["data"]["cities"],
        distance_threshold_km=cfg["graph"]["distance_threshold_km"],
        top_k_neighbors=cfg["graph"]["top_k_neighbors"],
        self_loops=cfg["graph"]["self_loops"],
    )
    adj = build_normalised_adj(edge_index, edge_weight, num_nodes=C)

    # ── ONNX (writes to exports/, then copy to artifacts/) ────────────────
    onnx_src = export_to_onnx(student, adj, cfg, device, C=C,
                              n_features=n_feat, preprocessed=pre)
    onnx_dst = os.path.join(ARTIFACTS, "student_air_quality.onnx")
    shutil.copyfile(onnx_src, onnx_dst)
    logger.info(f"ONNX → {onnx_dst}")

    # ── scalers.json ──────────────────────────────────────────────────────
    scalers_out = {}
    for city in cities:
        sk = pre["scalers"][city].scaler  # sklearn MinMaxScaler
        scalers_out[city] = {
            "min": np.asarray(sk.data_min_, dtype=float).tolist(),
            "max": np.asarray(sk.data_max_, dtype=float).tolist(),
        }
    scalers_path = os.path.join(ARTIFACTS, "scalers.json")
    with open(scalers_path, "w", encoding="utf-8") as f:
        json.dump({
            "feature_range": [0.0, 1.0],
            "features": feature_cols,
            "scalers": scalers_out,
        }, f, indent=2)
    logger.info(f"scalers.json → {scalers_path} ({len(scalers_out)} cities)")

    # ── model_metadata.json ───────────────────────────────────────────────
    city_coords = {c["name"]: {"lat": c["lat"], "lon": c["lon"]}
                   for c in cfg["data"]["cities"]}
    meta = {
        "model_version": MODEL_VERSION,
        "created_utc": dt.datetime.utcnow().isoformat() + "Z",
        "framework": "onnxruntime",
        "input": {
            "name": "input_window",
            "shape": [1, C, W, n_feat],
            "dtype": "float32",
            "layout": "(batch, city, window, feature)",
            "normalized": True,
        },
        "output": {
            "name": "pollutant_forecast",
            "shape": [1, C, len(target_cols)],
            "dtype": "float32",
            "layout": "(batch, city, pollutant)",
            "normalized": True,
        },
        "window_size": W,
        "num_cities": C,
        "num_features": n_feat,
        "cities": cities,
        "city_coords": [{"name": c, **city_coords.get(c, {})} for c in cities],
        "feature_cols": feature_cols,
        "base_feature_cols": feature_cols[:8],
        "temporal_cols": feature_cols[8:],
        "target_cols": target_cols,
        "target_indices": target_indices,
        "normalization": "per-city MinMax (0,1); scaled=(x-min)/(max-min)",
        "training_time_end": cfg["data"].get("time_end"),
        "graph": {
            "distance_threshold_km": cfg["graph"]["distance_threshold_km"],
            "top_k_neighbors": cfg["graph"]["top_k_neighbors"],
        },
    }
    meta_path = os.path.join(ARTIFACTS, "model_metadata.json")
    with open(meta_path, "w", encoding="utf-8") as f:
        json.dump(meta, f, indent=2)
    logger.info(f"model_metadata.json → {meta_path}")

    print(f"\n[export-serving] Done. Artifacts in {ARTIFACTS}")
    print(f"  cities={C}  W={W}  F={n_feat}  targets={target_cols}  version={MODEL_VERSION}")

    mobile_ml = os.path.join(REPO_ROOT, "apps", "mobile", "assets", "ml")
    os.makedirs(mobile_ml, exist_ok=True)
    for name in ("student_air_quality.onnx", "scalers.json", "model_metadata.json"):
        shutil.copy2(os.path.join(ARTIFACTS, name), os.path.join(mobile_ml, name))
    logger.info(f"Synced on-device assets → {mobile_ml}")


if __name__ == "__main__":
    if hasattr(sys.stdout, "reconfigure"):
        sys.stdout.reconfigure(encoding="utf-8", errors="replace")
    main()
