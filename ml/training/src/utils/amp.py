"""Mixed-precision helpers.

Blackwell (RTX 50-series) has excellent bf16 throughput. bf16 autocast needs
no GradScaler (unlike fp16), so this stays simple: a context manager that is a
no-op unless AMP is enabled and we are on CUDA.
"""

from __future__ import annotations

import contextlib

import torch


def autocast_ctx(enabled: bool, device: torch.device):
    """Return a bf16 autocast context on CUDA when enabled, else a no-op."""
    if enabled and getattr(device, "type", str(device)) == "cuda":
        return torch.autocast(device_type="cuda", dtype=torch.bfloat16)
    return contextlib.nullcontext()


def enable_fast_matmul() -> None:
    """Enable TF32 + cuDNN autotuner for faster training on Ampere+/Blackwell."""
    if torch.cuda.is_available():
        torch.backends.cudnn.benchmark = True
        torch.backends.cuda.matmul.allow_tf32 = True
        torch.backends.cudnn.allow_tf32 = True
        try:
            torch.set_float32_matmul_precision("high")
        except Exception:
            pass
