"""Breathe ML inference microservice — FastAPI + ONNX Runtime."""

from __future__ import annotations

import math
import os
from contextlib import asynccontextmanager

import httpx
import numpy as np
from fastapi import FastAPI, HTTPException, Query, Request
from fastapi.responses import JSONResponse
from starlette.middleware.base import BaseHTTPMiddleware

from . import settings
from .aqi import aqi_category, pm25_to_us_aqi
from .inference import Predictor
from .graph import build_graph_json
from .openmeteo import build_window
from .schemas import (
    CityPrediction,
    ForecastResponse,
    HealthResponse,
    InferRequest,
    InferResponse,
)

_state: dict = {}


@asynccontextmanager
async def lifespan(app: FastAPI):
    _state["predictor"] = Predictor(settings.ARTIFACTS_DIR, ort_threads=settings.ORT_THREADS)
    _state["client"] = httpx.AsyncClient(headers={"User-Agent": "breathe-model-serving/1.0"})
    try:
        yield
    finally:
        await _state["client"].aclose()


app = FastAPI(title="Breathe ML Inference", version="1.0.0", lifespan=lifespan)


class ApiKeyMiddleware(BaseHTTPMiddleware):
    """Optional shared secret — set ML_API_KEY in production."""

    OPEN_PATHS = {"/", "/healthz", "/readyz", "/docs", "/openapi.json"}

    async def dispatch(self, request: Request, call_next):
        if request.url.path in self.OPEN_PATHS:
            return await call_next(request)
        expected = settings.ML_API_KEY
        if not expected:
            return await call_next(request)
        provided = request.headers.get("x-api-key") or ""
        if not provided and request.headers.get("authorization", "").startswith("Bearer "):
            provided = request.headers["authorization"][7:]
        if provided != expected:
            return JSONResponse(status_code=401, content={"detail": "Unauthorized"})
        return await call_next(request)


app.add_middleware(ApiKeyMiddleware)


def _predictor() -> Predictor:
    p = _state.get("predictor")
    if p is None:
        raise HTTPException(status_code=503, detail="model not loaded")
    return p


def _health() -> HealthResponse:
    p = _state.get("predictor")
    if p is None:
        return HealthResponse(status="loading")
    return HealthResponse(
        status="ok",
        model_version=p.model_version,
        cities=len(p.cities),
        window=p.window_size,
        features=p.num_features,
    )


@app.get("/", response_model=HealthResponse)
@app.get("/healthz", response_model=HealthResponse)
@app.get("/readyz", response_model=HealthResponse)
def health() -> HealthResponse:
    return _health()


@app.post("/infer", response_model=InferResponse)
def infer(req: InferRequest) -> InferResponse:
    p = _predictor()
    tensor = np.asarray(req.tensor, dtype=np.float32)
    if tensor.ndim != 4:
        raise HTTPException(status_code=422, detail="tensor must be 4-D (1, C, W, F)")
    expected = (1, len(p.cities), p.window_size, p.num_features)
    if tensor.shape != expected:
        raise HTTPException(
            status_code=422,
            detail=f"tensor shape {tensor.shape} != expected {expected}",
        )
    out = p.infer_tensor(tensor)["output"]
    return InferResponse(output=out.tolist(), model_version=p.model_version)


def _haversine(lat1: float, lon1: float, lat2: float, lon2: float) -> float:
    r = 6371.0
    p1, p2 = math.radians(lat1), math.radians(lat2)
    dphi = math.radians(lat2 - lat1)
    dlmb = math.radians(lon2 - lon1)
    a = math.sin(dphi / 2) ** 2 + math.cos(p1) * math.cos(p2) * math.sin(dlmb / 2) ** 2
    return 2 * r * math.asin(math.sqrt(a))


def _nearest_city(p: Predictor, lat: float, lon: float) -> int:
    best_i, best_d = 0, float("inf")
    for i, c in enumerate(p.city_coords):
        d = _haversine(lat, lon, c["lat"], c["lon"])
        if d < best_d:
            best_i, best_d = i, d
    return best_i


@app.get("/forecast", response_model=ForecastResponse)
async def forecast(
    lat: float | None = Query(None),
    lon: float | None = Query(None),
) -> ForecastResponse:
    p = _predictor()
    try:
        window = await build_window(p, _state["client"])
    except Exception as exc:  # noqa: BLE001
        raise HTTPException(status_code=502, detail=f"live data fetch failed: {exc}")

    result = p.predict_from_raw(window.raw)
    phys = result["physical"]  # (C, T)

    selected = range(len(p.cities))
    if lat is not None and lon is not None:
        selected = [_nearest_city(p, lat, lon)]

    preds: list[CityPrediction] = []
    for ci in selected:
        pm25, pm10, no2 = (float(phys[ci, 0]), float(phys[ci, 1]), float(phys[ci, 2]))
        pm25 = max(0.0, pm25)
        aqi = pm25_to_us_aqi(pm25)
        coord = p.city_coords[ci]
        preds.append(CityPrediction(
            city=p.cities[ci],
            lat=coord.get("lat"),
            lon=coord.get("lon"),
            pm25=round(pm25, 2),
            pm10=round(max(0.0, pm10), 2),
            no2=round(max(0.0, no2), 2),
            us_aqi=aqi,
            category=aqi_category(aqi),
        ))

    return ForecastResponse(
        model_version=p.model_version,
        asof=window.asof,
        target_cols=p.target_cols,
        predictions=preds,
    )


@app.get("/graph")
def graph() -> dict:
    """Spatial city graph for admin visualization."""
    p = _predictor()
    meta = p.meta
    gparams = meta.get("graph", {})
    return build_graph_json(
        p.city_coords,
        distance_threshold_km=gparams.get("distance_threshold_km", 1500),
        top_k_neighbors=gparams.get("top_k_neighbors", 3),
    )


@app.get("/evaluate/live-2h")
async def evaluate_live_2h() -> dict:
    """Live accuracy: input window ends 2h ago vs current Open-Meteo (not training data)."""
    import importlib.util
    script = os.path.join(os.path.dirname(os.path.dirname(__file__)), "scripts", "live_accuracy_2h.py")
    spec = importlib.util.spec_from_file_location("live_accuracy_2h", script)
    mod = importlib.util.module_from_spec(spec)
    spec.loader.exec_module(mod)
    try:
        return await mod.run_eval()
    except Exception as exc:  # noqa: BLE001
        raise HTTPException(status_code=502, detail=str(exc))
