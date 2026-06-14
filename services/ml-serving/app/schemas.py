"""Pydantic request/response models."""

from __future__ import annotations

from pydantic import BaseModel, Field


class InferRequest(BaseModel):
    """Low-level inference: a fully-prepared, normalized (1, C, W, F) tensor."""
    tensor: list = Field(..., description="Nested list shaped (1, C, W, F), already normalized")


class InferResponse(BaseModel):
    output: list = Field(..., description="Nested list shaped (1, C, T), normalized predictions")
    model_version: str


class CityPrediction(BaseModel):
    city: str
    lat: float | None = None
    lon: float | None = None
    pm25: float
    pm10: float
    no2: float
    us_aqi: int
    category: str


class ForecastResponse(BaseModel):
    model_version: str
    asof: str
    target_cols: list[str]
    predictions: list[CityPrediction]


class HealthResponse(BaseModel):
    status: str
    model_version: str | None = None
    cities: int | None = None
    window: int | None = None
    features: int | None = None
