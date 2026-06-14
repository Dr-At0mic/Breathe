"""Runtime configuration, read from environment variables."""

from __future__ import annotations

import os


def _int(name: str, default: int) -> int:
    try:
        return int(os.environ.get(name, default))
    except (TypeError, ValueError):
        return default


def _float(name: str, default: float) -> float:
    try:
        return float(os.environ.get(name, default))
    except (TypeError, ValueError):
        return default


_HERE = os.path.dirname(os.path.dirname(os.path.abspath(__file__)))

ARTIFACTS_DIR: str = os.environ.get(
    "ARTIFACTS_DIR", os.path.join(_HERE, "artifacts")
)

# Open-Meteo endpoints (free, no key).
OPEN_METEO_AIR_URL: str = os.environ.get(
    "OPEN_METEO_AIR_URL", "https://air-quality-api.open-meteo.com/v1/air-quality"
)
OPEN_METEO_WEATHER_URL: str = os.environ.get(
    "OPEN_METEO_WEATHER_URL", "https://api.open-meteo.com/v1/forecast"
)

TIMEZONE: str = os.environ.get("TIMEZONE", "Asia/Kolkata")

HTTP_TIMEOUT: float = _float("HTTP_TIMEOUT", 25.0)
HTTP_RETRIES: int = _int("HTTP_RETRIES", 3)

# onnxruntime intra-op threads (0 = let ORT decide).
ORT_THREADS: int = _int("ORT_THREADS", 0)

# Shared secret for api ↔ ml-serving (optional in local dev; set ML_REQUIRE_AUTH=true in production).
ML_API_KEY: str = os.environ.get("ML_API_KEY", "")

def _truthy(name: str) -> bool:
    return os.environ.get(name, "").strip().lower() in ("1", "true", "yes")

if _truthy("ML_REQUIRE_AUTH") and not ML_API_KEY:
    raise RuntimeError("ML_API_KEY is required when ML_REQUIRE_AUTH is enabled")

PORT: int = _int("PORT", 8500)
