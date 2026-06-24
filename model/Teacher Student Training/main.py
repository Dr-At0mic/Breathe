#!/usr/bin/env python
"""
Phase 1 — Air Quality Intelligence Pipeline
============================================
End-to-end orchestrator:

  1.  Load config & set seeds
  2.  Preprocessing  (outlier removal → temporal features → time alignment
                      → normalisation → sliding windows)
  3.  Graph construction  (city spatial graph)
  4.  DataLoaders
  5.  Compute per-target loss weights
  6.  Teacher training  (GCN-TRANSGRU with per-timestep GCN & BiGRU)
  7.  Teacher evaluation (normalised + physical units)
  8.  Knowledge Distillation  (student)
  9.  Student evaluation
  10. Export  (ONNX → TFLite INT8 PTQ)
  11. Visualisations

Run:
  python main.py [--config config.yaml] [--skip-teacher] [--skip-export]
"""

import argparse
import logging
import os
import sys

import numpy as np

sys.path.insert(0, os.path.dirname(os.path.abspath(__file__)))

from src.utils.config import (
    load_config, set_seed, get_device, setup_logging, ensure_dirs
)
from src.data.preprocessing import run_preprocessing
from src.data.graph_builder  import build_graph, city_graph_summary
from src.data.dataset        import build_dataloaders
from src.models.gcn_transgru import (
    GCNTRANSGRUTeacher, GCNTRANSGRUStudent, build_normalised_adj
)
from src.training.train_teacher import train_teacher, evaluate_model
from src.training.train_student import train_student_kd, evaluate_student

logger = logging.getLogger(__name__)


def parse_args():
    p = argparse.ArgumentParser(description="Air Quality Phase-1 Pipeline")
    p.add_argument("--config",        default="config.yaml", help="Path to config.yaml")
    p.add_argument("--skip-teacher",  action="store_true",   help="Skip teacher training (load from ckpt)")
    p.add_argument("--skip-student",  action="store_true",   help="Skip KD student training")
    p.add_argument("--skip-export",   action="store_true",   help="Skip TFLite export")
    p.add_argument("--skip-viz",      action="store_true",   help="Skip visualisation")
    return p.parse_args()


def _compute_target_weights(preprocessed: dict) -> list:
    """Inverse-variance weights so all pollutants contribute equally to loss."""
    cities = preprocessed["cities"]
    splits = preprocessed["splits"]

    all_y = []
    for city in cities:
        _, y_tr = splits[city]["train"]
        all_y.append(y_tr)
    train_targets = np.concatenate(all_y, axis=0)  # (N_total, P)

    target_std = train_targets.std(axis=0) + 1e-8
    weights = 1.0 / target_std
    weights = weights / weights.sum() * len(weights)  # normalise to mean=1

    logger.info(
        f"  Per-target loss weights (inverse-std): "
        f"{dict(zip(preprocessed['target_cols'], weights.tolist()))}"
    )
    return weights.tolist()


def main():
    args = parse_args()

    # ── 1. Config ─────────────────────────────────────────────────────────
    cfg = load_config(args.config)
    setup_logging(cfg["output"]["logs_dir"])
    ensure_dirs(cfg)
    set_seed(cfg["training"]["seed"])
    device = get_device()

    from src.utils.amp import enable_fast_matmul
    enable_fast_matmul()

    logger.info("=" * 60)
    logger.info("  MULTI-CITY AIR QUALITY INTELLIGENCE — PHASE 1")
    logger.info("=" * 60)

    # ── 2. Preprocessing ──────────────────────────────────────────────────
    logger.info("\n[Step 1/8] Data Preprocessing …")

    from src.data.preprocessing import load_city_csv
    city_frames = {}
    raw_dir     = cfg["data"]["raw_dir"]
    time_start  = cfg["data"].get("time_start", "2015-01-01")
    time_end    = cfg["data"].get("time_end")
    for city_cfg in cfg["data"]["cities"]:
        city_name = city_cfg["name"]
        csv_path  = os.path.join(raw_dir, f"{city_name.lower()}.csv")
        if os.path.exists(csv_path):
            city_frames[city_name] = load_city_csv(
                csv_path, city_name, time_start=time_start, time_end=time_end
            )
            logger.info(f"  [REAL DATA] {city_name} loaded from {csv_path}")
        else:
            logger.warning(
                f"  [SYNTHETIC] {city_name}: no CSV found at '{csv_path}' "
                f"— will use synthetic data"
            )

    frames_arg = city_frames if city_frames else None
    preprocessed = run_preprocessing(cfg, city_frames=frames_arg)

    cities    = preprocessed["cities"]
    C         = len(cities)
    feat_cols = preprocessed["feature_cols"]
    F         = len(feat_cols)
    scalers   = preprocessed["scalers"]
    target_indices = preprocessed["target_indices"]

    logger.info(
        f"  Cities: {cities}\n"
        f"  Features ({F}): {feat_cols}\n"
        f"  Targets: {preprocessed['target_cols']}\n"
        f"  Window size W={preprocessed['window_size']}"
    )

    # ── 3. Graph ──────────────────────────────────────────────────────────
    logger.info("\n[Step 2/8] Building Spatial Graph …")
    graph_cfg   = cfg["graph"]
    city_dicts  = cfg["data"]["cities"]
    edge_index, edge_weight = build_graph(
        cities            = city_dicts,
        distance_threshold_km = graph_cfg["distance_threshold_km"],
        top_k_neighbors       = graph_cfg["top_k_neighbors"],
        self_loops            = graph_cfg["self_loops"],
    )
    adj = build_normalised_adj(edge_index, edge_weight, num_nodes=C)
    logger.info(city_graph_summary(city_dicts, edge_index))

    # ── 4. DataLoaders ────────────────────────────────────────────────────
    logger.info("\n[Step 3/8] Building DataLoaders …")
    train_loader, val_loader, test_loader = build_dataloaders(
        preprocessed,
        batch_size  = cfg["training"]["batch_size"],
        num_workers = 0,
    )

    # ── 5. Per-target loss weights ────────────────────────────────────────
    target_weights = _compute_target_weights(preprocessed)

    # Common kwargs for evaluation
    eval_kwargs = dict(
        scalers=scalers,
        cities=cities,
        target_indices=target_indices,
        n_features=F,
    )

    # ── 6. Teacher Training ───────────────────────────────────────────────
    logger.info("\n[Step 4/8] Teacher Model …")
    cfg["teacher_model"]["gcn_in_channels"] = F

    teacher = GCNTRANSGRUTeacher(cfg)
    n_teacher = teacher.count_parameters()
    logger.info(f"  Teacher parameters: {n_teacher:,}")

    if not args.skip_teacher:
        logger.info("  Training teacher …")
        teacher = train_teacher(
            model          = teacher,
            adj            = adj,
            train_loader   = train_loader,
            val_loader     = val_loader,
            cfg            = cfg,
            device         = device,
            target_weights = target_weights,
        )
    else:
        ckpt_path = cfg["output"]["teacher_ckpt"]
        if os.path.exists(ckpt_path):
            import torch
            ckpt = torch.load(ckpt_path, map_location=device, weights_only=False)
            teacher.load_state_dict(ckpt["model_state"])
            teacher = teacher.to(device)
            logger.info(f"  Loaded teacher from {ckpt_path}")
        else:
            logger.warning(f"  No checkpoint found at {ckpt_path} — training from scratch")
            teacher = train_teacher(
                model=teacher, adj=adj,
                train_loader=train_loader, val_loader=val_loader,
                cfg=cfg, device=device, target_weights=target_weights,
            )

    # ── 7. Teacher Evaluation ─────────────────────────────────────────────
    logger.info("\n[Step 5/8] Teacher Evaluation on Test Set …")
    teacher_metrics = evaluate_model(
        teacher, adj.to(device), test_loader, device,
        target_names=preprocessed["target_cols"],
        **eval_kwargs,
    )

    # ── 8. Knowledge Distillation ─────────────────────────────────────────
    logger.info("\n[Step 6/8] Knowledge Distillation (Student) …")
    student = GCNTRANSGRUStudent(cfg)
    n_student = student.count_parameters()
    logger.info(f"  Student parameters: {n_student:,}")

    if not args.skip_student:
        student = train_student_kd(
            teacher      = teacher,
            student      = student,
            adj          = adj,
            train_loader = train_loader,
            val_loader   = val_loader,
            cfg          = cfg,
            device       = device,
        )
    else:
        ckpt_path = cfg["output"]["student_ckpt"]
        if os.path.exists(ckpt_path):
            import torch
            ckpt = torch.load(ckpt_path, map_location=device, weights_only=False)
            student.load_state_dict(ckpt["model_state"])
            student = student.to(device)
            logger.info(f"  Loaded student from {ckpt_path}")

    # ── 9. Student Evaluation ─────────────────────────────────────────────
    logger.info("\n[Step 7/8] Student Evaluation on Test Set …")
    student_metrics = evaluate_student(
        student, adj.to(device), test_loader, device,
        target_names=preprocessed["target_cols"],
        **eval_kwargs,
    )

    # ── Summary table ─────────────────────────────────────────────────────
    logger.info("\n" + "=" * 60)
    logger.info("  MODEL COMPARISON SUMMARY")
    logger.info("=" * 60)
    logger.info(f"  {'Metric':<20} {'Teacher':>12} {'Student':>12}")
    logger.info(f"  {'-'*44}")
    for key in ["MAE", "RMSE", "R2", "sMAPE"]:
        t_val = teacher_metrics.get(key, float("nan"))
        s_val = student_metrics.get(key, float("nan"))
        logger.info(f"  {key:<20} {t_val:>12.4f} {s_val:>12.4f}")
    logger.info(f"  {'Parameters':<20} {n_teacher:>12,} {n_student:>12,}")
    logger.info("=" * 60)

    # ── 10. Export ────────────────────────────────────────────────────────
    if not args.skip_export:
        logger.info("\n[Step 8/8] Exporting to TFLite (INT8 PTQ) …")
        try:
            from src.export.tflite_exporter import (
                export_to_onnx, export_to_tflite, verify_tflite
            )
            import torch
            n_feat = len(preprocessed["feature_cols"])
            onnx_path = export_to_onnx(
                student.cpu(), adj.cpu(), cfg, device, C=C,
                n_features=n_feat, preprocessed=preprocessed,
            )
            tflite_path = export_to_tflite(onnx_path, cfg, preprocessed)
            verify_tflite(
                tflite_path, student, adj, cfg, C=C,
                n_features=n_feat, preprocessed=preprocessed,
            )
        except Exception as exc:
            logger.error(f"Export failed (non-fatal): {exc}")
            if os.path.exists(cfg["output"]["onnx_path"]):
                logger.info(f"ONNX model is available at: {cfg['output']['onnx_path']}")
    else:
        logger.info("  Skipping export (--skip-export flag set)")

    # ── 11. Visualisations ────────────────────────────────────────────────
    if not args.skip_viz:
        logger.info("\nGenerating visualisations …")
        plot_dir = os.path.join(cfg["output"]["logs_dir"], "plots")
        try:
            from src.utils.visualisation import (
                plot_loss_curves, plot_predictions, plot_residuals,
                plot_city_pollution_heatmap, plot_window_distributions,
            )
            plot_window_distributions(preprocessed, save_dir=plot_dir)
            logger.info("  Visualisations saved to logs/plots/")
        except Exception as exc:
            logger.warning(f"Visualisation error (non-fatal): {exc}")

    logger.info("\n✓ Phase 1 pipeline complete.")


if __name__ == "__main__":
    main()
