"""
Matplotlib/Seaborn visualisation utilities.

Generates:
  1. Training loss curves (teacher & student)
  2. Prediction vs. ground-truth plots per pollutant
  3. City-level spatial heatmap of average pollution
  4. Sliding window data distribution plot
"""

import os
import logging
from typing import Dict, List, Optional

import numpy as np
import matplotlib
matplotlib.use("Agg")  # non-interactive backend for server use
import matplotlib.pyplot as plt
import matplotlib.dates as mdates
import seaborn as sns

logger = logging.getLogger(__name__)


# ── Style ─────────────────────────────────────────────────────────────────────

PALETTE  = ["#4C8BF5", "#F4A261", "#2A9D8F", "#E76F51", "#264653"]
sns.set_theme(style="darkgrid", palette=PALETTE)
plt.rcParams.update({
    "font.family":   "DejaVu Sans",
    "axes.titlesize": 13,
    "axes.labelsize": 11,
    "legend.fontsize": 9,
})


def _save(fig, path: str):
    os.makedirs(os.path.dirname(path), exist_ok=True)
    fig.savefig(path, dpi=150, bbox_inches="tight")
    plt.close(fig)
    logger.info(f"Figure saved: {path}")


# ─────────────────────────────────────────────────────────────────────────────

def plot_loss_curves(
    train_losses: List[float],
    val_losses:   List[float],
    title:        str = "Training Loss",
    save_path:    str = "logs/loss_curve.png",
):
    """Line chart of training vs validation loss."""
    fig, ax = plt.subplots(figsize=(9, 4))
    epochs = range(1, len(train_losses) + 1)
    ax.plot(epochs, train_losses, label="Train",      color=PALETTE[0], linewidth=2)
    ax.plot(epochs, val_losses,   label="Validation", color=PALETTE[1], linewidth=2, linestyle="--")
    ax.set_xlabel("Epoch")
    ax.set_ylabel("MSE Loss")
    ax.set_title(title)
    ax.legend()
    _save(fig, save_path)


def plot_predictions(
    predictions:  np.ndarray,   # (N, P)
    ground_truth: np.ndarray,   # (N, P)
    pollutant_names: List[str],
    city_name:    str = "",
    save_dir:     str = "logs/plots",
    n_points:     int = 500,
):
    """Overlay predicted vs actual concentrations for each pollutant."""
    # Downsample for readability
    step = max(1, len(predictions) // n_points)
    pred = predictions[::step]
    gt   = ground_truth[::step]

    for i, name in enumerate(pollutant_names):
        fig, ax = plt.subplots(figsize=(12, 4))
        x = np.arange(len(pred))
        ax.plot(x, gt[:, i],   label="Ground Truth", color=PALETTE[0], alpha=0.8, linewidth=1.5)
        ax.plot(x, pred[:, i], label="Predicted",    color=PALETTE[1], alpha=0.9, linewidth=1.2, linestyle="--")
        ax.fill_between(x, gt[:, i], pred[:, i], alpha=0.15, color=PALETTE[2])
        ax.set_xlabel("Time step")
        ax.set_ylabel(f"{name} (normalised)")
        ax.set_title(f"{city_name} — {name} Forecast vs Actual")
        ax.legend()
        path = os.path.join(save_dir, f"{city_name.lower()}_{name.lower()}_forecast.png")
        _save(fig, path)


def plot_residuals(
    predictions: np.ndarray,
    ground_truth: np.ndarray,
    pollutant_names: List[str],
    save_dir: str = "logs/plots",
):
    """Residual distribution histograms per pollutant."""
    residuals = predictions - ground_truth
    fig, axes = plt.subplots(1, len(pollutant_names), figsize=(5 * len(pollutant_names), 4))
    if len(pollutant_names) == 1:
        axes = [axes]

    for i, (name, ax) in enumerate(zip(pollutant_names, axes)):
        ax.hist(residuals[:, i], bins=60, color=PALETTE[i % len(PALETTE)], edgecolor="white", alpha=0.85)
        ax.axvline(0, color="red", linestyle="--", linewidth=1.5)
        ax.set_xlabel("Residual")
        ax.set_title(f"{name}")
    fig.suptitle("Residual Distributions", y=1.02, fontsize=13)
    _save(fig, os.path.join(save_dir, "residuals.png"))


def plot_city_pollution_heatmap(
    city_names:       List[str],
    pollutant_names:  List[str],
    mean_predictions: np.ndarray,   # (C, P)
    save_path:        str = "logs/plots/city_heatmap.png",
):
    """Heatmap of mean predicted pollution across cities and pollutants."""
    fig, ax = plt.subplots(figsize=(8, 5))
    sns.heatmap(
        mean_predictions,
        xticklabels=pollutant_names,
        yticklabels=city_names,
        annot=True, fmt=".3f",
        cmap="YlOrRd",
        linewidths=0.5,
        ax=ax,
    )
    ax.set_title("Mean Predicted Pollution (Normalised) — All Cities")
    ax.set_xlabel("Pollutant")
    ax.set_ylabel("City")
    _save(fig, save_path)


def plot_window_distributions(
    preprocessed: dict,
    save_dir:  str = "logs/plots",
    max_cities: int = 4,
):
    """Feature distributions for the first `max_cities` cities."""
    cities = preprocessed["cities"][:max_cities]
    feat   = preprocessed["feature_cols"]
    n_feat = len(feat)

    fig, axes = plt.subplots(
        len(cities), n_feat,
        figsize=(n_feat * 2.5, len(cities) * 2),
        squeeze=False,
    )

    for ci, city in enumerate(cities):
        X_train = preprocessed["splits"][city]["train"][0]   # (N, W, F)
        # Flatten temporal dim
        X_flat = X_train.reshape(-1, n_feat)

        for fi, feat_name in enumerate(feat):
            ax = axes[ci][fi]
            ax.hist(X_flat[:, fi], bins=40, color=PALETTE[fi % len(PALETTE)], alpha=0.75, edgecolor="white")
            if ci == 0:
                ax.set_title(feat_name, fontsize=9)
            if fi == 0:
                ax.set_ylabel(city, fontsize=9)
            ax.tick_params(labelsize=7)

    fig.suptitle("Feature Distributions After Preprocessing", fontsize=12)
    plt.tight_layout()
    _save(fig, os.path.join(save_dir, "feature_distributions.png"))
