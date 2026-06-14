"""
Configuration loader and helper utilities.
"""

import yaml
import os
import random
import logging
from pathlib import Path
from types import SimpleNamespace

import numpy as np
import torch

logger = logging.getLogger(__name__)


def load_config(path: str = "config.yaml") -> dict:
    """Load YAML config and return as nested dict."""
    with open(path, "r") as f:
        cfg = yaml.safe_load(f)
    return cfg


def dict_to_namespace(d: dict) -> SimpleNamespace:
    """Recursively convert dict to SimpleNamespace for attribute access."""
    ns = SimpleNamespace()
    for k, v in d.items():
        if isinstance(v, dict):
            setattr(ns, k, dict_to_namespace(v))
        else:
            setattr(ns, k, v)
    return ns


def set_seed(seed: int = 42) -> None:
    """Set global random seeds for reproducibility."""
    random.seed(seed)
    np.random.seed(seed)
    torch.manual_seed(seed)
    torch.cuda.manual_seed_all(seed)
    torch.backends.cudnn.deterministic = True
    torch.backends.cudnn.benchmark = False
    logger.info(f"Global seed set to {seed}")


def get_device() -> torch.device:
    """Return best available torch device."""
    if torch.cuda.is_available():
        device = torch.device("cuda")
        logger.info(f"Using GPU: {torch.cuda.get_device_name(0)}")
    else:
        device = torch.device("cpu")
        logger.info("GPU not found, using CPU")
    return device


def setup_logging(log_dir: str = "logs", level: int = logging.INFO) -> None:
    """Configure root logger to write to console and file."""
    os.makedirs(log_dir, exist_ok=True)
    log_file = os.path.join(log_dir, "pipeline.log")

    fmt = "%(asctime)s | %(levelname)-8s | %(name)s | %(message)s"
    datefmt = "%Y-%m-%d %H:%M:%S"

    logging.basicConfig(
        level=level,
        format=fmt,
        datefmt=datefmt,
        handlers=[
            logging.StreamHandler(),
            logging.FileHandler(log_file, mode="a", encoding="utf-8"),
        ],
    )
    logger.info(f"Logging initialised — writing to {log_file}")


def ensure_dirs(cfg: dict) -> None:
    """Create all output directories specified in config."""
    dirs = [
        cfg["data"]["raw_dir"],
        cfg["data"]["processed_dir"],
        cfg["data"]["cache_dir"],
        cfg["output"]["checkpoints_dir"],
        cfg["output"]["logs_dir"],
        os.path.join(cfg["output"]["logs_dir"], "eval_reports"),
        cfg["output"]["exports_dir"],
    ]
    for d in dirs:
        Path(d).mkdir(parents=True, exist_ok=True)
