"""ONNX Runtime predictor + exact reproduction of training normalization.

The student ONNX has the graph adjacency baked in as a constant, so it exposes
a single input ``input_window`` of shape ``(1, C, W, F)`` and a single output
``pollutant_forecast`` of shape ``(1, C, T)``.

Normalization mirrors ``sklearn.preprocessing.MinMaxScaler(feature_range=(0,1))``
fitted per city during training:

    data_range = data_max - data_min        # zeros replaced with 1 (sklearn rule)
    x_scaled   = (x - data_min) / data_range
    x          = x_scaled * data_range + data_min   # inverse
"""

from __future__ import annotations

import json
import logging
import os
from typing import Any

import numpy as np
import onnxruntime as ort

logger = logging.getLogger("model-serving.inference")


class Predictor:
    def __init__(self, artifacts_dir: str, ort_threads: int = 0):
        self.artifacts_dir = artifacts_dir

        with open(os.path.join(artifacts_dir, "model_metadata.json"), encoding="utf-8") as f:
            self.metadata: dict[str, Any] = json.load(f)
        with open(os.path.join(artifacts_dir, "scalers.json"), encoding="utf-8") as f:
            self.scalers_doc: dict[str, Any] = json.load(f)

        self.cities: list[str] = list(self.scalers_doc["cities"])
        self.feature_cols: list[str] = list(self.scalers_doc["feature_cols"])
        self.target_cols: list[str] = list(self.scalers_doc["target_cols"])
        self.target_indices: list[int] = list(self.scalers_doc["target_indices"])
        self.window_size: int = int(self.scalers_doc["window_size"])
        self.num_cities = len(self.cities)
        self.num_features = len(self.feature_cols)
        self.model_version: str = self.metadata.get("model_version", "unknown")
        self.input_name: str = self.metadata.get("input_name", "input_window")
        self.output_name: str = self.metadata.get("output_name", "pollutant_forecast")

        # Per-city (C, F) min / range matrices, ordered exactly as self.cities.
        mins = np.zeros((self.num_cities, self.num_features), dtype=np.float64)
        maxs = np.zeros((self.num_cities, self.num_features), dtype=np.float64)
        for i, city in enumerate(self.cities):
            sc = self.scalers_doc["scalers"][city]
            mins[i] = np.asarray(sc["data_min"], dtype=np.float64)
            maxs[i] = np.asarray(sc["data_max"], dtype=np.float64)
        rng = maxs - mins
        rng[rng == 0.0] = 1.0  # sklearn _handle_zeros_in_scale
        self._data_min = mins
        self._data_range = rng

        # Quick lookup for city -> node index and lat/lon.
        self.city_index = {c: i for i, c in enumerate(self.cities)}
        self.city_coords = {
            n["name"]: (n.get("lat"), n.get("lon")) for n in self.metadata.get("cities", [])
        }

        onnx_path = os.path.join(artifacts_dir, self.metadata.get("onnx_file", "student_air_quality.onnx"))
        so = ort.SessionOptions()
        if ort_threads and ort_threads > 0:
            so.intra_op_num_threads = ort_threads
        self.session = ort.InferenceSession(onnx_path, sess_options=so, providers=["CPUExecutionProvider"])
        logger.info(
            "ONNX session ready: %s | cities=%d W=%d F=%d version=%s",
            os.path.basename(onnx_path), self.num_cities, self.window_size, self.num_features,
            self.model_version,
        )

    # ── normalization helpers ─────────────────────────────────────────
    def normalize_window(self, raw: np.ndarray) -> np.ndarray:
        """(C, W, F) raw → (C, W, F) scaled, clamped to the trained [0,1] range."""
        scaled = (raw - self._data_min[:, None, :]) / self._data_range[:, None, :]
        return np.clip(scaled, 0.0, 1.0).astype(np.float32)

    def denormalize_targets(self, scaled: np.ndarray) -> np.ndarray:
        """(C, T) scaled predictions → (C, T) physical µg/m³ values."""
        out = np.empty_like(scaled, dtype=np.float64)
        for j, ti in enumerate(self.target_indices):
            out[:, j] = scaled[:, j] * self._data_range[:, ti] + self._data_min[:, ti]
        return np.maximum(out, 0.0)  # concentrations cannot be negative

    # ── core ONNX call ────────────────────────────────────────────────
    def infer_normalized(self, window_norm: np.ndarray) -> np.ndarray:
        """(C, W, F) already-normalized → (C, T) normalized predictions."""
        if window_norm.shape != (self.num_cities, self.window_size, self.num_features):
            raise ValueError(
                f"window shape {window_norm.shape} != "
                f"({self.num_cities}, {self.window_size}, {self.num_features})"
            )
        x = window_norm[np.newaxis].astype(np.float32)  # (1, C, W, F)
        out = self.session.run([self.output_name], {self.input_name: x})[0]
        return np.asarray(out).reshape(self.num_cities, len(self.target_cols))

    def infer_tensor(self, tensor: np.ndarray) -> dict[str, np.ndarray]:
        """Low-level /infer: accept a prepared (1,C,W,F) normalized tensor.

        Returns normalized (C,T) and denormalized (C,T)."""
        arr = np.asarray(tensor, dtype=np.float32)
        if arr.shape == (1, self.num_cities, self.window_size, self.num_features):
            arr = arr[0]
        scaled = self.infer_normalized(arr)
        return {"normalized": scaled, "denormalized": self.denormalize_targets(scaled)}

    def predict_from_raw(self, raw_window: np.ndarray) -> dict[str, np.ndarray]:
        """High-level: (C, W, F) raw (physical units) → normalized + µg/m³ preds."""
        norm = self.normalize_window(raw_window)
        scaled = self.infer_normalized(norm)
        return {"normalized": scaled, "denormalized": self.denormalize_targets(scaled)}
