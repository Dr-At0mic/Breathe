"""Runtime configuration, read from environment variables.

All values have sensible defaults so the service runs out of the box for local
development; override via env (or docker-compose) in production.
"""

from __future__ import annotations

import os
from dataclasses import dataclass


def _env(name: str, default: str) -> str:
    val = os.getenv(name)
    return val if val not in (None, "") else default


@dataclass(frozen=True)
class Settings:
    # Where the exported artifacts live (onnx + scalers.json + model_metadata.json)
    artifacts_dir: str = _env(
        "ARTIFACTS_DIR",
        os.path.join(os.path.dirname(os.path.dirname(os.path.abspath(__file__))), "artifacts"),
    )

    # Open-Meteo endpoints (no API key required)
    open_meteo_air_url: str = _env(
        "OPEN_METEO_AIR_URL", "https://air-quality-api.open-meteo.com/v1/air-quality"
    )
    open_meteo_weather_url: str = _env(
        "OPEN_METEO_WEATHER_URL", "https://api.open-meteo.com/v1/forecast"
    )
    # Timezone used to derive the cyclical temporal features (Indian cities → IST,
    # matching the training timestamps).
    timezone: str = _env("FORECAST_TIMEZONE", "Asia/Kolkata")

    http_timeout_s: float = float(_env("OPEN_METEO_TIMEOUT_S", "20"))
    http_retries: int = int(_env("OPEN_METEO_RETRIES", "3"))

    # ONNX Runtime intra-op threads (0 = let ORT decide)
    ort_threads: int = int(_env("ORT_THREADS", "0"))

    log_level: str = _env("LOG_LEVEL", "INFO")


settings = Settings()
