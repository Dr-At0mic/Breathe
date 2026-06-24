"""Pydantic request/response models for the inference API."""

from __future__ import annotations

from pydantic import BaseModel, Field


class InferRequest(BaseModel):
    """Low-level inference: a prepared, already-normalized window tensor.

    Shape must be (1, C, W, F) or (C, W, F) matching the model contract.
    """

    tensor: list = Field(..., description="Normalized window tensor (1,C,W,F) or (C,W,F)")


class CityPrediction(BaseModel):
    city: str
    node_index: int
    lat: float | None = None
    lon: float | None = None
    pm25: float
    pm10: float
    no2: float


class InferResponse(BaseModel):
    model_version: str
    cities: list[str]
    target_cols: list[str]
    normalized: list[list[float]]
    denormalized: list[list[float]]


class ForecastResponse(BaseModel):
    model_version: str
    source: str = "model"
    timezone: str
    window_end: str
    next_hour: str
    target_cols: list[str]
    missing_cities: list[str]
    predictions: list[CityPrediction]


class HealthResponse(BaseModel):
    status: str
    model_version: str | None = None
    cities: int | None = None
    window_size: int | None = None
