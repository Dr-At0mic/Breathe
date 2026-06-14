#!/usr/bin/env python
"""
scripts/parity_check_serving.py
===============================
Phase 1 acceptance gate. Verifies the exported serving artifacts in
``model-serving/artifacts`` reproduce the training pipeline:

  1. scalers.json normalisation == CityScaler.transform (per city)
  2. scalers.json denormalisation == CityScaler.inverse_transform (targets)
  3. ONNX (onnxruntime) output == PyTorch student output  (adjacency baked in)

Exits non-zero if any check fails.
"""

from __future__ import annotations

import glob
import json
import os
import pickle
import sys

sys.path.insert(0, os.path.dirname(os.path.dirname(os.path.abspath(__file__))))

import numpy as np
import torch

from src.utils.config import load_config, get_device
from src.models.gcn_transgru import GCNTRANSGRUStudent, build_normalised_adj
from src.data.graph_builder import build_graph
from src.data.preprocessing import run_preprocessing
from src.export.tflite_exporter import StudentInferenceWrapper, resolve_n_features

# scripts/ → ml/training/ → ml/ → <repo root>
REPO_ROOT = os.path.dirname(os.path.dirname(os.path.dirname(
    os.path.dirname(os.path.abspath(__file__)))))
ARTIFACTS = os.path.join(REPO_ROOT, "services", "ml-serving", "artifacts")


def _load_cache(cfg):
    matches = sorted(glob.glob(os.path.join(cfg["data"]["cache_dir"], "preprocessed_*.pkl")),
                     key=os.path.getmtime)
    if not matches:
        return run_preprocessing(cfg)
    with open(matches[-1], "rb") as f:
        return pickle.load(f)


def main() -> None:
    cfg = load_config("config.yaml")
    device = torch.device("cpu")
    pre = _load_cache(cfg)
    cities = pre["cities"]
    target_indices = pre["target_indices"]
    W = pre["window_size"]
    C = len(cities)
    n_feat = resolve_n_features(cfg, pre)
    cfg["teacher_model"]["gcn_in_channels"] = n_feat

    with open(os.path.join(ARTIFACTS, "scalers.json"), encoding="utf-8") as f:
        sj = json.load(f)

    failures = []
    rng = np.random.default_rng(0)

    # ── Check 1 & 2: normalise / denormalise parity ───────────────────────
    max_norm_err = 0.0
    max_denorm_err = 0.0
    for city in cities:
        ref = pre["scalers"][city]
        smin = np.array(sj["scalers"][city]["min"])
        smax = np.array(sj["scalers"][city]["max"])
        sample = rng.normal(size=(5, n_feat)) * 50.0

        ref_norm = ref.transform(sample)
        json_norm = (sample - smin) / np.where((smax - smin) == 0, 1.0, (smax - smin))
        max_norm_err = max(max_norm_err, float(np.abs(ref_norm - json_norm).max()))

        # denormalise targets only
        tnorm = rng.random((5, len(target_indices)))
        full = np.zeros((5, n_feat))
        full[:, target_indices] = tnorm
        ref_denorm = ref.inverse_transform(full)[:, target_indices]
        tmin = smin[target_indices]
        tmax = smax[target_indices]
        json_denorm = tnorm * (tmax - tmin) + tmin
        max_denorm_err = max(max_denorm_err, float(np.abs(ref_denorm - json_denorm).max()))

    print(f"[1] scalers.json normalise   max abs err = {max_norm_err:.3e}")
    print(f"[2] scalers.json denormalise max abs err = {max_denorm_err:.3e}")
    if max_norm_err > 1e-5:
        failures.append("normalise parity")
    if max_denorm_err > 1e-4:
        failures.append("denormalise parity")

    # ── Check 3: ONNX vs PyTorch ──────────────────────────────────────────
    student = GCNTRANSGRUStudent(cfg)
    ckpt = torch.load(cfg["output"]["student_ckpt"], map_location=device, weights_only=False)
    student.load_state_dict(ckpt["model_state"])
    student.eval()

    edge_index, edge_weight = build_graph(
        cities=cfg["data"]["cities"],
        distance_threshold_km=cfg["graph"]["distance_threshold_km"],
        top_k_neighbors=cfg["graph"]["top_k_neighbors"],
        self_loops=cfg["graph"]["self_loops"],
    )
    adj = build_normalised_adj(edge_index, edge_weight, num_nodes=C)
    wrapper = StudentInferenceWrapper(student.cpu(), adj.cpu()).eval()

    x = rng.random((1, C, W, n_feat)).astype(np.float32)
    with torch.no_grad():
        torch_out = wrapper(torch.from_numpy(x)).numpy()

    import onnxruntime as ort
    sess = ort.InferenceSession(os.path.join(ARTIFACTS, "student_air_quality.onnx"),
                                providers=["CPUExecutionProvider"])
    in_name = sess.get_inputs()[0].name
    onnx_out = sess.run(None, {in_name: x})[0]

    onnx_err = float(np.abs(torch_out - onnx_out).max())
    print(f"[3] ONNX vs PyTorch          max abs err = {onnx_err:.3e}")
    if onnx_err > 1e-4:
        failures.append("ONNX parity")

    if failures:
        print("\nPARITY FAILED:", ", ".join(failures))
        sys.exit(1)
    print("\nPARITY OK — serving artifacts reproduce training.")


if __name__ == "__main__":
    if hasattr(sys.stdout, "reconfigure"):
        sys.stdout.reconfigure(encoding="utf-8", errors="replace")
    main()
