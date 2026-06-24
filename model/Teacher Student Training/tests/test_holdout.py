"""
Holdout / unseen-data guarantees for evaluation (unittest stdlib only).

Run:
  python -m unittest discover -s tests -v
  inv verify-holdout
"""

from __future__ import annotations

import os
import sys
import unittest

import numpy as np
import yaml

ROOT = os.path.dirname(os.path.dirname(os.path.abspath(__file__)))
if ROOT not in sys.path:
    sys.path.insert(0, ROOT)

from src.data.preprocessing import temporal_split  # noqa: E402


class TestTemporalHoldoutNoLeakage(unittest.TestCase):
    """Chronological split must partition indices with train < val < test in time order."""

    def test_three_way_partition_counts(self):
        N = 1000
        W, F = 48, 14
        X = np.random.randn(N, W, F).astype(np.float32)
        y = np.random.randn(N, 3).astype(np.float32)
        train_ratio, val_ratio = 0.7, 0.15
        (X_tr, y_tr), (X_va, y_va), (X_te, y_te) = temporal_split(
            X, y, train_ratio, val_ratio
        )
        n_tr, n_va, n_te = len(X_tr), len(X_va), len(X_te)
        self.assertEqual(n_tr + n_va + n_te, N)
        self.assertEqual(n_tr, int(N * train_ratio))
        self.assertEqual(n_va, int(N * val_ratio))

    def test_slices_are_contiguous_non_overlapping(self):
        N = 200
        X = np.arange(N).reshape(N, 1, 1).astype(np.float32)
        y = np.zeros((N, 1), dtype=np.float32)
        (X_tr, _), (X_va, _), (X_te, _) = temporal_split(X, y, 0.7, 0.15)
        # Window index at end of train must be strictly before first val window
        last_tr = int(X_tr[-1, 0, 0])
        first_va = int(X_va[0, 0, 0])
        last_va = int(X_va[-1, 0, 0])
        first_te = int(X_te[0, 0, 0])
        self.assertLess(last_tr, first_va)
        self.assertLess(last_va, first_te)


@unittest.skipUnless(
    os.path.isfile(os.path.join(ROOT, "data", "raw", "delhi.csv")),
    "Real evaluation tests need data/raw/*.csv (run: inv data)",
)
class TestRealCsvsPresentForEval(unittest.TestCase):
    """Ensures every city in config has a matching raw CSV — real data, not synthetic."""

    def test_all_config_cities_have_raw_csv(self):
        cfg_path = os.path.join(ROOT, "config.yaml")
        self.assertTrue(os.path.isfile(cfg_path))
        with open(cfg_path, encoding="utf-8") as f:
            cfg = yaml.safe_load(f)
        raw_dir = os.path.join(ROOT, cfg["data"]["raw_dir"])
        for city in cfg["data"]["cities"]:
            name = city["name"]
            path = os.path.join(raw_dir, f"{name.lower()}.csv")
            self.assertTrue(
                os.path.isfile(path),
                f"Missing real CSV for {name}: {path}",
            )


if __name__ == "__main__":
    unittest.main()
