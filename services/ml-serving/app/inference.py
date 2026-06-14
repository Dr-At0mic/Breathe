"""ONNX Runtime predictor that reproduces training normalisation exactly.

Loads ``model_metadata.json`` (I/O contract + city/feature order),
``scalers.json`` (per-city MinMax) and ``student_air_quality.onnx``
(adjacency baked in). All numbers match the PyTorch student via
parity_check_serving.py.
"""

from __future__ import annotations

import json
import os

import numpy as np
import onnxruntime as ort


class Predictor:
    def __init__(self, artifacts_dir: str, ort_threads: int = 0):
        self.artifacts_dir = artifacts_dir

        with open(os.path.join(artifacts_dir, "model_metadata.json"), encoding="utf-8") as f:
            self.meta = json.load(f)
        with open(os.path.join(artifacts_dir, "scalers.json"), encoding="utf-8") as f:
            scalers = json.load(f)

        self.cities: list[str] = self.meta["cities"]
        self.city_index = {c: i for i, c in enumerate(self.cities)}
        self.feature_cols: list[str] = self.meta["feature_cols"]
        self.base_feature_cols: list[str] = self.meta["base_feature_cols"]
        self.temporal_cols: list[str] = self.meta["temporal_cols"]
        self.target_cols: list[str] = self.meta["target_cols"]
        self.target_indices: list[int] = self.meta["target_indices"]
        self.window_size: int = self.meta["window_size"]
        self.num_features: int = self.meta["num_features"]
        self.model_version: str = self.meta["model_version"]
        self.city_coords: list[dict] = self.meta.get("city_coords", [])

        C = len(self.cities)
        F = self.num_features
        self._min = np.zeros((C, F), dtype=np.float32)
        self._max = np.ones((C, F), dtype=np.float32)
        for ci, city in enumerate(self.cities):
            self._min[ci] = np.asarray(scalers["scalers"][city]["min"], dtype=np.float32)
            self._max[ci] = np.asarray(scalers["scalers"][city]["max"], dtype=np.float32)
        self._range = np.where((self._max - self._min) == 0, 1.0, self._max - self._min)

        so = ort.SessionOptions()
        if ort_threads and ort_threads > 0:
            so.intra_op_num_threads = ort_threads
        self.session = ort.InferenceSession(
            os.path.join(artifacts_dir, "student_air_quality.onnx"),
            sess_options=so,
            providers=["CPUExecutionProvider"],
        )
        self.input_name = self.session.get_inputs()[0].name

    # ── normalisation ────────────────────────────────────────────────────
    def normalize_window(self, raw: np.ndarray) -> np.ndarray:
        """(C, W, F) raw → scaled, using per-city per-feature MinMax."""
        raw = np.asarray(raw, dtype=np.float32)
        mn = self._min[:, None, :]
        rng = self._range[:, None, :]
        return (raw - mn) / rng

    def denormalize_targets(self, scaled: np.ndarray) -> np.ndarray:
        """(C, T) scaled targets → physical units (µg/m³)."""
        scaled = np.asarray(scaled, dtype=np.float32)
        ti = self.target_indices
        tmin = self._min[:, ti]
        trng = self._range[:, ti]
        return scaled * trng + tmin

    # ── inference ────────────────────────────────────────────────────────
    def infer_tensor(self, tensor: np.ndarray) -> dict:
        """Low-level: tensor (1, C, W, F) normalized → {output: (1, C, T)}."""
        tensor = np.asarray(tensor, dtype=np.float32)
        out = self.session.run(None, {self.input_name: tensor})[0]
        return {"output": out}

    def infer_normalized(self, window_norm: np.ndarray) -> np.ndarray:
        """(C, W, F) normalized → (C, T) normalized predictions."""
        x = np.asarray(window_norm, dtype=np.float32)[None, ...]
        return self.infer_tensor(x)["output"][0]

    def predict_from_raw(self, raw_window: np.ndarray) -> dict:
        """(C, W, F) raw → physical-unit predictions per city.

        Returns {"scaled": (C,T), "physical": (C,T)}.
        """
        norm = self.normalize_window(raw_window)
        pred_scaled = self.infer_normalized(norm)
        pred_phys = self.denormalize_targets(pred_scaled)
        return {"scaled": pred_scaled, "physical": pred_phys}
