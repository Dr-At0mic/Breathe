#!/usr/bin/env python
"""
Export checkpoints/student_best.pt to ONNX + TFLite without retraining.

Uses the saved student weights and the preprocessing cache for calibration.

Usage:
  python scripts/export_only.py
  python scripts/export_only.py --config config.yaml
  inv export
"""

import argparse
import glob
import logging
import os
import pickle
import sys

sys.path.insert(0, os.path.dirname(os.path.dirname(os.path.abspath(__file__))))

import torch

from src.utils.config import load_config, get_device, setup_logging
from src.models.gcn_transgru import GCNTRANSGRUStudent, build_normalised_adj
from src.data.graph_builder import build_graph
from src.data.preprocessing import run_preprocessing
from src.export.tflite_exporter import (
    export_to_onnx,
    export_to_tflite,
    verify_tflite,
    resolve_n_features,
)

logger = logging.getLogger(__name__)


def _load_preprocessed_cache(cfg: dict) -> dict:
    pattern = os.path.join(cfg["data"]["cache_dir"], "preprocessed_*.pkl")
    matches = sorted(glob.glob(pattern))
    if not matches:
        logger.info("No preprocessing cache — rebuilding from raw CSVs …")
        return run_preprocessing(cfg)
    path = matches[-1]
    logger.info(f"Loading preprocessing cache: {path}")
    with open(path, "rb") as f:
        return pickle.load(f)


def main():
    parser = argparse.ArgumentParser(description="Export student checkpoint to ONNX/TFLite")
    parser.add_argument("--config", default="config.yaml")
    parser.add_argument("--skip-tflite", action="store_true", help="ONNX only")
    parser.add_argument("--skip-verify", action="store_true")
    args = parser.parse_args()

    cfg = load_config(args.config)
    setup_logging(cfg["output"]["logs_dir"])
    device = get_device()

    ckpt_path = cfg["output"]["student_ckpt"]
    if not os.path.isfile(ckpt_path):
        logger.error(f"Student checkpoint not found: {ckpt_path}")
        logger.error("Run 'inv train' first.")
        sys.exit(1)

    preprocessed = _load_preprocessed_cache(cfg)
    n_feat = resolve_n_features(cfg, preprocessed)
    cities = preprocessed["cities"]
    C = len(cities)

    cfg["teacher_model"]["gcn_in_channels"] = n_feat

    logger.info(f"Loading student from {ckpt_path}")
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

    logger.info(f"Exporting student ({student.count_parameters():,} params), F={n_feat}, C={C}")

    onnx_path = export_to_onnx(
        student, adj, cfg, device, C=C,
        n_features=n_feat, preprocessed=preprocessed,
    )
    logger.info(f"ONNX: {onnx_path}")

    if not args.skip_tflite:
        try:
            tflite_path = export_to_tflite(onnx_path, cfg, preprocessed)
            logger.info(f"TFLite: {tflite_path}")
            if not args.skip_verify:
                verify_tflite(
                    tflite_path, student, adj, cfg, C=C,
                    n_features=n_feat, preprocessed=preprocessed,
                )
        except Exception as exc:
            logger.warning(f"TFLite conversion failed (ONNX export is OK): {exc}")
            logger.warning(
                "Use exports/student_air_quality.onnx for deployment, or "
                "inv export --onnx-only. TFLite needs a simpler student arch for onnx2tf."
            )

    logger.info("Export complete.")


if __name__ == "__main__":
    main()
