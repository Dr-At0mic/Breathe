# Breathe — ML Inference Microservice

FastAPI + ONNX Runtime service that serves **next-hour PM2.5 / PM10 / NO2**
forecasts for the trained Indian cities, using the distilled **GCN-TransGRU
student** model. This is Phase 1 of the production plan: it makes the model
actually predict in the live system (replacing the historical-average heuristic
in the NestJS `/v1/air-quality/predicted` endpoint).

## Why ONNX Runtime (not TFLite)

The student's Transformer / LayerNorm / GRU ops don't convert cleanly to TFLite
(`onnx2tf` fails on `LayerNormalization`). ONNX Runtime supports them natively,
runs the same artifact server-side and on-device, and the ONNX export already
exists. See `../fix_implementation_plan.README.md`.

## Contract

- **Model input:** `input_window` float32 `(1, C, 48, 14)` — `C` cities, 48 hourly
  timesteps, 14 features `[PM2.5, PM10, NO2, SO2, CO, O3, temperature, humidity,
  hour_sin, hour_cos, dow_sin, dow_cos, month_sin, month_cos]`. The graph
  adjacency is baked into the ONNX as a constant, so there is a single input.
- **Model output:** `pollutant_forecast` float32 `(1, C, 3)` — normalized
  `[PM2.5, PM10, NO2]` per city.
- Normalization is per-city MinMax `(0,1)`, reproduced exactly from training via
  `artifacts/scalers.json`.

## Artifacts (`artifacts/`)

Regenerate from the trained model with:

```bash
# in ../model/Teacher Student Training
python scripts/export_serving_artifacts.py      # or: inv export-serving
```

| File | Purpose |
|------|---------|
| `student_air_quality.onnx` | the distilled student model |
| `scalers.json` | per-city MinMax `data_min`/`data_max` for all 14 features |
| `model_metadata.json` | I/O contract, city list + lat/lon, model version |

## Endpoints

| Method | Path | Description |
|--------|------|-------------|
| GET | `/` | service + model info |
| GET | `/healthz` | liveness |
| GET | `/readyz` | readiness (model loaded) |
| POST | `/infer` | low-level: prepared normalized `(1,C,W,F)` tensor → `(C,3)` normalized + µg/m³ |
| GET | `/forecast` | high-level: builds the live window from Open-Meteo → per-city µg/m³ |

`/forecast` query params: `?city=Delhi` (single trained city) or
`?lat=..&lon=..` (snaps to the nearest trained city). No params → all cities.

## Run locally

```bash
python -m venv .venv && .venv/Scripts/activate    # Windows
pip install -r requirements.txt
uvicorn app.main:app --host 0.0.0.0 --port 8500
curl "http://localhost:8500/forecast?city=Delhi"
```

## Run with Docker

```bash
# from ../backend
docker compose up -d model-serving
```

The backend reaches the service via `ML_SERVICE_URL=http://model-serving:8500`.

## Configuration (env)

| Var | Default | Notes |
|-----|---------|-------|
| `ARTIFACTS_DIR` | `./artifacts` | location of the exported artifacts |
| `OPEN_METEO_AIR_URL` | Open-Meteo air-quality API | pollutant history (no key) |
| `OPEN_METEO_WEATHER_URL` | Open-Meteo forecast API | temperature/humidity (no key) |
| `FORECAST_TIMEZONE` | `Asia/Kolkata` | timezone for cyclical temporal features |
| `OPEN_METEO_TIMEOUT_S` | `20` | upstream request timeout |
| `OPEN_METEO_RETRIES` | `3` | upstream retry attempts |
| `ORT_THREADS` | `0` | ONNX Runtime intra-op threads (0 = auto) |

## Parity / acceptance

`../model/Teacher Student Training/scripts/parity_check_serving.py` proves the
served artifacts reproduce training (normalization, denormalization, and ONNX vs
the torch student) within float tolerance.
