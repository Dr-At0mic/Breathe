"""
Evaluation and training curve plots (matplotlib).
"""

from __future__ import annotations

import os
from typing import Dict, List, Optional, Tuple

import matplotlib.pyplot as plt
import numpy as np
import seaborn as sns

from src.utils.aqi_bins import PM25_CATEGORY_LABELS
from src.utils.metrics import compute_metrics

PALETTE = ["#4C8BF5", "#F4A261", "#2A9D8F", "#E76F51", "#264653"]


def _save(fig, path: str):
    os.makedirs(os.path.dirname(path) or ".", exist_ok=True)
    fig.savefig(path, dpi=150, bbox_inches="tight")
    plt.close(fig)


def plot_r2_percent_curves(
    train_r2: List[float],
    val_r2: List[float],
    title: str,
    save_path: str,
):
    """Train vs validation R² (%) over epochs — similar to classification accuracy plots."""
    fig, ax = plt.subplots(figsize=(10, 6))
    epochs = range(1, len(train_r2) + 1)
    train_pct = [max(0.0, r) * 100.0 for r in train_r2]
    val_pct = [max(0.0, r) * 100.0 for r in val_r2]
    ax.plot(
        epochs, train_pct,
        marker="o", markersize=5, linewidth=2, color=PALETTE[0], label="Train R² (%)",
    )
    ax.plot(
        epochs, val_pct,
        marker="s", markersize=5, linewidth=2, color=PALETTE[1], label="Val R² (%)",
    )
    ax.set_xlabel("Epoch")
    ax.set_ylabel("R² (%)")
    ax.set_title(title)
    ax.legend(loc="lower right")
    ax.grid(True, alpha=0.35)
    ymin = min(min(train_pct + val_pct, default=0) - 5, 0)
    ax.set_ylim(max(0, ymin), min(100, max(train_pct + val_pct, default=0) + 2))
    _save(fig, save_path)


def plot_confusion_matrix_heatmap(
    cm: np.ndarray,
    labels: List[str],
    title: str,
    save_path: str,
):
    """Normalized and count confusion matrix heatmap."""
    fig, axes = plt.subplots(1, 2, figsize=(14, 6))
    row_sum = cm.sum(axis=1, keepdims=True)
    cm_norm = np.divide(cm.astype(float), row_sum, where=row_sum > 0)

    sns.heatmap(
        cm, annot=True, fmt="d", cmap="Blues", ax=axes[0],
        xticklabels=labels, yticklabels=labels,
        cbar_kws={"label": "Count"},
    )
    axes[0].set_xlabel("Predicted category")
    axes[0].set_ylabel("True category")
    axes[0].set_title(f"{title} — counts")

    sns.heatmap(
        cm_norm, annot=True, fmt=".2f", cmap="Blues", ax=axes[1],
        xticklabels=labels, yticklabels=labels,
        vmin=0, vmax=1,
        cbar_kws={"label": "Recall (row-normalized)"},
    )
    axes[1].set_xlabel("Predicted category")
    axes[1].set_ylabel("True category")
    axes[1].set_title(f"{title} — row-normalized")

    fig.suptitle("PM2.5 Indian AQI category confusion matrix", fontsize=13, fontweight="bold")
    fig.tight_layout()
    _save(fig, save_path)


def plot_residual_histogram(
    preds: np.ndarray,
    targets: np.ndarray,
    pollutant_names: List[str],
    label: str,
    save_path: str,
):
    fig, axes = plt.subplots(1, len(pollutant_names), figsize=(4 * len(pollutant_names), 4))
    if len(pollutant_names) == 1:
        axes = [axes]
    for j, name in enumerate(pollutant_names):
        resid = preds[:, j] - targets[:, j]
        axes[j].hist(resid, bins=50, color=PALETTE[2], edgecolor="white", alpha=0.85)
        axes[j].axvline(0, color="red", linestyle="--", linewidth=1.5)
        axes[j].set_title(name)
        axes[j].set_xlabel("Residual (pred − true)")
        axes[j].set_ylabel("Count")
    fig.suptitle(f"{label} — residual distribution (normalised scale)", fontsize=12)
    fig.tight_layout()
    _save(fig, save_path)


def plot_r2_bar_comparison(
    model_metrics: Dict[str, dict],
    target_names: List[str],
    save_path: str,
):
    labels = list(model_metrics.keys())
    x = np.arange(len(target_names))
    width = 0.8 / max(len(labels), 1)
    fig, ax = plt.subplots(figsize=(10, 5))
    for i, lb in enumerate(labels):
        r2s = [model_metrics[lb].get(f"R2_{n}", model_metrics[lb].get("R2", 0)) * 100 for n in target_names]
        offset = (i - (len(labels) - 1) / 2) * width
        ax.bar(x + offset, r2s, width, label=lb, color=PALETTE[i % len(PALETTE)])
    ax.set_xticks(x)
    ax.set_xticklabels(target_names)
    ax.set_ylabel("R² (%)")
    ax.set_ylim(0, 100)
    ax.set_title("Per-pollutant R² on test split")
    ax.legend()
    ax.grid(True, axis="y", alpha=0.3)
    _save(fig, save_path)


def fig_confusion_matrix(cm: np.ndarray, title: str):
    """Single-page confusion matrix figure for PDF embedding."""
    labels = PM25_CATEGORY_LABELS
    fig, ax = plt.subplots(figsize=(9, 7))
    row_sum = cm.sum(axis=1, keepdims=True)
    cm_norm = np.divide(cm.astype(float), row_sum, where=row_sum > 0)
    sns.heatmap(
        cm_norm, annot=True, fmt=".2f", cmap="Blues", ax=ax,
        xticklabels=labels, yticklabels=labels, vmin=0, vmax=1,
    )
    ax.set_xlabel("Predicted AQI category")
    ax.set_ylabel("True AQI category")
    ax.set_title(title)
    fig.tight_layout()
    return fig
