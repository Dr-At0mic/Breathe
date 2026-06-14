# Breathe ML Serving

FastAPI + ONNX Runtime microservice — distilled **GCN-TransGRU student** forecasts for **29 Indian cities**.

**Port:** `8500` (default)

## Quick start

```bash
cp .env.example .env   # if present
# From repo root (recommended — uses services/ml-serving/.venv):
npm run ml:install
npm run ml:serve
```

Or manually:

```bash
cd services/ml-serving
python -m venv .venv
.venv\Scripts\activate          # Windows
pip install -r requirements.txt
uvicorn app.main:app --host 0.0.0.0 --port 8500
```

Docker: included in root `docker-compose.yml` as `ml-serving`.

## Artifacts (`artifacts/`)

| File | Purpose |
|------|---------|
| `student_air_quality.onnx` | Student model; adjacency baked in. In `(1,29,48,14)` → out `(1,29,3)` |
| `scalers.json` | Per-city MinMax for 14 features |
| `model_metadata.json` | Cities, version (`student-29city-v1`), I/O contract |

Regenerate from training:

```bash
cd ml/training
inv export-serving    # → services/ml-serving/artifacts/
inv parity            # ONNX vs PyTorch gate
```

## Endpoints

| Method | Path | Description |
|--------|------|-------------|
| GET | `/`, `/healthz`, `/readyz` | Health + model metadata |
| POST | `/infer` | Raw normalized tensor → tensor |
| GET | `/forecast` | Live Open-Meteo window → PM2.5/PM10/NO2 + US AQI (all cities) |
| GET | `/forecast?lat=&lon=` | Nearest-city forecast |
| GET | `/graph` | Spatial city graph JSON |
| GET | `/evaluate/live-2h` | Live accuracy vs Open-Meteo (2h lag) |

Optional auth: set `ML_API_KEY`; clients send `X-API-Key`. Match `ML_SERVICE_API_KEY` on the API.

## Configuration

| Var | Default | Notes |
|-----|---------|-------|
| `ARTIFACTS_DIR` | `./artifacts` | ONNX + scalers + metadata |
| `ML_API_KEY` | — | Enable in production |
| `OPEN_METEO_AIR_URL` / `OPEN_METEO_WEATHER_URL` | Open-Meteo | Live data |
| `TIMEZONE` | `Asia/Kolkata` | Window alignment |
| `ORT_THREADS` | `0` | ONNX Runtime threads |
| `PORT` | `8500` | Listen port |

## Docs

- [**Model guide**](../../docs/model.md) — architecture diagrams, live evaluation charts, prediction reports
- [API reference](../../docs/api-reference.md#ml-serving-api-servicesml-serving) — request/response shapes
- [Architecture](../../docs/architecture.md) — model + live forecast flow
- [Environment](../../docs/environment.md) — `ML_API_KEY`, Docker wiring

## Regenerate documentation assets

```bash
npm run ml:doc-assets    # from repo root → docs/assets/model/*.png + JSON reports
npm run ml:accuracy      # live 2h-lag eval only (stdout)
```
