"""
Indian National AQI category bins for PM2.5 (µg/m³).

Used for classification-style confusion matrices on regression outputs.
Source: CPCB / National Air Quality Index (NAQI) breakpoints for PM2.5.
"""

from __future__ import annotations

from typing import List, Tuple

import numpy as np

# (upper_bound_inclusive, label) — last bucket catches all above previous
PM25_INDIAN_AQI: List[Tuple[float, str]] = [
    (30.0, "Good"),
    (60.0, "Satisfactory"),
    (90.0, "Moderate"),
    (120.0, "Poor"),
    (250.0, "Very Poor"),
    (380.0, "Severe"),
    (float("inf"), "Hazardous"),
]

PM25_CATEGORY_LABELS = [label for _, label in PM25_INDIAN_AQI]


def pm25_to_aqi_category(values: np.ndarray) -> np.ndarray:
    """Map PM2.5 µg/m³ to category index 0..len(PM25_INDIAN_AQI)-1."""
    v = np.asarray(values, dtype=np.float64).reshape(-1)
    v = np.clip(v, 0.0, None)
    idx = np.zeros(len(v), dtype=np.int32)
    for i, (upper, _) in enumerate(PM25_INDIAN_AQI):
        if i == 0:
            mask = v <= upper
        else:
            prev_upper = PM25_INDIAN_AQI[i - 1][0]
            mask = (v > prev_upper) & (v <= upper)
        idx[mask] = i
    return idx


def confusion_matrix_aqi(
    y_true_physical: np.ndarray,
    y_pred_physical: np.ndarray,
) -> np.ndarray:
    """Confusion matrix (n_classes, n_classes) for Indian AQI PM2.5 categories."""
    yt = pm25_to_aqi_category(y_true_physical)
    yp = pm25_to_aqi_category(y_pred_physical)
    n = len(PM25_INDIAN_AQI)
    cm = np.zeros((n, n), dtype=np.int64)
    for t, p in zip(yt, yp):
        cm[int(t), int(p)] += 1
    return cm
