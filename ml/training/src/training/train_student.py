"""
Student training via Knowledge Distillation.

The teacher model is frozen; its logits and hidden representations
are used as soft targets to train the compact student.
"""

import os
import logging
import time
from typing import Optional, List

import numpy as np
import torch
import torch.nn as nn
import torch.optim as optim
from torch.utils.data import DataLoader
from torch.utils.tensorboard import SummaryWriter
from tqdm import tqdm

from src.models.kd_loss import KDLoss
from src.training.train_teacher import EarlyStopping, _validate, WeightedHuberLoss
from src.utils.metrics import (
    compute_metrics, format_metrics, inverse_transform_targets,
)
from src.training.epoch_metrics import epoch_r2_score, save_r2_curve_plot
from src.utils.amp import autocast_ctx

logger = logging.getLogger(__name__)


def train_student_kd(
    teacher:      nn.Module,
    student:      nn.Module,
    adj:          torch.Tensor,
    train_loader: DataLoader,
    val_loader:   DataLoader,
    cfg:          dict,
    device:       torch.device,
) -> nn.Module:
    """
    Knowledge Distillation training loop.

    Returns the best student model loaded from checkpoint.
    """
    kd_cfg   = cfg["knowledge_distillation"]
    out_cfg  = cfg["output"]
    amp_enabled = bool(cfg["training"].get("amp", False))
    eval_subset = cfg["training"].get("eval_subset_batches")

    os.makedirs(out_cfg["checkpoints_dir"], exist_ok=True)
    os.makedirs(out_cfg["logs_dir"], exist_ok=True)

    teacher = teacher.to(device).eval()
    for p in teacher.parameters():
        p.requires_grad_(False)

    student = student.to(device)
    adj     = adj.to(device)

    kd_loss_fn = KDLoss(
        temperature=kd_cfg["temperature"],
        alpha=kd_cfg["alpha"],
        beta=kd_cfg["beta"],
        rep_weight=kd_cfg.get("rep_weight", 0.3),
    )

    warmup_epochs = cfg["training"].get("warmup_epochs", 5)
    total_epochs  = kd_cfg["kd_epochs"]

    optimizer = optim.AdamW(
        student.parameters(),
        lr=kd_cfg["kd_lr"],
        weight_decay=cfg["training"]["weight_decay"],
    )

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

    writer  = SummaryWriter(log_dir=os.path.join(out_cfg["logs_dir"], "student_kd"))
    stopper = EarlyStopping(patience=cfg["training"]["patience"])

    val_criterion = WeightedHuberLoss(delta=0.5).to(device)

    best_val  = float("inf")
    best_ckpt = out_cfg["student_ckpt"]

    logger.info(
        f"Starting KD training for {total_epochs} epochs "
        f"(T={kd_cfg['temperature']}, α={kd_cfg['alpha']}, β={kd_cfg['beta']}, "
        f"ρ={kd_cfg.get('rep_weight', 0.3)})"
    )

    train_r2_history: list = []
    val_r2_history: list = []

    for epoch in range(total_epochs):
        t0 = time.time()
        student.train()

        epoch_losses = {
            "loss_total": 0.0,
            "loss_hard":  0.0,
            "loss_logit": 0.0,
            "loss_rep":   0.0,
        }

        for X_batch, y_batch in tqdm(
            train_loader,
            desc=f"KD Epoch {epoch+1:03d}/{total_epochs} [student]",
            leave=False,
        ):
            X_batch = X_batch.to(device)
            y_batch = y_batch.to(device)

            with autocast_ctx(amp_enabled, device):
                with torch.no_grad():
                    t_logits, t_hidden = teacher(X_batch, adj)

                s_logits, s_hidden = student(X_batch, adj)

                total, breakdown = kd_loss_fn(
                    student_logits = s_logits,
                    teacher_logits = t_logits,
                    student_hidden = s_hidden,
                    teacher_hidden = t_hidden,
                    targets        = y_batch,
                )

            optimizer.zero_grad()
            total.backward()
            nn.utils.clip_grad_norm_(
                student.parameters(), cfg["training"]["gradient_clip"]
            )
            optimizer.step()

            for k in epoch_losses:
                epoch_losses[k] += breakdown.get(k, 0.0)

        n = len(train_loader)
        for k in epoch_losses:
            epoch_losses[k] /= n

        scheduler.step()

        # ── Validation ────────────────────────────────────────────────
        val_loss = _validate(student, adj, val_loader, val_criterion, device, amp_enabled)
        train_r2 = epoch_r2_score(student, adj, train_loader, device,
                                  amp_enabled=amp_enabled, max_batches=eval_subset)
        val_r2   = epoch_r2_score(student, adj, val_loader, device,
                                  amp_enabled=amp_enabled, max_batches=eval_subset)
        train_r2_history.append(train_r2)
        val_r2_history.append(val_r2)

        elapsed = time.time() - t0
        lr_now  = optimizer.param_groups[0]["lr"]

        logger.info(
            f"KD Epoch {epoch+1:03d} | "
            f"total={epoch_losses['loss_total']:.5f} | "
            f"hard={epoch_losses['loss_hard']:.5f} | "
            f"logit={epoch_losses['loss_logit']:.5f} | "
            f"rep={epoch_losses['loss_rep']:.5f} | "
            f"val={val_loss:.5f} | "
            f"train_R2={train_r2:.4f} | val_R2={val_r2:.4f} | "
            f"lr={lr_now:.2e} | {elapsed:.1f}s"
        )

        for k, v in epoch_losses.items():
            writer.add_scalar(f"KD/{k}", v, epoch)
        writer.add_scalar("KD/val_loss", val_loss, epoch)
        writer.add_scalar("KD/LR",       lr_now,   epoch)
        writer.add_scalar("KD/R2_train_pct", train_r2 * 100.0, epoch)
        writer.add_scalar("KD/R2_val_pct",   val_r2 * 100.0,   epoch)

        if val_loss < best_val:
            best_val = val_loss
            torch.save(
                {
                    "epoch":       epoch,
                    "model_state": student.state_dict(),
                    "optim_state": optimizer.state_dict(),
                    "val_loss":    val_loss,
                },
                best_ckpt,
            )
            logger.info(f"  ✓ New best student checkpoint (val={val_loss:.5f})")

        if stopper(val_loss):
            logger.info(f"KD early stopping at epoch {epoch+1}")
            break

    writer.close()

    if train_r2_history:
        plot_dir = os.path.join(out_cfg["logs_dir"], "plots")
        save_r2_curve_plot(
            train_r2_history,
            val_r2_history,
            title="Student (KD) — Train vs Val R² (%)",
            save_path=os.path.join(plot_dir, "student_r2_curve.png"),
        )

    ckpt = torch.load(best_ckpt, map_location=device, weights_only=False)
    student.load_state_dict(ckpt["model_state"])
    logger.info(
        f"KD training complete. Best student val loss: {best_val:.5f}"
    )
    return student


@torch.no_grad()
def evaluate_student(
    student: nn.Module,
    adj:     torch.Tensor,
    loader:  DataLoader,
    device:  torch.device,
    target_names: list = None,
    scalers: dict = None,
    cities: list = None,
    target_indices: list = None,
    n_features: int = None,
) -> dict:
    """Evaluate student on test set and return metrics."""
    student.eval()
    all_preds, all_targets = [], []

    for X_batch, y_batch in loader:
        X_batch = X_batch.to(device)
        logits, _ = student(X_batch, adj)
        all_preds.append(logits.cpu())
        all_targets.append(y_batch)

    preds   = torch.cat(all_preds).numpy()    # (N, C, P)
    targets = torch.cat(all_targets).numpy()

    N, C, P = preds.shape
    preds_flat   = preds.reshape(N * C, P)
    targets_flat = targets.reshape(N * C, P)

    metrics_norm = compute_metrics(preds_flat, targets_flat, pollutant_names=target_names)
    logger.info("Student Evaluation\n[Normalised-space metrics]\n" + format_metrics(metrics_norm))

    if scalers is not None and cities is not None and target_indices is not None:
        inv_preds_list, inv_targets_list = [], []
        for ci, city in enumerate(cities):
            inv_p = inverse_transform_targets(
                preds[:, ci, :], scalers[city], target_indices, n_features
            )
            inv_t = inverse_transform_targets(
                targets[:, ci, :], scalers[city], target_indices, n_features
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
