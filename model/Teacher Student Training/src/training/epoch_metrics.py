"""Per-epoch R² tracking for training curves."""

from __future__ import annotations

from typing import List, Tuple

import numpy as np
import torch
import torch.nn as nn
from torch.utils.data import DataLoader

from src.utils.metrics import compute_metrics
from src.utils.amp import autocast_ctx


@torch.no_grad()
def epoch_r2_score(
    model: nn.Module,
    adj: torch.Tensor,
    loader: DataLoader,
    device: torch.device,
    amp_enabled: bool = False,
    max_batches: int = 0,
) -> float:
    """Mean per-target R² on a loader (normalised target space).

    ``max_batches`` > 0 evaluates only that many batches — used for the
    per-epoch R² logging curve (cheap estimate). Final test metrics and the
    val-loss used for checkpoint selection are always computed on full sets.
    """
    model.eval()
    all_preds, all_targets = [], []
    for i, (X_batch, y_batch) in enumerate(loader):
        if max_batches and i >= max_batches:
            break
        X_batch = X_batch.to(device)
        with autocast_ctx(amp_enabled, device):
            logits, _ = model(X_batch, adj)
        logits = logits.float()
        B, C, P = logits.shape
        all_preds.append(logits.view(B * C, P).cpu().numpy())
        all_targets.append(y_batch.view(B * C, P).cpu().numpy())
    preds = np.concatenate(all_preds, axis=0)
    targets = np.concatenate(all_targets, axis=0)
    return float(compute_metrics(preds, targets)["R2"])


def save_r2_curve_plot(
    train_r2_history: List[float],
    val_r2_history: List[float],
    title: str,
    save_path: str,
) -> None:
    from src.utils.eval_plots import plot_r2_percent_curves
    plot_r2_percent_curves(train_r2_history, val_r2_history, title, save_path)
