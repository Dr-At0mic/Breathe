#!/usr/bin/env python
"""
test_model.py - Evaluate trained models on the held-out TEST split.
=====================================================================

Usage (via invoke):
    inv test                        # evaluate both teacher & student
    inv test --model teacher        # teacher only
    inv test --model student        # student only
    inv test --no-cache             # force re-preprocessing (ignore cache)

The test split is the chronologically LAST portion of each city's sliding
windows (config `test_ratio`, default 15 %) — real CPCB-style hourly rows
from `data/raw/*.csv`, never used during training or validation.

This is NOT synthetic data unless raw CSVs are missing (preprocessing then
falls back to `generate_synthetic_data`). Use `--require-real-data` to fail
fast when any expected city CSV is absent.

Inference uses the real test DataLoader — not random tensors. A PDF report
(metrics, parity plots, sample table) is written to ``logs/eval_reports/``
unless you pass ``--no-pdf``.

Metrics reported
----------------
  Overall  : MAE, RMSE, R2, MAPE
  Per-target: above 4 metrics x PM2.5, PM10, NO2

Exit codes
----------
  0  -- all quality gates passed  (R2 >= 0.50 and MAE <= 0.20 in normalised space)
  1  -- one or more gates failed
  2  -- checkpoint(s) missing
"""

import argparse
import logging
import os
import sys
import time

# Make the project root importable
sys.path.insert(0, os.path.dirname(os.path.dirname(os.path.abspath(__file__))))

import torch
import numpy as np

# Force UTF-8 output on Windows terminals that default to cp1252
if hasattr(sys.stdout, "reconfigure"):
    sys.stdout.reconfigure(encoding="utf-8", errors="replace")
if hasattr(sys.stderr, "reconfigure"):
    sys.stderr.reconfigure(encoding="utf-8", errors="replace")

from src.utils.config        import load_config, set_seed, get_device, setup_logging, ensure_dirs
from src.data.preprocessing  import run_preprocessing, load_city_csv
from src.data.graph_builder  import build_graph
from src.data.dataset        import build_dataloaders
from src.models.gcn_transgru import (
    GCNTRANSGRUTeacher, GCNTRANSGRUStudent, build_normalised_adj,
)
from src.utils.metrics          import compute_metrics, inverse_transform_targets
from src.utils.eval_pdf_report  import write_eval_pdf
from src.utils.aqi_bins         import PM25_CATEGORY_LABELS, confusion_matrix_aqi
from src.utils.eval_plots       import (
    plot_confusion_matrix_heatmap,
    plot_residual_histogram,
    plot_r2_bar_comparison,
)

logger = logging.getLogger(__name__)

# -- Quality gates (normalised-space thresholds) -------------------------------
GATE_R2_MIN  = 0.50   # R2 must be at least this
GATE_MAE_MAX = 0.20   # MAE must be at most this

# -----------------------------------------------------------------------------
SECTION = "=" * 65
DIVIDER = "-" * 65


def parse_args():
    p = argparse.ArgumentParser(
        description="Evaluate trained Air-Quality models on the held-out test set."
    )
    p.add_argument("--config",    default="config.yaml", help="Path to config file")
    p.add_argument("--model",     default="both",
                   choices=["teacher", "student", "both"],
                   help="Which model(s) to evaluate (default: both)")
    p.add_argument("--no-cache",  action="store_true",
                   help="Ignore preprocessing cache and reprocess from raw CSVs")
    p.add_argument("--require-real-data", action="store_true",
                   help="Exit with error if any configured city CSV is missing under data/raw")
    p.add_argument("--no-pdf", action="store_true",
                   help="Skip writing the evaluation PDF under logs/eval_reports/")
    return p.parse_args()


def _raw_csv_coverage(cfg: dict) -> tuple[int, int, list]:
    """
    Return (n_found, n_expected, missing_names) for configured cities under raw_dir.
    """
    raw_dir = cfg["data"]["raw_dir"]
    expected = [c["name"] for c in cfg["data"]["cities"]]
    missing = []
    for name in expected:
        path = os.path.join(raw_dir, f"{name.lower()}.csv")
        if not os.path.isfile(path):
            missing.append(name)
    return len(expected) - len(missing), len(expected), missing


# -----------------------------------------------------------------------------
@torch.no_grad()
def _run_inference(model, adj, loader, device):
    """Return flattened (preds, targets) and stacked (N, C, P) from the test loader."""
    model.eval()
    all_preds, all_targets = [], []

    for X_batch, y_batch in loader:
        X_batch = X_batch.to(device)
        logits, _ = model(X_batch, adj)
        all_preds.append(logits.cpu())
        all_targets.append(y_batch.cpu())

    preds_stacked   = torch.cat(all_preds,   dim=0).numpy()
    targets_stacked = torch.cat(all_targets, dim=0).numpy()
    N, C, P = preds_stacked.shape
    preds_flat   = preds_stacked.reshape(N * C, P)
    targets_flat = targets_stacked.reshape(N * C, P)
    return preds_flat, targets_flat, preds_stacked, targets_stacked


def _pm25_physical_flat(
    preds_nc: np.ndarray,
    targets_nc: np.ndarray,
    cities: list,
    scalers: dict,
    target_indices: list,
    n_features: int,
    pollutant_idx: int = 0,
):
    """Inverse-transform PM2.5 to µg/m³ for all city×time rows."""
    inv_p, inv_t = [], []
    for ci, city in enumerate(cities):
        inv_p.append(
            inverse_transform_targets(
                preds_nc[:, ci, :], scalers[city], target_indices, n_features
            )[:, pollutant_idx]
        )
        inv_t.append(
            inverse_transform_targets(
                targets_nc[:, ci, :], scalers[city], target_indices, n_features
            )[:, pollutant_idx]
        )
    return np.concatenate(inv_p), np.concatenate(inv_t)


def _save_test_plots(
    report_dir: str,
    label: str,
    preds_flat: np.ndarray,
    targets_flat: np.ndarray,
    preds_nc: np.ndarray,
    targets_nc: np.ndarray,
    preprocessed: dict,
    target_cols: list,
    tag: str,
):
    """Write PNG plots alongside the PDF report."""
    os.makedirs(report_dir, exist_ok=True)
    slug = tag.lower().replace(" ", "_").replace("(", "").replace(")", "")

    plot_residual_histogram(
        preds_flat, targets_flat, target_cols, label,
        os.path.join(report_dir, f"residuals_{slug}.png"),
    )

    target_indices = preprocessed["target_indices"]
    n_features = len(preprocessed["feature_cols"])
    pm25_idx = target_cols.index("PM2.5") if "PM2.5" in target_cols else 0
    pred_pm25, true_pm25 = _pm25_physical_flat(
        preds_nc, targets_nc,
        preprocessed["cities"], preprocessed["scalers"],
        target_indices, n_features, pollutant_idx=pm25_idx,
    )
    cm = confusion_matrix_aqi(true_pm25, pred_pm25)
    plot_confusion_matrix_heatmap(
        cm, PM25_CATEGORY_LABELS, title=f"{label} — PM2.5 Indian AQI",
        save_path=os.path.join(report_dir, f"confusion_matrix_pm25_{slug}.png"),
    )
    return cm


def _print_report(label, metrics, preds, targets, target_names, n_params, elapsed_s):
    """Pretty-print a full metric table and sample predictions for one model."""
    print(f"\n{SECTION}")
    print(f"  {label}  -  {n_params:,} parameters  |  inference {elapsed_s:.2f}s")
    print(SECTION)
    
    # 1. Metrics Table
    print(f"  {'Metric':<28} {'Value':>12}")
    print(f"  {'-'*40}")

    # Overall
    for key in ["MAE", "RMSE", "R2", "MAPE"]:
        val = metrics.get(key, float("nan"))
        suffix = "%" if key == "MAPE" else ""
        flag = ""
        if key == "R2"  and val < GATE_R2_MIN:  flag = "  << BELOW GATE"
        if key == "MAE" and val > GATE_MAE_MAX: flag = "  << ABOVE GATE"
        print(f"  {key:<28} {val:>12.4f}{suffix}{flag}")

    # Per-pollutant breakdown
    print(f"\n  Per-pollutant breakdown:")
    print(f"  {'Pollutant':<12} {'MAE':>8} {'RMSE':>8} {'R2':>8} {'MAPE %':>10}")
    print(f"  {'-'*48}")
    for name in target_names:
        m   = metrics.get(f"MAE_{name}",  float("nan"))
        r   = metrics.get(f"RMSE_{name}", float("nan"))
        r2  = metrics.get(f"R2_{name}",   float("nan"))
        mp  = metrics.get(f"MAPE_{name}", float("nan"))
        print(f"  {name:<12} {m:>8.4f} {r:>8.4f} {r2:>8.4f} {mp:>10.2f}")

    # 3. Sample Predictions
    print(f"\n  Sample Predictions (Normalised scale):")
    print(f"  {'-'*60}")
    header = f"  {'Sample':<8}"
    for name in target_names:
        header += f" | {name:<13}"
    print(header)
    print(f"  {'':<8}" + "".join([" | Expct / Pred "] * len(target_names)))
    print(f"  {'-'*60}")
    
    # Pick a few evenly spaced samples
    num_samples = 5
    if len(preds) > 0:
        indices = np.linspace(0, len(preds) - 1, num_samples, dtype=int)
        for idx in indices:
            row = f"  #{idx:<6}"
            for j, name in enumerate(target_names):
                t_val = targets[idx, j]
                p_val = preds[idx, j]
                row += f" | {t_val:>5.2f} / {p_val:>5.2f}"
            print(row)

    print(SECTION)


def _check_gate(label, metrics):
    passed = True
    r2  = metrics.get("R2",  float("nan"))
    mae_ = metrics.get("MAE", float("nan"))
    if r2 < GATE_R2_MIN:
        print(f"  [FAIL] {label} R2 = {r2:.4f} < gate {GATE_R2_MIN}")
        passed = False
    if mae_ > GATE_MAE_MAX:
        print(f"  [FAIL] {label} MAE = {mae_:.4f} > gate {GATE_MAE_MAX}")
        passed = False
    if passed:
        print(f"  [PASS] {label} - all quality gates met")
    return passed


# -----------------------------------------------------------------------------
def main():
    args = parse_args()

    # -- Config & logging -------------------------------------------------
    cfg = load_config(args.config)
    setup_logging(cfg["output"]["logs_dir"])
    ensure_dirs(cfg)
    set_seed(cfg["training"]["seed"])
    device = get_device()

    print(f"\n{SECTION}")
    print(f"  AIR QUALITY MODEL TEST  -  {time.strftime('%Y-%m-%d %H:%M:%S')}")
    print(f"  Device : {device}")
    print(f"  Models : {args.model}")
    n_ok, n_exp, missing = _raw_csv_coverage(cfg)
    if n_ok == n_exp:
        print(f"  Data   : REAL — all {n_exp} city CSVs found under {cfg['data']['raw_dir']}/")
    elif n_ok == 0:
        print(f"  Data   : SYNTHETIC fallback — no CSVs in {cfg['data']['raw_dir']}/ (missing all cities)")
    else:
        print(
            f"  Data   : MIXED — {n_ok}/{n_exp} real CSVs; synthetic fill-in for: {', '.join(missing)}"
        )
    print(SECTION)

    if args.require_real_data:
        if missing:
            print(f"\n  ERROR: --require-real-data but missing CSVs for: {', '.join(missing)}")
            print(f"         Expected files like: {cfg['data']['raw_dir']}/<city>.csv")
            print("         Run: inv data")
            sys.exit(3)

    # -- Optionally bust cache ---------------------------------------------
    if args.no_cache:
        import glob as _glob
        for old in _glob.glob(os.path.join(cfg["data"]["cache_dir"], "preprocessed*.pkl")):
            os.remove(old)
            print(f"  Removed stale cache: {old}")
        print("  Cache cleared - reprocessing from raw CSVs.\n")

    # -- Preprocessing (reuses cache if present) ---------------------------
    print("[1/4] Loading & preprocessing data ...")
    raw_dir     = cfg["data"]["raw_dir"]
    time_start  = cfg["data"].get("time_start", "2015-01-01")
    time_end    = cfg["data"].get("time_end")
    city_frames = {}
    for city_cfg in cfg["data"]["cities"]:
        name     = city_cfg["name"]
        csv_path = os.path.join(raw_dir, f"{name.lower()}.csv")
        if os.path.exists(csv_path):
            city_frames[name] = load_city_csv(
                csv_path, name, time_start=time_start, time_end=time_end
            )

    preprocessed = run_preprocessing(cfg, city_frames=city_frames or None)
    cities       = preprocessed["cities"]
    feat_cols    = preprocessed["feature_cols"]
    target_cols  = preprocessed["target_cols"]
    C            = len(cities)
    F            = len(feat_cols)

    # -- Graph -------------------------------------------------------------
    print("[2/4] Building spatial graph ...")
    g_cfg = cfg["graph"]
    edge_index, edge_weight = build_graph(
        cities                = cfg["data"]["cities"],
        distance_threshold_km = g_cfg["distance_threshold_km"],
        top_k_neighbors       = g_cfg["top_k_neighbors"],
        self_loops            = g_cfg["self_loops"],
    )
    adj = build_normalised_adj(edge_index, edge_weight, num_nodes=C).to(device)

    # -- DataLoaders (we only USE test_loader) -----------------------------
    print("[3/4] Building dataloaders ...")
    _, _, test_loader = build_dataloaders(
        preprocessed,
        batch_size  = cfg["training"]["batch_size"],
        num_workers = 0,
    )
    n_test_windows = len(test_loader.dataset)
    print(f"       Test-split windows : {n_test_windows:,}  "
          f"(chronologically last {int(cfg['data']['test_ratio']*100)}% of each city)")

    # -- Evaluate ---------------------------------------------------------
    print("[4/4] Running inference ...\n")
    cfg["teacher_model"]["gcn_in_channels"] = F

    results   = {}   # label -> metrics dict
    n_params  = {}
    pdf_pack  = {}   # label -> {metrics, preds, targets, n_params, elapsed_s} for PDF
    stacked   = {}   # label -> (preds_nc, targets_nc) for AQI confusion matrix
    exit_code = 0

    # -- Teacher ----------------------------------------------------------
    if args.model in ("teacher", "both"):
        ckpt_path = cfg["output"]["teacher_ckpt"]
        if not os.path.exists(ckpt_path):
            print(f"  ERROR: Teacher checkpoint not found at '{ckpt_path}'")
            print("         Run  inv train  first.")
            sys.exit(2)

        teacher = GCNTRANSGRUTeacher(cfg).to(device)
        ckpt    = torch.load(ckpt_path, map_location=device)
        teacher.load_state_dict(ckpt["model_state"])
        n_params["Teacher"] = teacher.count_parameters()

        t0 = time.time()
        preds, targets, preds_nc, targets_nc = _run_inference(teacher, adj, test_loader, device)
        elapsed = time.time() - t0

        metrics = compute_metrics(preds, targets, pollutant_names=target_cols)
        results["Teacher"] = metrics
        stacked["Teacher"] = (preds_nc, targets_nc)
        pdf_pack["Teacher"] = {
            "metrics": metrics,
            "preds": preds,
            "targets": targets,
            "n_params": n_params["Teacher"],
            "elapsed_s": elapsed,
        }
        _print_report("TEACHER", metrics, preds, targets, target_cols, n_params["Teacher"], elapsed)

    # -- Student ----------------------------------------------------------
    if args.model in ("student", "both"):
        ckpt_path = cfg["output"]["student_ckpt"]
        if not os.path.exists(ckpt_path):
            print(f"  ERROR: Student checkpoint not found at '{ckpt_path}'")
            print("         Run  inv train  first.")
            sys.exit(2)

        student = GCNTRANSGRUStudent(cfg).to(device)
        ckpt    = torch.load(ckpt_path, map_location=device)
        student.load_state_dict(ckpt["model_state"])
        n_params["Student"] = student.count_parameters()

        t0 = time.time()
        preds, targets, preds_nc, targets_nc = _run_inference(student, adj, test_loader, device)
        elapsed = time.time() - t0

        metrics = compute_metrics(preds, targets, pollutant_names=target_cols)
        results["Student"] = metrics
        stacked["Student"] = (preds_nc, targets_nc)
        pdf_pack["Student"] = {
            "metrics": metrics,
            "preds": preds,
            "targets": targets,
            "n_params": n_params["Student"],
            "elapsed_s": elapsed,
        }
        _print_report("STUDENT (KD)", metrics, preds, targets, target_cols, n_params["Student"], elapsed)

    # -- Side-by-side comparison (only when both evaluated) ----------------
    if len(results) == 2:
        print(f"\n{SECTION}")
        print("  COMPARISON  -  Teacher vs. Student")
        print(SECTION)
        print(f"  {'Metric':<20} {'Teacher':>12} {'Student':>12} {'D (T-S)':>12}")
        print(f"  {'-'*56}")
        for key in ["MAE", "RMSE", "R2", "MAPE"]:
            t_val = results["Teacher"].get(key, float("nan"))
            s_val = results["Student"].get(key, float("nan"))
            delta = t_val - s_val
            print(f"  {key:<20} {t_val:>12.4f} {s_val:>12.4f} {delta:>+12.4f}")
        print(f"  {'Parameters':<20} {n_params['Teacher']:>12,} {n_params['Student']:>12,}")
        compress = n_params["Teacher"] / max(n_params["Student"], 1)
        print(f"  {'Compression ratio':<20} {compress:>11.1f}x")
        print(SECTION)

    # -- Quality gates -----------------------------------------------------
    print(f"\n{DIVIDER}")
    print("  Quality Gate Check")
    print(f"  R2 >= {GATE_R2_MIN}  |  MAE <= {GATE_MAE_MAX}  (normalised scale)")
    print(DIVIDER)
    for label, metrics in results.items():
        if not _check_gate(label, metrics):
            exit_code = 1
    print(f"{DIVIDER}\n")

    # -- PNG plots (R² bars, residuals, PM2.5 AQI confusion matrices) --------
    report_dir = os.path.join(cfg["output"]["logs_dir"], "eval_reports")
    confusion_for_pdf: dict = {}
    if pdf_pack:
        os.makedirs(report_dir, exist_ok=True)
        if len(results) >= 2:
            plot_r2_bar_comparison(
                results, target_cols,
                os.path.join(report_dir, "r2_per_pollutant.png"),
            )
        for label, pack in pdf_pack.items():
            preds_nc, targets_nc = stacked[label]
            cm = _save_test_plots(
                report_dir, label,
                pack["preds"], pack["targets"],
                preds_nc, targets_nc,
                preprocessed, target_cols, label,
            )
            confusion_for_pdf[label] = cm
        print(f"  Plots saved under: {os.path.abspath(report_dir)}/\n")

    # -- PDF report (metrics + plots + sample table + confusion matrices) ----
    if not args.no_pdf and pdf_pack:
        os.makedirs(report_dir, exist_ok=True)
        ts = time.strftime("%Y%m%d_%H%M%S")
        pdf_path = os.path.join(report_dir, f"eval_report_{ts}.pdf")
        if n_ok == n_exp:
            src_line = f"Data: REAL — all {n_exp} city CSVs under {cfg['data']['raw_dir']}/"
        elif n_ok == 0:
            src_line = (
                f"Data: SYNTHETIC fallback (no CSVs in {cfg['data']['raw_dir']}/)"
            )
        else:
            src_line = (
                f"Data: MIXED — {n_ok}/{n_exp} real CSVs; synthetic for: {', '.join(missing)}"
            )
        summary_lines = [
            "Evaluation uses the held-out TEST split only (chronological tail of sliding windows).",
            "Inputs are real preprocessed tensors from your raw CSVs — not random Gaussian data.",
            src_line,
            f"Device: {device} | Test windows: {n_test_windows:,} | Config: {args.config}",
            f"Models in this PDF: {', '.join(pdf_pack.keys())}",
        ]
        written = write_eval_pdf(
            pdf_path,
            title="Air quality model — evaluation report",
            summary_lines=summary_lines,
            target_names=target_cols,
            models=pdf_pack,
            confusion_matrices=confusion_for_pdf or None,
        )
        print(f"  PDF report written: {written}\n")

    sys.exit(exit_code)


if __name__ == "__main__":
    main()
