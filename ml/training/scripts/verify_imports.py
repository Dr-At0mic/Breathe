"""Verify all packages required for ML training are importable."""
import sys

CHECKS = [
    ("torch", "torch"),
    ("numpy", "numpy"),
    ("pandas", "pandas"),
    ("sklearn", "sklearn"),
    ("scipy", "scipy"),
    ("matplotlib", "matplotlib"),
    ("seaborn", "seaborn"),
    ("tqdm", "tqdm"),
    ("yaml", "yaml"),
    ("joblib", "joblib"),
    ("tensorboard", "tensorboard"),
    ("invoke", "invoke"),
    ("requests", "requests"),
    ("kaggle", "kaggle"),
    ("onnx", "onnx"),
    ("onnxruntime", "onnxruntime"),
]

failed = []
for label, mod in CHECKS:
    try:
        m = __import__(mod)
        ver = getattr(m, "__version__", "ok")
        print(f"  OK   {label:<15} {ver}")
    except ImportError as e:
        print(f"  FAIL {label:<15} {e}")
        failed.append(label)

if failed:
    print(f"\nFAILED: {', '.join(failed)}")
    sys.exit(1)

import torch

print(f"\n  torch CUDA available: {torch.cuda.is_available()}")
print("\nAll required packages OK.")
