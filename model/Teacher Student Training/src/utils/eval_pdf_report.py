"""
Write multi-page PDF evaluation reports (metrics tables + parity plots + sample table).
Uses matplotlib only (already a project dependency).
"""

from __future__ import annotations

import os
from typing import Dict, List, Optional, Tuple

import matplotlib.pyplot as plt
import numpy as np
from matplotlib.backends.backend_pdf import PdfPages


def _fig_summary_text(
    lines: List[str],
    title: str,
    figsize: Tuple[float, float] = (8.5, 11),
):
    fig = plt.figure(figsize=figsize)
    fig.patch.set_facecolor("#fafafa")
    fig.text(0.5, 0.94, title, ha="center", fontsize=16, fontweight="bold")
    y = 0.88
    for line in lines:
        fig.text(0.08, y, line, ha="left", fontsize=10, family="sans-serif", wrap=True)
        y -= 0.028
    if y < 0.08:
        y = 0.08
    fig.text(
        0.08,
        y - 0.02,
        "Note: Predictions and targets are on the normalised (MinMax) scale used during training.",
        ha="left",
        fontsize=9,
        style="italic",
        color="#444444",
    )
    return fig


def _fig_metrics_table(
    target_names: List[str],
    models: Dict[str, dict],
    figsize: Tuple[float, float] = (11, 8.5),
):
    labels = list(models.keys())
    headers = ["Metric"] + labels
    rows = []
    for key in ["MAE", "RMSE", "R2", "sMAPE"]:
        row = [key]
        for lb in labels:
            v = models[lb]["metrics"].get(key, float("nan"))
            if key == "sMAPE":
                row.append(f"{v:.4f}%")
            else:
                row.append(f"{v:.6f}")
        rows.append(row)

    rows.append([""] * len(headers))
    rows.append(["Parameters"] + [f'{models[lb]["n_params"]:,}' for lb in labels])
    rows.append(
        ["Inference (s)"] + [f'{models[lb]["elapsed_s"]:.2f}' for lb in labels]
    )

    for tgt in target_names:
        rows.append([""] * len(headers))
        rows.append([f"— {tgt} —"] + [""] * (len(headers) - 1))
        for key in ["MAE", "RMSE", "R2", "sMAPE"]:
            row = [f"  {key}"]
            for lb in labels:
                mk = f"{key}_{tgt}"
                v = models[lb]["metrics"].get(mk, float("nan"))
                if key == "sMAPE":
                    row.append(f"{v:.4f}%")
                else:
                    row.append(f"{v:.6f}")
            rows.append(row)

    fig, ax = plt.subplots(figsize=figsize)
    ax.axis("off")
    fig.patch.set_facecolor("#fafafa")
    tbl = ax.table(
        cellText=rows,
        colLabels=headers,
        loc="center",
        cellLoc="center",
    )
    tbl.auto_set_font_size(False)
    tbl.set_fontsize(8)
    tbl.scale(1.15, 1.35)
    for (row, col), cell in tbl.get_celld().items():
        if row == 0:
            cell.set_facecolor("#2c5282")
            cell.get_text().set_color("white")
            cell.get_text().set_fontweight("bold")
        elif row > 0 and row - 1 < len(rows) and str(rows[row - 1][0]).startswith("\u2014"):
            cell.set_facecolor("#e2e8f0")
    ax.set_title("Metrics summary (held-out test set)", fontsize=14, pad=20)
    return fig


def _subsample_xy(
    preds: np.ndarray, targets: np.ndarray, max_pts: int = 6000
) -> Tuple[np.ndarray, np.ndarray]:
    n = len(preds)
    if n <= max_pts:
        return preds, targets
    rng = np.random.default_rng(42)
    idx = rng.choice(n, size=max_pts, replace=False)
    return preds[idx], targets[idx]


def _fig_parity(
    label: str,
    preds: np.ndarray,
    targets: np.ndarray,
    target_names: List[str],
    figsize: Tuple[float, float] = (12, 4.2),
):
    pr, tg = _subsample_xy(preds, targets)
    fig, axes = plt.subplots(1, len(target_names), figsize=figsize)
    if len(target_names) == 1:
        axes = [axes]
    for j, name in enumerate(target_names):
        ax = axes[j]
        ax.scatter(
            tg[:, j], pr[:, j], alpha=0.18, s=10, c="#3182ce", edgecolors="none"
        )
        lo = float(min(tg[:, j].min(), pr[:, j].min()))
        hi = float(max(tg[:, j].max(), pr[:, j].max()))
        pad = (hi - lo) * 0.05 + 1e-6
        ax.plot([lo - pad, hi + pad], [lo - pad, hi + pad], "r--", lw=1.5, label="ideal")
        ax.set_xlim(lo - pad, hi + pad)
        ax.set_ylim(lo - pad, hi + pad)
        ax.set_aspect("equal", adjustable="box")
        ax.set_xlabel(f"True {name} (normalised)")
        ax.set_ylabel(f"Predicted {name} (normalised)")
        ax.set_title(name)
        ax.grid(True, alpha=0.3)
    fig.suptitle(f"{label} — prediction vs actual (test)", fontsize=13, fontweight="bold")
    fig.tight_layout()
    return fig


def _fig_sample_table(
    target_names: List[str],
    models: Dict[str, dict],
    n_rows: int = 40,
    figsize: Tuple[float, float] = (11, 11),
):
    """Expected vs predicted; one column group per model for each target."""
    labels = list(models.keys())
    tg = next(iter(models.values()))["targets"]
    n = len(tg)
    if n == 0:
        fig, ax = plt.subplots()
        ax.text(0.5, 0.5, "No samples", ha="center")
        ax.axis("off")
        return fig

    idx = np.linspace(0, n - 1, min(n_rows, n), dtype=int)
    short = {"Teacher": "teacher", "Student": "student"}
    cols = ["Idx"]
    for name in target_names:
        cols.append(f"{name}\n(actual)")
    for lb in labels:
        tag = short.get(lb, lb.lower().replace(" ", "_")[:10])
        for name in target_names:
            cols.append(f"{name}\n(pred {tag})")

    rows = []
    for i in idx:
        row = [str(i)]
        for j, name in enumerate(target_names):
            row.append(f"{tg[i, j]:.4f}")
        for lb in labels:
            pred = models[lb]["preds"]
            for j in range(len(target_names)):
                row.append(f"{pred[i, j]:.4f}")
        rows.append(row)

    fig, ax = plt.subplots(figsize=figsize)
    ax.axis("off")
    fig.patch.set_facecolor("#fafafa")
    tbl = ax.table(
        cellText=rows,
        colLabels=cols,
        loc="upper center",
        cellLoc="center",
    )
    tbl.auto_set_font_size(False)
    tbl.set_fontsize(7)
    tbl.scale(1.05, 1.25)
    for (r, c), cell in tbl.get_celld().items():
        if r == 0:
            cell.set_facecolor("#2c5282")
            cell.get_text().set_color("white")
            cell.get_text().set_fontweight("bold")
    ax.set_title(
        f"Sample rows: expected vs predicted (first {len(idx)} of {n:,} test rows, evenly spaced index)",
        fontsize=11,
        pad=12,
    )
    return fig


def write_eval_pdf(
    out_path: str,
    *,
    title: str,
    summary_lines: List[str],
    target_names: List[str],
    models: Dict[str, dict],
    confusion_matrices: Optional[Dict[str, np.ndarray]] = None,
) -> str:
    """
    Write evaluation PDF. Each value in ``models`` must have keys:
    metrics (dict), preds (ndarray), targets (ndarray), n_params (int), elapsed_s (float).

    ``confusion_matrices``: optional label -> PM2.5 AQI confusion matrix (n_classes, n_classes).

    Returns absolute path written.
    """
    os.makedirs(os.path.dirname(os.path.abspath(out_path)) or ".", exist_ok=True)

    with PdfPages(out_path) as pdf:
        fig = _fig_summary_text(summary_lines, title)
        pdf.savefig(fig, bbox_inches="tight")
        plt.close(fig)

        fig = _fig_metrics_table(target_names, models)
        pdf.savefig(fig, bbox_inches="tight")
        plt.close(fig)

        for lb, data in models.items():
            fig = _fig_parity(lb, data["preds"], data["targets"], target_names)
            pdf.savefig(fig, bbox_inches="tight")
            plt.close(fig)

        fig = _fig_sample_table(target_names, models)
        pdf.savefig(fig, bbox_inches="tight")
        plt.close(fig)

        if confusion_matrices:
            from src.utils.eval_plots import fig_confusion_matrix
            for lb, cm in confusion_matrices.items():
                fig = fig_confusion_matrix(cm, f"{lb} — PM2.5 AQI categories (test)")
                pdf.savefig(fig, bbox_inches="tight")
                plt.close(fig)

    return os.path.abspath(out_path)
