"""Breathe ML Inference microservice — FastAPI + ONNX Runtime.

Serves next-hour PM2.5 / PM10 / NO2 forecasts for the 29 trained Indian cities
from the distilled GCN-TransGRU student model.

Endpoints
---------
  GET  /                 service + model info
  GET  /healthz          liveness
  GET  /readyz           readiness (model + artifacts loaded)
  POST /infer            low-level: prepared (1,C,W,F) normalized tensor -> (C,T)
  GET  /forecast         high-level: live Open-Meteo window -> per-city µg/m³
                         optional ?city=Delhi or ?lat=..&lon=.. (nearest-city snap)
"""

from __future__ import annotations

import contextlib
import logging
import math
import time

import httpx
import numpy as np
from fastapi import FastAPI, HTTPException, Query

from . import __version__
from .inference import Predictor
from .openmeteo import build_window
from .schemas import (
    CityPrediction,
    ForecastResponse,
    HealthResponse,
    InferRequest,
    InferResponse,
)
from .settings import settings

logging.basicConfig(level=getattr(logging, settings.log_level.upper(), logging.INFO))
logger = logging.getLogger("model-serving")

state: dict = {}


@contextlib.asynccontextmanager
async def lifespan(app: FastAPI):
    logger.info("Loading predictor from %s", settings.artifacts_dir)
    state["predictor"] = Predictor(settings.artifacts_dir, ort_threads=settings.ort_threads)
    state["http"] = httpx.AsyncClient(headers={"User-Agent": f"breathe-model-serving/{__version__}"})
    yield
    await state["http"].aclose()


app = FastAPI(title="Breathe ML Inference", version=__version__, lifespan=lifespan)


def _predictor() -> Predictor:
    p = state.get("predictor")
    if p is None:
        raise HTTPException(status_code=503, detail="Model not loaded")
    return p


def _haversine(lat1, lon1, lat2, lon2) -> float:
    r = 6371.0
    p1, p2 = math.radians(lat1), math.radians(lat2)
    dphi = math.radians(lat2 - lat1)
    dl = math.radians(lon2 - lon1)
    a = math.sin(dphi / 2) ** 2 + math.cos(p1) * math.cos(p2) * math.sin(dl / 2) ** 2
    return 2 * r * math.asin(math.sqrt(a))


def _nearest_city(p: Predictor, lat: float, lon: float) -> str:
    best, best_d = None, float("inf")
    for c in p.cities:
        clat, clon = p.city_coords[c]
        if clat is None or clon is None:
            continue
        d = _haversine(lat, lon, clat, clon)
        if d < best_d:
            best, best_d = c, d
    return best


@app.get("/", response_model=HealthResponse)
def root() -> HealthResponse:
    p = state.get("predictor")
    if p is None:
        return HealthResponse(status="starting")
    return HealthResponse(
        status="ok", model_version=p.model_version, cities=p.num_cities, window_size=p.window_size
    )


@app.get("/healthz", response_model=HealthResponse)
def healthz() -> HealthResponse:
    return HealthResponse(status="ok")


@app.get("/readyz", response_model=HealthResponse)
def readyz() -> HealthResponse:
    p = state.get("predictor")
    if p is None:
        raise HTTPException(status_code=503, detail="Model not loaded")
    return HealthResponse(
        status="ready", model_version=p.model_version, cities=p.num_cities, window_size=p.window_size
    )


@app.post("/infer", response_model=InferResponse)
def infer(req: InferRequest) -> InferResponse:
    p = _predictor()
    try:
        tensor = np.asarray(req.tensor, dtype=np.float32)
    except Exception as exc:  # noqa: BLE001
        raise HTTPException(status_code=400, detail=f"Invalid tensor: {exc}") from exc
    try:
        out = p.infer_tensor(tensor)
    except ValueError as exc:
        raise HTTPException(status_code=400, detail=str(exc)) from exc
    return InferResponse(
        model_version=p.model_version,
        cities=p.cities,
        target_cols=p.target_cols,
        normalized=out["normalized"].astype(float).tolist(),
        denormalized=out["denormalized"].astype(float).tolist(),
    )


@app.get("/forecast", response_model=ForecastResponse)
async def forecast(
    city: str | None = Query(None, description="Return only this city (must be a trained city)"),
    lat: float | None = Query(None, description="Latitude; snaps to nearest trained city"),
    lon: float | None = Query(None, description="Longitude; snaps to nearest trained city"),
) -> ForecastResponse:
    p = _predictor()
    t0 = time.perf_counter()
    try:
        win = await build_window(p, state["http"])
    except Exception as exc:  # noqa: BLE001
        logger.exception("Window build failed")
        raise HTTPException(status_code=502, detail=f"Upstream data error: {exc}") from exc

    result = p.predict_from_raw(win.raw)
    denorm = result["denormalized"]  # (C, T)

    # Optional filtering / nearest-city snap.
    selected = list(range(p.num_cities))
    if city is not None:
        if city not in p.city_index:
            raise HTTPException(status_code=404, detail=f"Unknown city '{city}'")
        selected = [p.city_index[city]]
    elif lat is not None and lon is not None:
        nearest = _nearest_city(p, lat, lon)
        selected = [p.city_index[nearest]]

    preds = []
    for i in selected:
        clat, clon = p.city_coords[p.cities[i]]
        preds.append(
            CityPrediction(
                city=p.cities[i],
                node_index=i,
                lat=clat,
                lon=clon,
                pm25=round(float(denorm[i, 0]), 2),
                pm10=round(float(denorm[i, 1]), 2),
                no2=round(float(denorm[i, 2]), 2),
            )
        )

    logger.info("forecast: %d cities in %.0f ms", len(preds), (time.perf_counter() - t0) * 1000)
    return ForecastResponse(
        model_version=p.model_version,
        timezone=win.timezone,
        window_end=win.window_end,
        next_hour=win.next_hour,
        target_cols=p.target_cols,
        missing_cities=win.missing_cities,
        predictions=preds,
    )
