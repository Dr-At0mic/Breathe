"""
PyTorch Dataset and DataLoader utilities for multi-city air quality data.

With time-aligned preprocessing, all cities share the same number of samples.
The MultiCityDataset stacks city tensors along the city dimension.
"""

import logging
from typing import Dict, List, Tuple

import numpy as np
import torch
from torch.utils.data import Dataset, DataLoader

logger = logging.getLogger(__name__)


class AirQualityDataset(Dataset):
    """Single-city dataset: returns (X_window, y_target) tensors."""

    def __init__(self, X: np.ndarray, y: np.ndarray):
        self.X = torch.from_numpy(X)
        self.y = torch.from_numpy(y)

    def __len__(self) -> int:
        return len(self.X)

    def __getitem__(self, idx: int) -> Tuple[torch.Tensor, torch.Tensor]:
        return self.X[idx], self.y[idx]


class MultiCityDataset(Dataset):
    """
    Stacks per-city datasets into a single (C, W, F) / (C, P) sample.

    After time alignment in preprocessing, all cities have the same count.
    A length check is kept as a safety net — it logs a warning if triggered
    but should never fire with aligned data.
    """

    def __init__(self, city_datasets: list):
        self.city_datasets = city_datasets
        lengths = [len(ds) for ds in city_datasets]

        if len(set(lengths)) > 1:
            logger.warning(
                f"City sample counts differ ({lengths}); "
                f"truncating all to {min(lengths)} — "
                f"this should not happen with time-aligned preprocessing"
            )

        self.n_samples = min(lengths)

    def __len__(self) -> int:
        return self.n_samples

    def __getitem__(self, idx: int) -> Tuple[torch.Tensor, torch.Tensor]:
        xs, ys = [], []
        for ds in self.city_datasets:
            x, y = ds[idx]
            xs.append(x)
            ys.append(y)
        return torch.stack(xs, dim=0), torch.stack(ys, dim=0)


def build_dataloaders(
    preprocessed: dict,
    batch_size: int = 32,
    num_workers: int = 0,
) -> Tuple[DataLoader, DataLoader, DataLoader]:
    """Build train / val / test DataLoaders from preprocessed split dict."""
    logger.info("Building DataLoaders …")

    cities = preprocessed["cities"]
    splits = preprocessed["splits"]

    def _make_loader(split_key: str, shuffle: bool) -> DataLoader:
        city_datasets = []
        for city in cities:
            X, y = splits[city][split_key]
            city_datasets.append(AirQualityDataset(X, y))

        multi = MultiCityDataset(city_datasets)
        logger.info(f"  {split_key:5s} dataset: {len(multi):,} samples")
        return DataLoader(
            multi,
            batch_size=batch_size,
            shuffle=shuffle,
            num_workers=num_workers,
            drop_last=(split_key == "train"),
            pin_memory=torch.cuda.is_available(),
        )

    train_loader = _make_loader("train", shuffle=True)
    val_loader   = _make_loader("val",   shuffle=False)
    test_loader  = _make_loader("test",  shuffle=False)

    return train_loader, val_loader, test_loader


def build_oos_eval_loader(
    xy_per_city: Dict[str, Tuple[np.ndarray, np.ndarray]],
    cities: List[str],
    batch_size: int,
    num_workers: int = 0,
) -> DataLoader:
    """
    DataLoader for a single chronological split (e.g. post-training evaluation).
    ``xy_per_city[city]`` is (X, y) with identical first dimension across cities.
    """
    city_datasets = []
    for city in cities:
        X, y = xy_per_city[city]
        city_datasets.append(AirQualityDataset(X, y))

    multi = MultiCityDataset(city_datasets)
    logger.info(f"  OOS eval dataset: {len(multi):,} samples")
    return DataLoader(
        multi,
        batch_size=batch_size,
        shuffle=False,
        num_workers=num_workers,
        drop_last=False,
        pin_memory=torch.cuda.is_available(),
    )
