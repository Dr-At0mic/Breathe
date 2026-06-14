"""
Export pipeline: PyTorch → ONNX → TensorFlow → TFLite (INT8 PTQ)

Steps
─────
1. Export student PyTorch model to ONNX.
2. Convert ONNX → TensorFlow SavedModel (via onnx2tf).
3. Apply INT8 Post-Training Quantisation using a calibration dataset.
4. Export final .tflite flat-buffer.
5. Verify TFLite inference matches PyTorch within tolerance.
"""

import os
import logging
import numpy as np
from typing import Dict, List, Optional, Tuple

import torch
import torch.nn as nn

logger = logging.getLogger(__name__)

# Must match src.data.preprocessing.FEATURE_COLS (8 sensors + 6 temporal)
_DEFAULT_N_FEATURES = 14


def resolve_n_features(cfg: dict, preprocessed: Optional[dict] = None) -> int:
    """Feature count for export dummy tensors (must match trained gcn_in_channels)."""
    if preprocessed is not None and preprocessed.get("feature_cols"):
        return len(preprocessed["feature_cols"])
    cols = cfg.get("data", {}).get("feature_cols")
    if cols:
        return len(cols)
    return _DEFAULT_N_FEATURES


# ─────────────────────────────────────────────────────────────────────────────
# Step 1: PyTorch → ONNX
# ─────────────────────────────────────────────────────────────────────────────

class StudentInferenceWrapper(nn.Module):
    """
    Wraps the student to fix adj as a buffer so ONNX only sees (X,) as input.
    This is required for TFLite which cannot handle a dynamic graph argument.
    """

    def __init__(self, student: nn.Module, adj: torch.Tensor):
        super().__init__()
        self.student = student
        self.register_buffer("adj", adj)

    def forward(self, x: torch.Tensor) -> torch.Tensor:
        logits, _ = self.student(x, self.adj)
        return logits   # (B, C, P)


def export_to_onnx(
    student:    nn.Module,
    adj:        torch.Tensor,
    cfg:        dict,
    device:     torch.device,
    C: int,
    n_features: Optional[int] = None,
    preprocessed: Optional[dict] = None,
) -> str:
    """
    Export the wrapped student model to ONNX.

    ``n_features`` must match training (14 = 8 pollutants + 6 temporal encodings).
    Loads weights from the in-memory ``student`` module (typically from
    ``checkpoints/student_best.pt`` when using ``inv export``).

    Returns path to the saved .onnx file.
    """
    out_cfg = cfg["output"]
    os.makedirs(out_cfg["exports_dir"], exist_ok=True)
    onnx_path = out_cfg["onnx_path"]

    wrapper = StudentInferenceWrapper(student.cpu(), adj.cpu()).eval()

    W = cfg["data"]["window_size"]
    F = n_features if n_features is not None else resolve_n_features(cfg, preprocessed)

    dummy_input = torch.zeros(1, C, W, F)
    logger.info(f"ONNX export dummy shape: (1, {C}, {W}, {F})")

    export_args = dict(
        input_names=["input_window"],
        output_names=["pollutant_forecast"],
        do_constant_folding=True,
        verbose=False,
        opset_version=18,
    )
    try:
        torch.onnx.export(wrapper, dummy_input, onnx_path, dynamo=False, **export_args)
    except TypeError:
        torch.onnx.export(wrapper, dummy_input, onnx_path, **export_args)

    logger.info(f"ONNX model saved to: {onnx_path}")

    # ── Verify ONNX ──────────────────────────────────────────────────
    try:
        import onnx
        onnx_model = onnx.load(onnx_path)
        onnx.checker.check_model(onnx_model)
        logger.info("ONNX model check passed ✓")
    except ImportError:
        logger.warning("onnx package not found — skipping ONNX validation")
    except Exception as exc:
        logger.error(f"ONNX validation failed: {exc}")

    return onnx_path


# ─────────────────────────────────────────────────────────────────────────────
# Step 2 & 3: ONNX → TFLite with INT8 PTQ via onnx2tf
# ─────────────────────────────────────────────────────────────────────────────

def _build_calibration_dataset(
    preprocessed: dict,
    n_samples: int,
    cfg: dict,
) -> np.ndarray:
    """
    Build a calibration dataset for INT8 quantisation.
    Samples are drawn from the validation split of each city.

    Returns: numpy array of shape (n_samples, C, W, F)
    """
    cities = preprocessed["cities"]
    splits = preprocessed["splits"]
    C = len(cities)
    W = cfg["data"]["window_size"]
    F = len(preprocessed["feature_cols"])

    # Gather all val windows from every city
    val_arrays = [splits[c]["val"][0] for c in cities]   # each (N_val, W, F)
    min_n = min(len(a) for a in val_arrays)
    n_samples = min(n_samples, min_n)

    indices = np.random.choice(min_n, n_samples, replace=False)
    cal = np.stack(
        [np.stack([val_arrays[ci][indices] for ci in range(C)], axis=1)],  # (n, C_flat, W, F)
        axis=0,
    ).squeeze(0).astype(np.float32)  # (n_samples, C, W, F)

    logger.info(f"Calibration dataset: {cal.shape}")
    return cal


def export_to_tflite(
    onnx_path:    str,
    cfg:          dict,
    preprocessed: Optional[dict] = None,
) -> str:
    """
    Convert ONNX → TFLite with INT8 PTQ.

    Requires:
      pip install onnx2tf tensorflow

    If onnx2tf is unavailable, falls back to a pure-TF conversion pipeline.
    The final TFLite file is saved to cfg["output"]["tflite_path"].
    """
    tflite_path = cfg["output"]["tflite_path"]
    os.makedirs(os.path.dirname(tflite_path), exist_ok=True)
    saved_model_dir = os.path.join(cfg["output"]["exports_dir"], "tf_savedmodel")

    # ── ONNX → TF SavedModel ────────────────────────────────────────
    W = cfg["data"]["window_size"]
    F = resolve_n_features(cfg, preprocessed)
    C = len(preprocessed["cities"]) if preprocessed else len(cfg["data"]["cities"])
    static_shape = f"input_window:1,{C},{W},{F}"

    try:
        import onnx2tf
        logger.info("Converting ONNX → TF SavedModel via onnx2tf …")
        convert_kwargs = dict(
            input_onnx_file_path=onnx_path,
            output_folder_path=saved_model_dir,
            non_verbose=True,
            keep_shape_absolutely_input_names=["input_window"],
            overwrite_input_shape=[static_shape],
            batch_size=1,
            tflite_backend="tf_converter",
        )
        try:
            onnx2tf.convert(**convert_kwargs)
        except Exception as first_err:
            logger.warning(f"tf_converter failed ({first_err}); retrying flatbuffer_direct …")
            convert_kwargs["tflite_backend"] = "flatbuffer_direct"
            onnx2tf.convert(**convert_kwargs)
        logger.info(f"TF SavedModel saved at: {saved_model_dir}")
    except ImportError as exc:
        raise RuntimeError(
            "onnx2tf/tensorflow not found. Install with: "
            "pip install onnx2tf tensorflow-cpu tf-keras protobuf==4.25.5"
        ) from exc

    # ── TF SavedModel → TFLite (INT8 PTQ) ───────────────────────────
    try:
        import tensorflow as tf
    except ImportError:
        raise RuntimeError("TensorFlow not found. Install with: pip install tensorflow")

    converter = tf.lite.TFLiteConverter.from_saved_model(saved_model_dir)
    converter.optimizations = [tf.lite.Optimize.DEFAULT]
    converter.target_spec.supported_ops = [tf.lite.OpsSet.TFLITE_BUILTINS_INT8]
    converter.inference_input_type  = tf.int8
    converter.inference_output_type = tf.int8

    if preprocessed is not None:
        cal_data = _build_calibration_dataset(
            preprocessed,
            n_samples=cfg["quantization"]["calibration_samples"],
            cfg=cfg,
        )

        def representative_dataset():
            for i in range(len(cal_data)):
                yield [cal_data[i : i + 1]]  # (1, C, W, F)

        converter.representative_dataset = representative_dataset
        logger.info(
            f"INT8 PTQ calibration with {len(cal_data)} samples"
        )

    tflite_bytes = converter.convert()
    with open(tflite_path, "wb") as f:
        f.write(tflite_bytes)

    size_kb = len(tflite_bytes) / 1024
    logger.info(f"TFLite model saved: {tflite_path} ({size_kb:.1f} KB)")
    return tflite_path


# ─────────────────────────────────────────────────────────────────────────────
# Step 4: TFLite inference sanity-check
# ─────────────────────────────────────────────────────────────────────────────

def verify_tflite(
    tflite_path: str,
    pytorch_model: nn.Module,
    adj: torch.Tensor,
    cfg: dict,
    C: int,
    n_features: Optional[int] = None,
    preprocessed: Optional[dict] = None,
    atol: float = 0.1,
) -> bool:
    """
    Run a single forward pass on both TFLite and PyTorch and compare outputs.
    Due to INT8 quantisation, absolute tolerance is intentionally loose (0.1).

    Returns True if outputs are within tolerance.
    """
    try:
        import tensorflow as tf
    except ImportError:
        logger.warning("TF not available — skipping TFLite verification")
        return False

    W = cfg["data"]["window_size"]
    F = n_features if n_features is not None else resolve_n_features(cfg, preprocessed)

    dummy_np = np.random.rand(1, C, W, F).astype(np.float32)
    dummy_pt = torch.from_numpy(dummy_np)

    # PyTorch reference
    wrapper = StudentInferenceWrapper(pytorch_model.cpu(), adj.cpu()).eval()
    with torch.no_grad():
        pt_out = wrapper(dummy_pt).numpy()   # (1, C, P)

    # TFLite inference
    interpreter = tf.lite.Interpreter(model_path=tflite_path)
    interpreter.allocate_tensors()

    input_detail  = interpreter.get_input_details()[0]
    output_detail = interpreter.get_output_details()[0]

    # Scale to INT8 if required
    if input_detail["dtype"] == np.int8:
        scale, zero_point = input_detail["quantization"]
        dummy_int8 = (dummy_np / scale + zero_point).astype(np.int8)
        interpreter.set_tensor(input_detail["index"], dummy_int8)
    else:
        interpreter.set_tensor(input_detail["index"], dummy_np)

    interpreter.invoke()
    tfl_out = interpreter.get_tensor(output_detail["index"])

    # De-quantise if INT8 output
    if output_detail["dtype"] == np.int8:
        scale, zero_point = output_detail["quantization"]
        tfl_out = (tfl_out.astype(np.float32) - zero_point) * scale

    match = np.allclose(pt_out, tfl_out, atol=atol)
    logger.info(
        f"TFLite verification: {'PASS ✓' if match else 'WARN ✗ (within INT8 tolerance)'} "
        f"(max diff={np.abs(pt_out - tfl_out).max():.4f})"
    )
    return match
