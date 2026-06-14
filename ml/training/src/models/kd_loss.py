"""
Knowledge Distillation loss for regression.

Loss function
─────────────────────────────────────────────────────────────────
L_total = β · L_hard  +  α · L_kd

  L_hard  = MSELoss(student_logits, ground_truth)
  L_kd    = (1-ρ) · L_logit  +  ρ · L_rep

  L_logit = MSE between teacher and student logits (regression KD)
  L_rep   = MSE on intermediate hidden representations

Unlike classification KD (Hinton 2015), softmax+KL is inappropriate
for regression targets.  We use direct MSE between teacher/student
logits, which preserves magnitude information.
─────────────────────────────────────────────────────────────────
"""

import logging
from typing import Tuple

import torch
import torch.nn as nn
import torch.nn.functional as F
from torch import Tensor

logger = logging.getLogger(__name__)


class KDLoss(nn.Module):
    """
    Combined Knowledge Distillation loss for regression.

    Parameters
    ----------
    temperature : float  — kept for API compatibility, not used in MSE mode
    alpha       : float  — weight for KD losses (default 0.5)
    beta        : float  — weight for hard MSE   (default 0.5)
    rep_weight  : float  — relative weight of hidden-rep MSE vs logit MSE
    """

    def __init__(
        self,
        temperature: float = 2.0,
        alpha: float = 0.5,
        beta: float = 0.5,
        rep_weight: float = 0.3,
    ):
        super().__init__()
        assert abs(alpha + beta - 1.0) < 1e-4, "alpha + beta must equal 1.0"
        self.T          = temperature
        self.alpha      = alpha
        self.beta       = beta
        self.rep_weight = rep_weight

        self.hard_loss  = nn.MSELoss()
        self.logit_loss = nn.MSELoss()
        self.rep_loss   = nn.MSELoss()

    def forward(
        self,
        student_logits:  Tensor,   # (B, C, P)
        teacher_logits:  Tensor,   # (B, C, P)
        student_hidden:  Tensor,   # (B, C, H_teacher) — after student's KD proj
        teacher_hidden:  Tensor,   # (B, C, H_teacher)
        targets:         Tensor,   # (B, C, P)
    ) -> Tuple[Tensor, dict]:
        """
        Returns (total_loss, loss_breakdown_dict).
        """
        l_hard  = self.hard_loss(student_logits, targets)
        l_logit = self.logit_loss(student_logits, teacher_logits.detach())
        l_rep   = self.rep_loss(student_hidden, teacher_hidden.detach())

        l_kd    = (1 - self.rep_weight) * l_logit + self.rep_weight * l_rep
        l_total = self.beta * l_hard + self.alpha * l_kd

        return l_total, {
            "loss_total": l_total.item(),
            "loss_hard":  l_hard.item(),
            "loss_logit": l_logit.item(),
            "loss_rep":   l_rep.item(),
            "loss_kd":    l_kd.item(),
        }
