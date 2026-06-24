# Breathe — Implementation Summary

> Build log for the production-readiness work that closes the gaps in
> `GAP_ANALYSIS.md`, following `fix_implementation_plan.README.md`.
> **Last updated:** Jun 12, 2026.
>
> Companion docs: `PROJECT_DOCUMENTATION.md` (inventory) → `GAP_ANALYSIS.md`
> (report vs. reality) → `fix_implementation_plan.README.md` (the plan) →
> `chatsummary.README.md` (session decisions) → **this file** (what got built).

---

## Status at a glance

| Phase | Description | Status |
|---|---|---|
| **9.0** | Expand dataset 9 → 29 cities | ✅ Done |
| **9.5** | Out-of-time (2025) validation gate | ✅ Done |
| **1** | Server-side model inference (microservice + rewired `/predicted`) | ✅ Done, e2e-validated |
| **2** | On-device / embedded ONNX in Flutter | ⏭️ Next |
| 3–8 | Offline, backend cleanups, mobile wiring, MLOps, admin, geomap | Pending |
| 9.2+ | Feature enrichment, multi-horizon (real 24 h), station nodes | Pending |

**Headline outcome:** the trained model now produces the live "predicted"
air-quality values the app shows — replacing the historical-average heuristic.
The report's central claim ("the model serves predictions") is true server-side.

---

## Phase 9.0 — Dataset expansion (9 → 29 cities)

**What & why.** The model covered 9 cities trained on 2015–2020 Kaggle data.
Expanded to **29 Indian cities** with national spread using a single clean,
feature-rich source plus a real temperature backfill.

**Data sources**
- `rachitgoyell/vayu-raw` (HuggingFace) — 29 cities, hourly, 2022-08-05 →
  2025-11-26, KNN-imputed; pollutants (PM2.5, PM10, NO2, SO2, CO, O3 in µg/m³) +
  humidity + lat/lon.
- **Open-Meteo ERA5** (no API key) — hourly `temperature_2m` per city (the one
  missing model input).

**New / changed files (`model/Teacher Student Training/`)**
- `scripts/build_cities.py` *(new)* — downloads vayu-raw, fetches ERA5
  temperature, writes per-city CSVs in the pipeline schema, applies a coverage
  threshold. Run via `inv data-cities`.
- `tasks.py` — added `data_cities` task.
- `config.yaml` — 29 cities + lat/lon; `data.time_start 2022-08-05`,
  `data.time_end 2024-12-31`; `evaluation.post_training_slice_start 2025-01-01`
  (2025 held out).
- `main.py`, `scripts/test_model.py` — pass `time_start`/`time_end` into
  `load_city_csv` (fixed a latent bug that hard-coded the 2015–2020 range and
  would have silently dropped all new data).

**Schema** (per city CSV → model features, W=48, F=14):
`PM2.5, PM10, NO2, SO2, CO, O3, temperature, humidity` + 6 cyclical temporal
(`hour/dow/month × sin/cos`); targets `PM2.5, PM10, NO2`.

---

## Retraining (teacher → student knowledge distillation)

Trained locally on an RTX 5070 Ti (Blackwell) with **bf16 AMP + TF32**.

**New / changed files**
- `src/utils/amp.py` *(new)* — `autocast_ctx` (bf16) + `enable_fast_matmul`
  (TF32 + cuDNN benchmark).
- `src/training/train_teacher.py`, `train_student.py`, `epoch_metrics.py` — AMP
  wired through train/val/R² loops; per-epoch R² sampled over a subset for speed.
- `config.yaml` — larger teacher (4.86M params), `batch_size 96`, `amp: true`,
  `eval_subset_batches 40`, **`learning_rate 1.0e-3`** (see note).

**Results** (held-out chronological test split, 29 cities)

| Model | Params | R² (test) | R² (2025 out-of-time) | MAE (test) |
|---|---|---|---|---|
| Teacher | 4.86M | 0.921 | 0.905 | 0.034 |
| **Student (KD)** | **490k** | **0.950** | **0.932** | **0.026** |

Per-pollutant student R² (test): PM2.5 0.960, PM10 0.926, NO2 0.965. Both models
pass the quality gates; 9.9× compression; student inference ~0.85 s.

> **Note (training stability):** an initial `learning_rate 2e-3` caused the
> teacher to diverge/collapse around epoch 26. Checkpoints save only on
> improvement, so the healthy **epoch-22** teacher was preserved and used for
> distillation; LR was reverted to the stable `1e-3` to prevent recurrence.

---

## Phase 9.5 — Out-of-time validation

Evaluated on **2025 data never seen in training** (7,872 windows, all 29
cities) via `scripts/eval_post_training.py` (`inv test-external`):
**Student R² 0.932**, Teacher 0.905. The student's drop from in-distribution
(0.950 → 0.932) is a small, healthy generalization gap. Gate passed.

---

## Phase 1 — Server-side model inference

**Goal:** a live endpoint that returns **model** forecasts, not Open-Meteo /
heuristic. Decoupled as a microservice; NestJS stays the API gateway.

### A) ML inference microservice — `model-serving/` *(new)*

FastAPI + ONNX Runtime. The student ONNX has the graph adjacency baked in as a
constant, so it has a single input `input_window (1,29,48,14)` → single output
`pollutant_forecast (1,29,3)`.

| File | Purpose |
|---|---|
| `app/main.py` | FastAPI app + endpoints |
| `app/inference.py` | ONNX session; per-city MinMax normalize/denormalize (exact sklearn reproduction) |
| `app/openmeteo.py` | builds the live 48h × 14-feature window for all 29 cities (Open-Meteo air + weather, batched) |
| `app/settings.py`, `app/schemas.py` | env config + pydantic models |
| `artifacts/` | `student_air_quality.onnx`, `scalers.json`, `model_metadata.json` |
| `Dockerfile`, `requirements.txt`, `README.md` | container + deps + docs |

**Endpoints**
- `GET /healthz`, `GET /readyz` — liveness / readiness.
- `POST /infer` — low-level: a prepared normalized `(1,29,48,14)` tensor →
  `(29,3)` normalized + de-normalized µg/m³.
- `GET /forecast` — high-level: live Open-Meteo window → per-city next-hour
  µg/m³. Optional `?city=Delhi` or `?lat=&lon=` (snaps to nearest trained city).

**Artifact export** — `scripts/export_serving_artifacts.py` (`inv export-serving`)
emits `scalers.json` (per-city `data_min`/`data_max` for all 14 features) +
`model_metadata.json` (I/O contract, city list + lat/lon, `model_version`) and
copies the ONNX. Current version: **`9.0-29c-20260612`**.

### B) NestJS integration — `backend/src/modules/air-quality/prediction/` *(new)*

| File | Purpose |
|---|---|
| `ml-forecast.client.ts` | HTTP client for the microservice (native `fetch`, timeout + retries — matches the Open-Meteo adapter pattern) |
| `prediction.service.ts` | fetches all-city forecasts, caches in Redis (TTL 30 min), snaps arbitrary lat/lon to nearest trained city |
| `aqi.util.ts` | US-EPA PM2.5 → AQI + recommendation text |

- `air-quality.module.ts` — registers `MlForecastClient` + `PredictionService`.
- `air-quality.service.ts` — `getPredicted()` rewired: primary path returns
  **model** output (`source: "model"`, `modelVersion`, `nextHour`, and a
  `model: {city, distanceKm, pm25, pm10, no2}` block). On any ML error it falls
  back to the original historical-average heuristic with
  `source: "heuristic_fallback"`. Backward-compatible response shape preserved.
- `.env.example` / `.env` — added `ML_SERVICE_URL` (+ optional timeout/retry/
  cache-TTL).
- `docker-compose.yml` — added the `model-serving` service (build context
  `../model-serving`, healthcheck, port 8500).

### C) Validation

**Parity gate** — `scripts/parity_check_serving.py` (`inv parity`) proves the
served artifacts reproduce training: normalize Δ 4.6e-7, denormalize Δ 2.8e-14,
**ONNX vs torch student Δ 3.0e-7**.

**Live end-to-end** (Docker `model-serving` + Redis + Postgres + NestJS):
`GET /v1/air-quality/predicted` returned `source: "model"` — Delhi PM2.5 34 →
AQI 97 (`distanceKm 0.4`), Mumbai PM2.5 24 → AQI 77 (`distanceKm 1.0`). With the
ML container stopped + cache flushed, it correctly degraded to
`source: "heuristic_fallback"`.

---

## How to run it

**1. Export artifacts + retrain/validate** (in `model/Teacher Student Training/`)
```bash
inv data-cities          # build the 29-city dataset (vayu + ERA5)
python main.py           # train teacher + student (KD), export ONNX
inv test                 # held-out test eval
inv test-external        # 2025 out-of-time eval
inv export-serving       # write model-serving/artifacts/{onnx,scalers,metadata}
inv parity               # training-vs-serving parity gate
```

**2. Run the stack** (in `backend/`)
```bash
docker compose up -d redis postgres model-serving   # model-serving healthchecks
# set ML_SERVICE_URL=http://localhost:8500 in backend/.env
npm run start:dev                                     # NestJS at :8080/v1
curl -H "Authorization: Bearer <jwt>" \
  "http://localhost:8080/v1/air-quality/predicted?lat=28.61&lon=77.21"
```

In docker-compose the backend reaches the service as
`ML_SERVICE_URL=http://model-serving:8500`.

---

## Known limitations / honest scope

- **29 fixed cities only.** Requests snap to the nearest trained city
  (`distanceKm` is returned); there is no node for an arbitrary location.
- **Next-hour only** (`forecast_steps: 1`). The app's 24 h / daily figures still
  come from Open-Meteo until a **multi-horizon head** lands (Phase 9.8).
- **Model outputs PM2.5 / PM10 / NO2 only.** O₃ / SO₂ / CO / weather continue to
  come from Open-Meteo; the `/predicted` `o3` field is still a placeholder.
- **TFLite export remains infeasible** (`onnx2tf` fails on LayerNormalization) —
  intentional: deployment uses ONNX Runtime server-side and (Phase 2) on-device.

---

## Next steps

1. **Phase 2 — on-device ONNX in Flutter:** bundle `student_air_quality.onnx` +
   `scalers.json` + `model_metadata.json`, run via the `onnxruntime` Flutter
   package, maintain a rolling 48h × 14-feature buffer per city. Makes the
   "embedded ML" claim real.
2. **Phase 9.2 / 9.8 — model upgrades:** add weather/satellite features (vayu
   already ships AOD, wind, precip, pressure, cloud-cover, crop-burning flags)
   and a multi-horizon head so 24 h forecasts become model-driven.
3. **Phase 4/6 — backend hardening:** token revocation, push delivery, real
   carbon PDF, observability, scheduled retraining + blue-green ONNX swap.
