#!/usr/bin/env python
"""
scripts/parity_check_serving.py
===============================
Phase 1 acceptance gate: prove the serving artifacts reproduce training exactly.

Three checks:
  1. scalers.json normalization  ==  CityScaler.transform        (raw → scaled)
  2. scalers.json denormalization == CityScaler.inverse_transform (scaled → µg/m³)
  3. ONNX (onnxruntime, adj baked in) == torch student forward    (scaled → preds)

Run from the model repo (needs torch + checkpoint + cache):
  python scripts/parity_check_serving.py
"""

from __future__ import annotations

import glob
import json
import os
import pickle
import sys

sys.path.insert(0, os.path.dirname(os.path.dirname(os.path.abspath(__file__))))

import numpy as np
import onnxruntime as ort
import torch

from src.data.graph_builder import build_graph
from src.models.gcn_transgru import GCNTRANSGRUStudent, build_normalised_adj
from src.utils.config import load_config

ARTIFACTS = os.path.abspath(os.path.join("..", "..", "model-serving", "artifacts"))


def _load_scalers_json():
    with open(os.path.join(ARTIFACTS, "scalers.json"), encoding="utf-8") as f:
        return json.load(f)


def main() -> None:
    cfg = load_config("config.yaml")
    cache_path = sorted(glob.glob(os.path.join(cfg["data"]["cache_dir"], "preprocessed_*.pkl")))[-1]
    with open(cache_path, "rb") as f:
        cache = pickle.load(f)

    cities = cache["cities"]
    feature_cols = cache["feature_cols"]
    target_indices = cache["target_indices"]
    W = cache["window_size"]
    C, F = len(cities), len(feature_cols)

    sdoc = _load_scalers_json()
    assert sdoc["cities"] == cities, "city order mismatch between cache and scalers.json"
    assert sdoc["feature_cols"] == feature_cols, "feature order mismatch"

    # Build serving min/range matrices (same logic as app/inference.py).
    mins = np.array([sdoc["scalers"][c]["data_min"] for c in cities], dtype=np.float64)
    maxs = np.array([sdoc["scalers"][c]["data_max"] for c in cities], dtype=np.float64)
    rng = maxs - mins
    rng[rng == 0.0] = 1.0

    rng_state = np.random.default_rng(0)

    # ── Check 1 & 2: normalization parity vs CityScaler ───────────────
    max_norm_err = 0.0
    max_inv_err = 0.0
    for ci, city in enumerate(cities):
        sk = cache["scalers"][city]
        raw = rng_state.uniform(-5, 400, size=(W, F)).astype(np.float64)

        sk_scaled = sk.transform(raw)
        serv_scaled = (raw - mins[ci]) / rng[ci]
        max_norm_err = max(max_norm_err, np.abs(sk_scaled - serv_scaled).max())

        scaled_targets = rng_state.uniform(0, 1, size=(len(target_indices),))
        # CityScaler inverse via dummy full-feature row (mirrors predict.py)
        dummy = np.zeros((1, F))
        dummy[0, target_indices] = scaled_targets
        sk_inv = sk.inverse_transform(dummy)[0, target_indices]
        serv_inv = scaled_targets * rng[ci, target_indices] + mins[ci, target_indices]
        max_inv_err = max(max_inv_err, np.abs(sk_inv - serv_inv).max())

    # ── Check 3: ONNX vs torch student ────────────────────────────────
    cfg["teacher_model"]["gcn_in_channels"] = F
    student = GCNTRANSGRUStudent(cfg)
    ckpt = torch.load(cfg["output"]["student_ckpt"], map_location="cpu", weights_only=False)
    student.load_state_dict(ckpt["model_state"])
    student.eval()

    edge_index, edge_weight = build_graph(
        cities=cfg["data"]["cities"],
        distance_threshold_km=cfg["graph"]["distance_threshold_km"],
        top_k_neighbors=cfg["graph"]["top_k_neighbors"],
        self_loops=cfg["graph"]["self_loops"],
    )
    adj = build_normalised_adj(edge_index, edge_weight, num_nodes=C)

    window = rng_state.uniform(0, 1, size=(C, W, F)).astype(np.float32)
    with torch.no_grad():
        torch_out, _ = student(torch.from_numpy(window[None]), adj)
    torch_out = torch_out.squeeze(0).numpy()  # (C, T)

    onnx_path = os.path.join(ARTIFACTS, "student_air_quality.onnx")
    sess = ort.InferenceSession(onnx_path, providers=["CPUExecutionProvider"])
    in_name = sess.get_inputs()[0].name
    out_name = sess.get_outputs()[0].name
    onnx_out = sess.run([out_name], {in_name: window[None]})[0].reshape(C, -1)

    max_onnx_err = np.abs(torch_out - onnx_out).max()

    print("=" * 60)
    print("  Phase 1 — serving parity check")
    print("=" * 60)
    print(f"  cities={C}  W={W}  F={F}  targets={len(target_indices)}")
    print(f"  [1] normalize   max|Δ| vs CityScaler          : {max_norm_err:.2e}")
    print(f"  [2] denormalize max|Δ| vs inverse_transform   : {max_inv_err:.2e}")
    print(f"  [3] ONNX vs torch student max|Δ| (normalized) : {max_onnx_err:.2e}")
    print("-" * 60)

    ok = max_norm_err < 1e-5 and max_inv_err < 1e-5 and max_onnx_err < 1e-4
    if ok:
        print("  [PASS] serving artifacts reproduce training within tolerance")
    else:
        print("  [FAIL] tolerance exceeded — investigate before deploying")
        sys.exit(1)


if __name__ == "__main__":
    main()
