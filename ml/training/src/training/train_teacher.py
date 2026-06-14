"""
Teacher training loop with:
 - Weighted Huber loss (per-target balancing)
 - Linear warmup + CosineAnnealingLR scheduler
 - Gradient clipping
 - Early stopping
 - TensorBoard logging
 - Checkpoint save / resume
 - Inverse-transform evaluation in physical units
"""

import os
import logging
import time
from typing import Optional, List

import numpy as np
import torch
import torch.nn as nn
import torch.nn.functional as F
import torch.optim as optim
from torch.utils.data import DataLoader
from torch.utils.tensorboard import SummaryWriter
from tqdm import tqdm

from src.utils.metrics import (
    compute_metrics, format_metrics, inverse_transform_targets,
)
from src.training.epoch_metrics import epoch_r2_score, save_r2_curve_plot
from src.utils.amp import autocast_ctx

logger = logging.getLogger(__name__)


# ─────────────────────────────────────────────────────────────────────────────
# Weighted Huber Loss
# ─────────────────────────────────────────────────────────────────────────────

class WeightedHuberLoss(nn.Module):
    """Huber loss with per-target weights for balanced multi-pollutant training."""

    def __init__(self, target_weights: Optional[List[float]] = None, delta: float = 0.5):
        super().__init__()
        self.delta = delta
        if target_weights is not None:
            self.register_buffer(
                "weights",
                torch.tensor(target_weights, dtype=torch.float32),
            )
        else:
            self.weights = None

    def forward(self, pred: torch.Tensor, target: torch.Tensor) -> torch.Tensor:
        huber = F.huber_loss(pred, target, reduction="none", delta=self.delta)
        if self.weights is not None:
            huber = huber * self.weights
        return huber.mean()


# ─────────────────────────────────────────────────────────────────────────────
# Early Stopping
# ─────────────────────────────────────────────────────────────────────────────

class EarlyStopping:
    """Stop training when validation loss stops improving."""

    def __init__(self, patience: int = 15, delta: float = 1e-5):
        self.patience  = patience
        self.delta     = delta
        self.best      = float("inf")
        self.counter   = 0
        self.triggered = False

    def __call__(self, val_loss: float) -> bool:
        if val_loss < self.best - self.delta:
            self.best    = val_loss
            self.counter = 0
        else:
            self.counter += 1
            if self.counter >= self.patience:
                self.triggered = True
        return self.triggered


# ─────────────────────────────────────────────────────────────────────────────
# Warmup + Cosine LR scheduler
# ─────────────────────────────────────────────────────────────────────────────

def build_scheduler(optimizer, cfg: dict):
    """Linear warmup for N epochs, then cosine annealing."""
    warmup_epochs = cfg["training"].get("warmup_epochs", 5)
    total_epochs  = cfg["training"]["epochs"]

    def lr_lambda(epoch):
        if epoch < warmup_epochs:
            return (epoch + 1) / warmup_epochs
        return 1.0

    warmup = optim.lr_scheduler.LambdaLR(optimizer, lr_lambda)
    cosine = optim.lr_scheduler.CosineAnnealingLR(
        optimizer,
        T_max=max(total_epochs - warmup_epochs, 1),
        eta_min=1e-6,
    )
    scheduler = optim.lr_scheduler.SequentialLR(
        optimizer,
        schedulers=[warmup, cosine],
        milestones=[warmup_epochs],
    )
    return scheduler


# ─────────────────────────────────────────────────────────────────────────────
# Teacher training
# ─────────────────────────────────────────────────────────────────────────────

def train_teacher(
    model: nn.Module,
    adj:   torch.Tensor,
    train_loader: DataLoader,
    val_loader:   DataLoader,
    cfg:   dict,
    device: torch.device,
    target_weights: Optional[List[float]] = None,
    resume_ckpt: Optional[str] = None,
) -> nn.Module:
    """
    Full teacher training loop.

    Returns the best checkpoint model (loaded from disk).
    """
    train_cfg = cfg["training"]
    out_cfg   = cfg["output"]
    amp_enabled = bool(train_cfg.get("amp", False))
    eval_subset = train_cfg.get("eval_subset_batches")

    os.makedirs(out_cfg["checkpoints_dir"], exist_ok=True)
    os.makedirs(out_cfg["logs_dir"], exist_ok=True)

    model = model.to(device)
    adj   = adj.to(device)

    criterion = WeightedHuberLoss(target_weights=target_weights, delta=0.5)
    criterion = criterion.to(device)

    optimizer = optim.AdamW(
        model.parameters(),
        lr=train_cfg["learning_rate"],
        weight_decay=train_cfg["weight_decay"],
    )
    scheduler = build_scheduler(optimizer, cfg)

    start_epoch = 0
    if resume_ckpt and os.path.exists(resume_ckpt):
        ckpt = torch.load(resume_ckpt, map_location=device, weights_only=False)
        model.load_state_dict(ckpt["model_state"])
        optimizer.load_state_dict(ckpt["optim_state"])
        start_epoch = ckpt.get("epoch", 0) + 1
        logger.info(f"Resumed from {resume_ckpt} at epoch {start_epoch}")

    writer = SummaryWriter(log_dir=os.path.join(out_cfg["logs_dir"], "teacher"))
    stopper = EarlyStopping(patience=train_cfg["patience"])

    best_val_loss = float("inf")
    best_ckpt_path = out_cfg["teacher_ckpt"]
    train_r2_history: list = []
    val_r2_history: list = []

    for epoch in range(start_epoch, train_cfg["epochs"]):
        t0 = time.time()

        # ── Train ──────────────────────────────────────────────────────
        model.train()
        train_loss = 0.0
        for X_batch, y_batch in tqdm(
            train_loader,
            desc=f"Epoch {epoch+1:03d}/{train_cfg['epochs']} [train]",
            leave=False,
        ):
            X_batch = X_batch.to(device)
            y_batch = y_batch.to(device)

            optimizer.zero_grad()
            with autocast_ctx(amp_enabled, device):
                logits, _ = model(X_batch, adj)
                loss = criterion(logits, y_batch)
            loss.backward()

            nn.utils.clip_grad_norm_(model.parameters(), train_cfg["gradient_clip"])
            optimizer.step()
            train_loss += loss.item()

        train_loss /= len(train_loader)
        scheduler.step()

        # ── Validate ───────────────────────────────────────────────────
        val_loss = _validate(model, adj, val_loader, criterion, device, amp_enabled)
        train_r2 = epoch_r2_score(model, adj, train_loader, device,
                                  amp_enabled=amp_enabled, max_batches=eval_subset)
        val_r2   = epoch_r2_score(model, adj, val_loader, device,
                                  amp_enabled=amp_enabled, max_batches=eval_subset)
        train_r2_history.append(train_r2)
        val_r2_history.append(val_r2)

        elapsed = time.time() - t0
        lr_now = optimizer.param_groups[0]["lr"]

        logger.info(
            f"Epoch {epoch+1:03d} | "
            f"train={train_loss:.5f} | val={val_loss:.5f} | "
            f"train_R2={train_r2:.4f} | val_R2={val_r2:.4f} | "
            f"lr={lr_now:.2e} | {elapsed:.1f}s"
        )
        writer.add_scalar("Loss/train", train_loss, epoch)
        writer.add_scalar("Loss/val",   val_loss,   epoch)
        writer.add_scalar("LR",         lr_now,      epoch)
        writer.add_scalar("Metrics/R2_train_pct", train_r2 * 100.0, epoch)
        writer.add_scalar("Metrics/R2_val_pct",   val_r2 * 100.0,   epoch)

        # ── Checkpoint ────────────────────────────────────────────────
        if val_loss < best_val_loss:
            best_val_loss = val_loss
            torch.save(
                {
                    "epoch":       epoch,
                    "model_state": model.state_dict(),
                    "optim_state": optimizer.state_dict(),
                    "val_loss":    val_loss,
                },
                best_ckpt_path,
            )
            logger.info(f"  ✓ New best checkpoint saved (val={val_loss:.5f})")

        if stopper(val_loss):
            logger.info(f"Early stopping triggered at epoch {epoch+1}")
            break

    writer.close()

    if train_r2_history:
        plot_dir = os.path.join(out_cfg["logs_dir"], "plots")
        save_r2_curve_plot(
            train_r2_history,
            val_r2_history,
            title="Teacher — Train vs Val R² (%)",
            save_path=os.path.join(plot_dir, "teacher_r2_curve.png"),
        )

    ckpt = torch.load(best_ckpt_path, map_location=device, weights_only=False)
    model.load_state_dict(ckpt["model_state"])
    logger.info(f"Teacher training complete. Best val loss: {best_val_loss:.5f}")
    return model


@torch.no_grad()
def _validate(
    model: nn.Module,
    adj:   torch.Tensor,
    loader: DataLoader,
    criterion: nn.Module,
    device: torch.device,
    amp_enabled: bool = False,
) -> float:
    model.eval()
    total = 0.0
    for X_batch, y_batch in loader:
        X_batch = X_batch.to(device)
        y_batch = y_batch.to(device)
        with autocast_ctx(amp_enabled, device):
            logits, _ = model(X_batch, adj)
            loss = criterion(logits, y_batch)
        total += loss.item()
    return total / len(loader)


@torch.no_grad()
def evaluate_model(
    model:  nn.Module,
    adj:    torch.Tensor,
    loader: DataLoader,
    device: torch.device,
    target_names: list = None,
    scalers: dict = None,
    cities: list = None,
    target_indices: list = None,
    n_features: int = None,
) -> dict:
    """
    Run inference on the full test set and compute metrics.
    If scalers are provided, also reports metrics in physical units.
    """
    model.eval()
    all_preds, all_targets = [], []

    for X_batch, y_batch in loader:
        X_batch = X_batch.to(device)
        logits, _ = model(X_batch, adj)
        all_preds.append(logits.cpu())
        all_targets.append(y_batch)

    # preds/targets: (N_batches, B, C, P) concatenated → (total_B, C, P)
    preds   = torch.cat(all_preds,   dim=0).numpy()  # (N, C, P)
    targets = torch.cat(all_targets, dim=0).numpy()   # (N, C, P)

    N, C, P = preds.shape

    # ── Normalised-space metrics (flattened) ─────────────────────────
    preds_flat   = preds.reshape(N * C, P)
    targets_flat = targets.reshape(N * C, P)
    metrics_norm = compute_metrics(preds_flat, targets_flat, pollutant_names=target_names)
    logger.info("\n[Normalised-space metrics]\n" + format_metrics(metrics_norm))

    # ── Physical-unit metrics (inverse-transformed per city) ─────────
    if scalers is not None and cities is not None and target_indices is not None:
        inv_preds_list, inv_targets_list = [], []
        for ci, city in enumerate(cities):
            city_preds   = preds[:, ci, :]    # (N, P)
            city_targets = targets[:, ci, :]
            inv_p = inverse_transform_targets(
                city_preds, scalers[city], target_indices, n_features
            )
            inv_t = inverse_transform_targets(
                city_targets, scalers[city], target_indices, n_features
            )
            inv_preds_list.append(inv_p)
            inv_targets_list.append(inv_t)

        inv_preds   = np.concatenate(inv_preds_list, axis=0)
        inv_targets = np.concatenate(inv_targets_list, axis=0)

        metrics_phys = compute_metrics(inv_preds, inv_targets, pollutant_names=target_names)
        logger.info("\n[Physical-unit metrics (µg/m³)]\n" + format_metrics(metrics_phys))

        for k, v in metrics_phys.items():
            metrics_norm[f"phys_{k}"] = v

    return metrics_norm
