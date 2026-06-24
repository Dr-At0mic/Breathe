#!/usr/bin/env python
"""
eval_post_training.py — Evaluate checkpoints on a **later time slice** not used in training.

The training pipeline (`load_city_csv` defaults) only loads rows through
``data.time_end`` (2015–2020). Merged raw CSVs often contain 2021+. This script:

  1. Loads the **frozen** preprocessing cache (scalers + city order).
  2. Reloads raw CSVs from ``evaluation.post_training_slice_start`` onward.
  3. Applies the **same** scalers (no refit), builds sliding windows, runs inference.
  4. Writes ``logs/eval_reports/eval_post_training_<timestamp>.pdf``.

Usage:
  inv test-external
  python scripts/eval_post_training.py --model both
  python scripts/eval_post_training.py --model teacher --no-pdf
"""

from __future__ import annotations

import argparse
import logging
import os
import pickle
import sys
import time

sys.path.insert(0, os.path.dirname(os.path.dirname(os.path.abspath(__file__))))

import torch
import numpy as np

if hasattr(sys.stdout, "reconfigure"):
    sys.stdout.reconfigure(encoding="utf-8", errors="replace")
if hasattr(sys.stderr, "reconfigure"):
    sys.stderr.reconfigure(encoding="utf-8", errors="replace")

from src.utils.config import (
    load_config,
    set_seed,
    get_device,
    setup_logging,
    ensure_dirs,
)
from src.data.preprocessing import (
    build_post_training_eval_tensors,
    get_preprocessing_cache_path,
)
from src.data.graph_builder import build_graph
from src.data.dataset import build_oos_eval_loader
from src.models.gcn_transgru import (
    GCNTRANSGRUTeacher,
    GCNTRANSGRUStudent,
    build_normalised_adj,
)
from src.utils.metrics import compute_metrics
from src.utils.eval_pdf_report import write_eval_pdf

logger = logging.getLogger(__name__)

GATE_R2_MIN = 0.50
GATE_MAE_MAX = 0.20

SECTION = "=" * 65
DIVIDER = "-" * 65


def parse_args():
    p = argparse.ArgumentParser(
        description="Evaluate models on post-training (out-of-time) real CSV data."
    )
    p.add_argument("--config", default="config.yaml")
    p.add_argument("--model", default="both", choices=["teacher", "student", "both"])
    p.add_argument("--no-pdf", action="store_true")
    p.add_argument(
        "--strict-gates",
        action="store_true",
        help="Exit with code 1 if normalised R²/MAE gates fail (default: off — OOD often violates in-sample gates)",
    )
    return p.parse_args()


@torch.no_grad()
def _run_inference(model, adj, loader, device):
    model.eval()
    all_preds, all_targets = [], []
    for X_batch, y_batch in loader:
        X_batch = X_batch.to(device)
        logits, _ = model(X_batch, adj)
        B, C, P = logits.shape
        all_preds.append(logits.view(B * C, P).cpu())
        all_targets.append(y_batch.view(B * C, P))
    preds = torch.cat(all_preds, dim=0).numpy()
    targets = torch.cat(all_targets, dim=0).numpy()
    return preds, targets


def _print_report(label, metrics, target_names, n_params, elapsed_s):
    print(f"\n{SECTION}")
    print(f"  {label}  —  {n_params:,} params  |  inference {elapsed_s:.2f}s")
    print(SECTION)
    for key in ["MAE", "RMSE", "R2", "sMAPE"]:
        val = metrics.get(key, float("nan"))
        suf = "%" if key == "sMAPE" else ""
        print(f"  {key:<28} {val:>12.4f}{suf}")
    print(f"\n  Per-pollutant:")
    print(f"  {'Target':<12} {'MAE':>8} {'RMSE':>8} {'R2':>8} {'sMAPE %':>10}")
    for name in target_names:
        print(
            f"  {name:<12} {metrics.get(f'MAE_{name}', 0):>8.4f} "
            f"{metrics.get(f'RMSE_{name}', 0):>8.4f} "
            f"{metrics.get(f'R2_{name}', 0):>8.4f} "
            f"{metrics.get(f'sMAPE_{name}', 0):>10.2f}"
        )
    print(SECTION)


def _check_gate(label, metrics) -> bool:
    ok = True
    r2 = metrics.get("R2", float("nan"))
    mae = metrics.get("MAE", float("nan"))
    if r2 < GATE_R2_MIN:
        print(f"  [FAIL] {label} R2 = {r2:.4f} < {GATE_R2_MIN}")
        ok = False
    if mae > GATE_MAE_MAX:
        print(f"  [FAIL] {label} MAE = {mae:.4f} > {GATE_MAE_MAX}")
        ok = False
    if ok:
        print(f"  [PASS] {label}")
    return ok


def main():
    args = parse_args()
    cfg = load_config(args.config)
    setup_logging(cfg["output"]["logs_dir"])
    ensure_dirs(cfg)
    set_seed(cfg["training"]["seed"])
    device = get_device()

    cache_path = get_preprocessing_cache_path(cfg)
    if not os.path.isfile(cache_path):
        print(f"ERROR: training preprocessing cache not found:\n  {cache_path}")
        print("Run  inv train  or  inv test  once to build the cache, then retry.")
        sys.exit(2)

    with open(cache_path, "rb") as f:
        training_cache = pickle.load(f)

    print(f"\n{SECTION}")
    print("  POST-TRAINING (OUT-OF-TIME) EVALUATION")
    print(f"  {time.strftime('%Y-%m-%d %H:%M:%S')}")
    print(f"  Device     : {device}")
    print(f"  Models     : {args.model}")
    print(f"  Cache      : {cache_path}")
    ev = cfg.get("evaluation", {})
    print(f"  OOS from   : {ev.get('post_training_slice_start', '2021-01-01')}")
    end_disp = ev.get("post_training_slice_end")
    print(f"  OOS until  : {end_disp or 'latest in CSV'}")
    print(
        f"  Training CSV cutoff (fit period) : through {cfg['data'].get('time_end', '2020-12-31')}"
    )
    print(SECTION)

    xy_dict, meta = build_post_training_eval_tensors(cfg, training_cache)
    cities = training_cache["cities"]
    target_cols = training_cache["target_cols"]
    F = len(training_cache["feature_cols"])

    eval_loader = build_oos_eval_loader(
        xy_dict,
        cities,
        cfg["training"]["batch_size"],
        num_workers=0,
    )

    g_cfg = cfg["graph"]
    edge_index, edge_weight = build_graph(
        cities=cfg["data"]["cities"],
        distance_threshold_km=g_cfg["distance_threshold_km"],
        top_k_neighbors=g_cfg["top_k_neighbors"],
        self_loops=g_cfg["self_loops"],
    )
    adj = build_normalised_adj(edge_index, edge_weight, num_nodes=len(cities)).to(
        device
    )
    cfg["teacher_model"]["gcn_in_channels"] = F

    results = {}
    pdf_pack = {}
    exit_code = 0
    n_params = {}

    if args.model in ("teacher", "both"):
        ckpt_path = cfg["output"]["teacher_ckpt"]
        if not os.path.exists(ckpt_path):
            print(f"ERROR: missing teacher checkpoint: {ckpt_path}")
            sys.exit(2)
        teacher = GCNTRANSGRUTeacher(cfg).to(device)
        teacher.load_state_dict(torch.load(ckpt_path, map_location=device)["model_state"])
        n_params["Teacher"] = teacher.count_parameters()
        t0 = time.time()
        preds, targets = _run_inference(teacher, adj, eval_loader, device)
        elapsed = time.time() - t0
        metrics = compute_metrics(preds, targets, pollutant_names=target_cols)
        results["Teacher"] = metrics
        pdf_pack["Teacher"] = {
            "metrics": metrics,
            "preds": preds,
            "targets": targets,
            "n_params": n_params["Teacher"],
            "elapsed_s": elapsed,
        }
        _print_report("TEACHER (post-training)", metrics, target_cols, n_params["Teacher"], elapsed)

    if args.model in ("student", "both"):
        ckpt_path = cfg["output"]["student_ckpt"]
        if not os.path.exists(ckpt_path):
            print(f"ERROR: missing student checkpoint: {ckpt_path}")
            sys.exit(2)
        student = GCNTRANSGRUStudent(cfg).to(device)
        student.load_state_dict(torch.load(ckpt_path, map_location=device)["model_state"])
        n_params["Student"] = student.count_parameters()
        t0 = time.time()
        preds, targets = _run_inference(student, adj, eval_loader, device)
        elapsed = time.time() - t0
        metrics = compute_metrics(preds, targets, pollutant_names=target_cols)
        results["Student"] = metrics
        pdf_pack["Student"] = {
            "metrics": metrics,
            "preds": preds,
            "targets": targets,
            "n_params": n_params["Student"],
            "elapsed_s": elapsed,
        }
        _print_report("STUDENT (post-training)", metrics, target_cols, n_params["Student"], elapsed)

    if len(results) == 2:
        print(f"\n{SECTION}")
        print("  COMPARISON (post-training)")
        print(SECTION)
        print(f"  {'Metric':<20} {'Teacher':>12} {'Student':>12} {'Delta':>12}")
        for key in ["MAE", "RMSE", "R2", "sMAPE"]:
            a, b = results["Teacher"][key], results["Student"][key]
            print(f"  {key:<20} {a:>12.4f} {b:>12.4f} {a - b:>+12.4f}")
        print(SECTION)

    print(f"\n{DIVIDER}\n  Quality gates (normalised, same thresholds as `inv test`)\n{DIVIDER}")
    for label, m in results.items():
        passed = _check_gate(label, m)
        if not passed and args.strict_gates:
            exit_code = 1
    if not args.strict_gates:
        print(
            "  (OOD time slice: gates are informational only. "
            "Pass --strict-gates to fail the run when gates miss.)"
        )

    if not args.no_pdf and pdf_pack:
        report_dir = os.path.join(cfg["output"]["logs_dir"], "eval_reports")
        os.makedirs(report_dir, exist_ok=True)
        ts = time.strftime("%Y%m%d_%H%M%S")
        pdf_path = os.path.join(report_dir, f"eval_post_training_{ts}.pdf")
        summary = [
            "OUT-OF-TIME evaluation: timestamps are AFTER the training CSV cutoff.",
            (
                f"Aligned window range: {meta['aligned_start']} → {meta['aligned_end']} "
                f"({meta['n_windows']:,} multi-city windows)."
            ),
            (
                f"OOS slice config: start={meta['post_training_slice_start']!r}, "
                f"end={meta['post_training_slice_end_config']!r}."
            ),
            (
                f"Scalars: reused from training cache (no refit). "
                f"Training fit used rows through {meta['training_time_end_cfg']!r} in the default loader."
            ),
            f"Device: {device} | config: {args.config}",
            f"Models: {', '.join(pdf_pack.keys())}",
        ]
        written = write_eval_pdf(
            pdf_path,
            title="Air quality — post-training / OOD time evaluation",
            summary_lines=summary,
            target_names=target_cols,
            models=pdf_pack,
        )
        print(f"\n  PDF: {written}\n")

    sys.exit(exit_code)


if __name__ == "__main__":
    main()
