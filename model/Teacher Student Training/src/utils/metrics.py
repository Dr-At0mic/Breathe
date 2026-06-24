"""
Evaluation metrics for air quality forecasting.
Supports per-pollutant reporting and inverse-transform evaluation.
"""

import numpy as np
import torch
from typing import Dict, List, Optional, Union


def _to_numpy(x: Union[torch.Tensor, np.ndarray]) -> np.ndarray:
    if isinstance(x, torch.Tensor):
        return x.detach().cpu().numpy()
    return np.asarray(x)


def mae(pred: np.ndarray, target: np.ndarray) -> float:
    return float(np.mean(np.abs(pred - target)))


def rmse(pred: np.ndarray, target: np.ndarray) -> float:
    return float(np.sqrt(np.mean((pred - target) ** 2)))


def r2_score(pred: np.ndarray, target: np.ndarray) -> float:
    ss_res = np.sum((pred - target) ** 2)
    ss_tot = np.sum((target - np.mean(target)) ** 2)
    if ss_tot == 0:
        return 0.0
    return float(1.0 - ss_res / ss_tot)


def smape(pred: np.ndarray, target: np.ndarray) -> float:
    """Symmetric MAPE — bounded [0, 200], handles near-zero targets gracefully."""
    denom = (np.abs(pred) + np.abs(target)) / 2.0 + 1e-8
    return float(np.mean(np.abs(pred - target) / denom) * 100)


def inverse_transform_targets(
    data: np.ndarray,
    scaler,
    target_indices: List[int],
    n_features: int,
) -> np.ndarray:
    """
    Inverse-transform only target columns by embedding them into a
    full-feature dummy array, applying inverse_transform, then
    extracting the target columns.

    Args:
        data:            (N, P) array of normalised target values
        scaler:          fitted CityScaler
        target_indices:  column positions of targets in the full feature vector
        n_features:      total number of features the scaler was fitted on

    Returns:
        (N, P) array in original physical units
    """
    dummy = np.zeros((len(data), n_features), dtype=np.float32)
    dummy[:, target_indices] = data
    inv = scaler.inverse_transform(dummy)
    return inv[:, target_indices]


def compute_metrics(
    pred: Union[torch.Tensor, np.ndarray],
    target: Union[torch.Tensor, np.ndarray],
    pollutant_names: list = None,
) -> Dict[str, float]:
    """
    Compute MAE, RMSE, R², sMAPE for each pollutant dimension.

    Args:
        pred:   (N, P) predictions
        target: (N, P) ground truth
        pollutant_names: list of P pollutant names

    Returns:
        dict of metric_name -> value (overall + per-pollutant)
    """
    pred = _to_numpy(pred)
    target = _to_numpy(target)

    if pred.ndim == 1:
        pred = pred[:, None]
        target = target[:, None]

    n_pollutants = pred.shape[1]
    if pollutant_names is None:
        pollutant_names = [f"P{i}" for i in range(n_pollutants)]

    results = {}

    # Per-pollutant (computed first so overall R² is a proper average)
    per_r2 = []
    for i, name in enumerate(pollutant_names):
        results[f"MAE_{name}"]   = mae(pred[:, i], target[:, i])
        results[f"RMSE_{name}"]  = rmse(pred[:, i], target[:, i])
        r2_val = r2_score(pred[:, i], target[:, i])
        results[f"R2_{name}"]    = r2_val
        results[f"sMAPE_{name}"] = smape(pred[:, i], target[:, i])
        per_r2.append(r2_val)

    # Overall
    results["MAE"]   = mae(pred, target)
    results["RMSE"]  = rmse(pred, target)
    results["R2"]    = float(np.mean(per_r2))  # mean of per-target R² is more balanced
    results["sMAPE"] = smape(pred, target)

    return results


def format_metrics(metrics: Dict[str, float]) -> str:
    """Pretty-print metric dict."""
    lines = ["=" * 55, f"{'Metric':<25} {'Value':>12}", "-" * 55]
    for k, v in metrics.items():
        lines.append(f"  {k:<23} {v:>12.4f}")
    lines.append("=" * 55)
    return "\n".join(lines)
