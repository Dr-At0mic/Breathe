# Breathe

Air quality intelligence platform for India — live AQI, GCN-TransGRU ML forecasts (29 cities), trip planning, and wellness insights.

Model version **student-29city-v1** · Last verified June 2026

## Monorepo layout

```
breathe/
├── apps/
│   ├── mobile/          Flutter client (iOS / Android) + on-device ONNX
│   ├── web/             React + Vite user SPA
│   └── admin/           React + Vite ML ops dashboard
├── services/
│   ├── api/             NestJS REST API (PostgreSQL, Redis, Garage S3)
│   └── ml-serving/      FastAPI + ONNX Runtime (GCN-TransGRU student)
├── ml/
│   └── training/        PyTorch teacher→student pipeline, data, export
├── infrastructure/
│   ├── docker/          Garage config, OSRM data directory
│   └── scripts/         docker-up, ml-serve, osrm-build
├── docs/                Architecture, API, UI, environment, security
├── docker-compose.yml   Full stack orchestration
└── package.json         Root scripts
```

## Quick start (local development)

### 1. Prerequisites

- Node.js 20+, Python 3.12+, Flutter 3.11+, Docker Desktop

### 2. Configuration

```bash
cp .env.example .env
cp infrastructure/docker/garage.toml.example infrastructure/docker/garage.toml
cp services/api/.env.example services/api/.env
cp services/ml-serving/.env.example services/ml-serving/.env   # if present
# apps/web, apps/admin, apps/mobile — copy .env.example → .env
```

Set `JWT_SECRET`, `JWT_REFRESH_SECRET`, `ML_API_KEY` / `ML_SERVICE_API_KEY`, and `ADMIN_EMAIL`. See [docs/environment.md](docs/environment.md).

### 3. Start services

```bash
npm run ml:install          # Python venv for ml-serving (first time)
npm run docker:up           # Postgres, Redis, Garage, ML, API, OSRM (OSRM build can take a while)
# Or run individually:
npm run api:dev             # API — PORT from services/api/.env (3000 or 8080)
npm run ml:serve            # ML serving on :8500
```

### 4. Clients

```bash
npm run web:dev             # http://localhost:5173
npm run admin:dev           # http://localhost:5174
cd apps/mobile && flutter run
```

### 5. Smoke tests & model assets

```bash
npm run e2e:smoke           # API + ML health checks
npm run ml:doc-assets       # Regenerate all model charts + metrics JSON (committed)
npm run ml:accuracy         # Live 2h accuracy eval only
```


## ML training & export

```bash
cd ml/training
python -m venv .venv && .venv\Scripts\activate   # Windows
pip install -r requirements.txt
inv train-student           # or inv train-teacher then inv train-student
inv export-serving          # → services/ml-serving/artifacts/
inv parity                  # ONNX vs PyTorch gate
```

---

## Project report

> Thesis / project report cross-check — end-to-end flows, offline & live metrics, mobile ONNX bundle (~1.51 MB), architecture, and report-vs-code deltas.

Companion docs: [docs/model.md](docs/model.md) · [docs/architecture.md](docs/architecture.md) · [docs/ui-guide.md](docs/ui-guide.md) · [docs/api-reference.md](docs/api-reference.md)

**Contents:** [Executive summary](#1-executive-summary) · [ML model](#3-ml-model--gcn-transgru) · [Training data](#4-training-data--evaluation-splits) · [Performance](#5-model-performance--visualizations) · [Inference](#6-inference-pipeline-live) · [Deployment](#7-deployment-surfaces) · [Mobile](#8-mobile-application-detailed) · [Web](#9-web-application) · [Admin](#10-admin-dashboard) · [API](#11-api-layer) · [Flows](#12-end-to-end-user-flows) · [Infrastructure](#13-infrastructure--data-stores) · [Offline](#14-offline--resilience-behavior) · [Deltas](#15-report-vs-implementation--honest-deltas) · [Reproduce](#16-reproducibility-commands)

### 1. Executive summary

**Breathe** is an air-quality intelligence platform for **India** that:

- Forecasts **PM2.5, PM10, and NO2** across **29 Indian cities** using a distilled **GCN-TransGRU** neural network.
- Serves predictions via a **FastAPI + ONNX Runtime** microservice, a **NestJS API**, and **on-device ONNX** on Flutter mobile.
- Provides **wellness UX**: home AQI dashboard, 24h/7d forecasts, health recommendations, trip planning with **OSRM** routing, journey archive, and admin **ML ops** (drift, live accuracy).

| Layer | Technology |
|-------|------------|
| Training | PyTorch teacher → knowledge-distilled student → ONNX export |
| Server inference | `services/ml-serving` (FastAPI, ONNX Runtime) |
| API | `services/api` (NestJS, PostgreSQL, Redis, Garage S3) |
| Mobile | Flutter + `flutter_onnxruntime` + bundled ONNX |
| Web / Admin | React + Vite |
| Live weather/AQ input | Open-Meteo (not training CSVs at runtime) |
| Training data | CPCB / vayu-raw CSVs, 29 cities, 2022-08 → 2025 |

---

### 3. ML model — GCN-TransGRU

### 3.1 Architecture (deployed student)

Spatio-temporal graph network: per-timestep **GCN** over city graph → **Transformer** → **BiGRU** → linear head.

```
INPUT   (1, 29, 48, 14)   batch × cities × hours × features  [normalized]
  │
  ▼
GCN     spatial mixing on haversine + k-NN graph (adjacency baked into ONNX)
  │
  ▼
Transformer + BiGRU   temporal encoding per city
  │
  ▼
OUTPUT  (1, 29, 3)    PM2.5, PM10, NO2  [normalized → denormalized at serving]
```

| Component | **Student (deployed)** | **Teacher (training only)** |
|-----------|------------------------|----------------------------|
| GCN | 32 → 32, 2 layers | 192 → 96, 2 layers |
| Transformer | d=64, 4 heads, 2 layers, FFN 192 | d=192, 8 heads, 4 layers, FFN 768 |
| GRU | hidden 96, 2 layers bi | hidden 320, 2 layers bi |
| Parameters | **~490k** | **~4.86M** |
| Export | **ONNX** (~1.5 MB), graph constant in graph | `teacher_best.pt` checkpoint |

Implementation: `ml/training/src/models/gcn_transgru.py`

### 3.2 Input features (F = 14)

| Index | Feature | Source at inference |
|-------|---------|---------------------|
| 0–2 | PM2.5, PM10, NO2 | Open-Meteo / sensors |
| 3–5 | SO2, CO, O3 | Open-Meteo |
| 6–7 | temperature, humidity | Open-Meteo ERA5 |
| 8–13 | hour/dow/month sin/cos | Derived (timezone **Asia/Kolkata**) |

- **Window W = 48 hours** (two diurnal cycles).
- **Normalization:** per-city MinMax from training only (`scalers.json`).

### 3.3 Spatial graph (29 cities)

| Parameter | Value |
|-----------|-------|
| Cities | 29 (see §4.2 list) |
| Edge rule | Haversine ≤ **1500 km** |
| k-NN fallback | **3** neighbors per isolated node |
| Self-loops | Yes |
| Adjacency | Symmetric normalized **Â = D⁻½ A D⁻½** |

### 3.4 Knowledge distillation

| Setting | Value |
|---------|-------|
| Temperature T | 2.0 |
| α, β | 0.5 each |
| Representation weight | 0.3 |
| KD epochs | 120 |
| KD learning rate | 3×10⁻⁴ |

Config: `ml/training/config.yaml`

### 3.5 Quantization & mobile format

| Format | Status |
|--------|--------|
| **ONNX float32** | **Deployed** (server + mobile) |
| **TFLite INT8 PTQ** | **Not deployed** — `LayerNormalization` ops fail `onnx2tf` conversion |

Pipeline exists in `ml/training/src/export/tflite_exporter.py` (`inv export` with TFLite path) but production uses **ONNX Runtime** only.

---

### 4. Training data & evaluation splits

### 4.1 Dataset

| Field | Value |
|-------|-------|
| Source | CPCB / **vayu-raw** CSVs (`ml/training/data/raw/`) |
| Cities | **29** Indian state capitals / major cities |
| Raw span | 2022-08-05 → 2025-11 (per city CSV availability) |
| **Training fit window** | 2022-08-05 → **2024-12-31** (`data.time_end`) |
| Chronological split | 70% train / 15% val / 15% test (within fit window) |
| **Out-of-time holdout** | **2025-01-01 → latest** (`evaluation.post_training_slice_start`) — never used in gradient updates |

### 4.2 City list (model order = metadata order)

Agartala, Ahmedabad, Aizawl, Bengaluru, Bhopal, Bhubaneswar, Chandigarh, Chennai, Dehradun, Delhi, Gangtok, Gurugram, Guwahati, Hyderabad, Imphal, Itanagar, Jaipur, Kohima, Kolkata, Lucknow, Mumbai, Panaji, Patna, Raipur, Ranchi, Shillong, Shimla, Thiruvananthapuram, Visakhapatnam.

Coordinates: `apps/mobile/assets/ml/model_metadata.json` · `ml/training/config.yaml`

### 4.3 Training commands

```bash
cd ml/training
inv data-cities          # preprocess 29-city dataset
inv train-teacher        # teacher GCN-TransGRU
inv train-student        # KD student
inv test-external        # out-of-time 2025 eval
inv export-serving       # → services/ml-serving/artifacts/
inv parity               # ONNX vs PyTorch gate (max Δ ≈ 4×10⁻⁷)
```

---

### 5. Model performance & visualizations

All charts below live in **`docs/assets/model/`** (committed to git). Regenerate before thesis submission:

```bash
npm run ml:doc-assets          # PNGs + live_eval_report.json + offline_metrics.json
cd ml/training && inv test-external   # extra PDF/PNG when training CSVs present
```

### 5.1 Architecture & data-flow diagrams

![GCN-TransGRU architecture](docs/assets/model/architecture.png)

**Explanation:** Student inference stack — GCN spatial mixing → Transformer → BiGRU → 3-pollutant head. Teacher (~4.86M) distills to student (~490k). Input `(1,29,48,14)` normalized; adjacency baked into ONNX.

![Spatial graph](docs/assets/model/spatial_graph.png)

**Explanation:** 29-city GCN graph. Edges: haversine ≤1500 km + k=3 NN. Weights = Gaussian kernel on distance.

![Inference flow](docs/assets/model/inference_flow.png)

**Explanation:** Live path: Open-Meteo → 48h window → MinMax → ONNX → denormalize → AQI. Uses T−2h lag protocol for evaluation parity.

### 5.2 Offline evaluation (training / test data — CPCB CSVs)

Evaluated on data **not used in gradient updates** for the final student run.

![Offline R²](docs/assets/model/offline_r2.png)

**Explanation:** Blue = chronological 15% held-out test (≤2024). Orange = **2025 out-of-time** slice never seen in training. JSON: `docs/assets/model/offline_metrics.json`.

| Split | PM2.5 R² | PM10 R² | NO2 R² | **Overall R²** |
|-------|----------|---------|--------|----------------|
| Held-out test (chronological 15% within train window) | **0.954** | **0.911** | **0.972** | **0.945** |
| Out-of-time **2025** (never in training) | **0.912** | **0.910** | **0.959** | **0.927** |

**ONNX parity:** max absolute error vs PyTorch ≈ **4×10⁻⁷** (`inv parity`).

**Reproduce:** `cd ml/training && inv test-external` · `inv test --model student` · `python scripts/test_model.py` → PDF + plots in `logs/eval_reports/` and `logs/plots/`.

### 5.3 Live / real-time evaluation (Open-Meteo — NOT training data)

**Production sanity check** against live Open-Meteo (29 cities). Protocol: window ends T−2h → predicts T−1h → compared to Open-Meteo at T.

![Live accuracy](docs/assets/model/live_accuracy.png)

**Explanation:** Per-pollutant MAE and R² vs **current** Open-Meteo hour. Stricter than offline CSV eval.

![PM2.5 scatter](docs/assets/model/prediction_scatter_pm25.png)

**Explanation:** Each point = one city. Ideal = red diagonal. NCR cities (Delhi, Gurugram) in upper-right; model tracks magnitude with lag on spikes.

**Latest run** (`docs/assets/model/live_eval_report.json`):

| Field | Value |
|-------|-------|
| Evaluated at | 2026-06-15T10:35 UTC |
| Model version | student-29city-v1 |
| Window ends | 2026-06-15T08:00 |
| Predicts for | 2026-06-15T09:00 |
| Compared to current hour | 2026-06-15T10:00 |

**vs current Open-Meteo:**

| Pollutant | MAE (µg/m³) | RMSE | R² | MAPE |
|-----------|-------------|------|-----|------|
| PM2.5 | 3.85 | 6.15 | **0.965** | 10.7% |
| PM10 | 25.00 | 59.50 | **0.851** | 23.5% |
| NO2 | 2.02 | 2.87 | **0.821** | 56.9% |
| **Overall** | **10.29** | **34.58** | **0.876** | 30.4% |

**Fair 1-step baseline (pred T−1h vs actual T−1h):** PM2.5 R²=0.954 · PM10 R²=0.858 · NO2 R²=0.973

**Caveat:** Live eval uses **Open-Meteo**, not CPCB ground stations.

### 5.4 Live forecast snapshot

![PM2.5 map](docs/assets/model/pm25_map.png)

**Explanation:** Geographic bubble map — size/color = predicted PM2.5. Validates spatial patterns (NCR hotspot vs coastal lows).

![Top cities forecast](docs/assets/model/forecast_top_cities.png)

**Explanation:** Top 12 cities by predicted PM2.5 vs Open-Meteo current readings.

As-of **2026-06-15T10:00** (`docs/assets/model/live_forecast_snapshot.json`):

| City | PM2.5 (µg/m³) | PM10 | NO2 | Note |
|------|---------------|------|-----|------|
| Gurugram | 121.4 | 436.9 | 22.0 | Highest PM2.5 in snapshot |
| Delhi | 104.3 | 389.7 | 16.9 | NCR cluster |
| Lucknow | 83.1 | 357.8 | 7.5 | |
| Mumbai | 15.8 | 44.7 | 2.9 | Coastal, lower |
| Bengaluru | 17.4 | 31.8 | 3.0 | |

### 5.5 Asset index

| File | Type | Description |
|------|------|-------------|
| `architecture.png` | Diagram | Model block diagram |
| `spatial_graph.png` | Map | 29-city GCN edges |
| `inference_flow.png` | Diagram | Live serving pipeline |
| `offline_r2.png` | Chart | Offline R² bars |
| `offline_metrics.json` | Metrics | CPCB hold-out R² JSON |
| `live_accuracy.png` | Chart | Live MAE / R² |
| `prediction_scatter_pm25.png` | Chart | Pred vs actual scatter |
| `forecast_top_cities.png` | Chart | Top-12 city bars |
| `pm25_map.png` | Map | Geographic PM2.5 |
| `live_eval_report.json` | Metrics | Full live eval + per-city |
| `live_forecast_snapshot.json` | Data | All-city live predictions |
| `manifest.json` | Meta | Generation timestamp |

---

### 6. Inference pipeline (live)

At runtime the model **never reads training CSVs**. Both server and mobile assemble a fresh tensor from **Open-Meteo**.

```
Open-Meteo (29 cities × ~52h air + weather)
    │
    ▼
Build 48-step tensor (14 features, Asia/Kolkata temporal encodings)
    │
    ▼
Per-city MinMax normalize (scalers.json from training)
    │
    ▼
ONNX Runtime inference  →  (29, 3) normalized pollutants
    │
    ▼
Denormalize → physical µg/m³ → US EPA AQI (PM2.5-based)
    │
    ▼
Nearest-city snap for arbitrary lat/lon (haversine)
```

Diagram: `docs/assets/model/inference_flow.png`

**Server:** `services/ml-serving/app/openmeteo.py` + `inference.py`  
**Mobile:** `apps/mobile/lib/ml/open_meteo_window_builder.dart` + `onnx_predictor.dart`

---

### 7. Deployment surfaces

| Surface | Path / component | When used |
|---------|------------------|-----------|
| **ml-serving** | `GET /forecast`, `POST /infer`, `GET /evaluate/live-2h` | Server-side ONNX; Open-Meteo fetch + inference |
| **NestJS API** | `GET /v1/air-quality/predicted` | Model-first; Redis cache; heuristic fallback |
| **NestJS API** | `GET /v1/air-quality/home-bundle` | Home dashboard (Open-Meteo current + forecasts, not student model) |
| **Flutter mobile** | `OnDeviceMlService` | **Predicted AQI only** (see §8.3) |
| **Admin** | `GET /v1/admin/ml/*` | Graph, forecast bars, live accuracy, drift |

### Prediction source values (`source` field)

| Value | Meaning |
|-------|---------|
| `model` | Server ml-serving ONNX forecast |
| `on_device` | Mobile bundled ONNX |
| `heuristic` | Historical-average fallback (ML unavailable) |
| `heuristic_fallback` | Same family when ML client errors |

---

### 8. Mobile application (detailed)

### 8.1 Overview

| Field | Value |
|-------|-------|
| Framework | **Flutter** 3.11+ |
| Package | `com.breathe.user` |
| Auth | Bearer JWT in **flutter_secure_storage** |
| HTTP | **Dio** with token refresh interceptor |
| Maps | flutter_map, flutter_osm_plugin |
| Push | Firebase Cloud Messaging |

### 8.2 On-device model bundle (quantized / compressed)

**Deployed format: ONNX float32** (not TFLite INT8 in production).

| Asset | Path | Size (measured) |
|-------|------|-----------------|
| ONNX model | `assets/ml/student_air_quality.onnx` | **~1,547 KB (~1.51 MB)** |
| Scalers | `assets/ml/scalers.json` | **~15.5 KB** |
| Metadata | `assets/ml/model_metadata.json` | **~4.4 KB** |
| **Total ML bundle** | | **~1.57 MB** |

Runtime package: `flutter_onnxruntime: ^1.8.0`  
Model version in metadata: **`student-29city-v1`**

**Report note:** If your thesis cites “~43 KB TFLite on-device,” that target was **not achieved** for this architecture — LayerNormalization blocks TFLite conversion. The **implemented** mobile deployment is **~1.5 MB ONNX**.

### 8.3 When on-device ML runs

| Screen / API call | Uses on-device ONNX? | Notes |
|-------------------|----------------------|-------|
| **Home** (`HomeScreen`) | **No** | `GET /air-quality/home-bundle` via API (Open-Meteo-backed current + hourly/daily) |
| **Forecast insights** | **No** | API forecasts + extras |
| **Trip draft edit** (`EditTripDraftScreen`) | **Yes** | `AirQualityRepository.getPredicted()` → `OnDeviceMlService.predict()` first |
| **Web predicted** (edit trip draft) | **No** | API only |

**`getPredicted()` resolution order (mobile):**

1. If `ON_DEVICE_ML` ≠ `false` (default **on**): run local ONNX + live Open-Meteo window build.
2. On failure → `GET /v1/air-quality/predicted` (server ML or heuristic).
3. Response includes `source: on_device` | `model` | `heuristic`.

Code: `apps/mobile/lib/data/repositories/air_quality_repository.dart` · `apps/mobile/lib/ml/on_device_ml_service.dart`

### 8.4 On-device inference steps

1. Load ONNX + scalers from app assets (once at startup).
2. Fetch Open-Meteo air-quality + weather for **all 29 cities** (same logic as ml-serving).
3. Build `(29, 48, 14)` window; normalize with bundled scalers.
4. Run ONNX via `flutter_onnxruntime`.
5. Snap user lat/lon to nearest trained city (haversine).
6. Return PM2.5-based AQI + `source: on_device`.

**Requires internet** for Open-Meteo window assembly — ONNX alone is not sufficient offline today.

### 8.5 Navigation & tabs

| Tab | Root | Nested flows |
|-----|------|--------------|
| 0 HOME | `HomeScreen` | Forecast insights, AQI detail |
| 1 TRIPS | `TripsScreen` | Plan ahead, trip details, **edit draft** (predicted AQI) |
| 2 PROFILE | `ArchiveScreen` | Profile, health prefs, saved locations, notifications, help, journey archive |

Auth: Login → Register (OTP) → Forgot password

### 8.6 Background refresh

- Active tab refresh bus: default **300 s** (`BACKGROUND_REFRESH_INTERVAL_SEC` in `.env`).
- Home silent refresh keeps **last loaded data** if network fails (stale-while-revalidate in memory only).

### 8.7 Key mobile env vars

| Variable | Purpose |
|----------|---------|
| `API_BASE_URL` | Backend base (use **LAN IP** for physical devices) |
| `LAN_HOST` | Rewrite `localhost` media URLs for phones |
| `IS_EMULATOR` | `10.0.2.2` for Android emulator |
| `ON_DEVICE_ML` | `false` disables bundled ONNX path |
| `HOME_BUNDLE_RECEIVE_TIMEOUT_MS` | Default 60000 |

---

### 9. Web application

| Field | Value |
|-------|-------|
| Stack | React + Vite + React Query + React Router |
| Dev URL | `http://localhost:5173` |
| Auth | HttpOnly cookies (`X-Auth-Mode: cookie`) |
| ML | **API only** — no on-device model |

### Routes

Public: `/login`, `/register`, `/forgot-password`  
App: `/home`, `/home/forecast`, `/trips`, `/trips/plan`, `/trips/:id`, `/trips/drafts/:id/edit`, `/profile/*`, `/archive/:id`, `/notifications`, `/help`

### Home data flow

`HomePage` → `GET /air-quality/home-bundle` (lat/lon from `GeoProvider` + browser geolocation).  
Refetch interval: **5 minutes**. No local ONNX.

### Trip draft predicted AQI

`EditTripDraftPage` → `GET /air-quality/predicted` (server ML).

---

### 10. Admin dashboard

| Field | Value |
|-------|-------|
| Stack | React + Vite |
| Dev URL | `http://localhost:5174` |
| Access | JWT cookie + **`role: admin`** (`ADMIN_EMAIL` promoted on API startup) |

| Route | Purpose |
|-------|---------|
| `/` | ML graph, forecast bars, live 2h accuracy, composition, health badge |
| `/ml-ops` | Drift snapshots, history, model version registry |
| `/users-trips` | Operational user/trip tables |

Drift scheduler: **6 h** cron when `ML_DRIFT_SCHEDULER_ENABLED=true`.

---

### 11. API layer

### 11.1 Stack

NestJS monolith · PostgreSQL · Redis · Garage S3 · optional Firebase FCM

### 11.2 Air quality strategy

| Endpoint family | Data source |
|-----------------|-------------|
| `home-bundle`, `current`, `forecast/*` | **Open-Meteo** adapters (or stub if `AIR_QUALITY_PROVIDER=stub`) |
| `predicted` | **ML-first** → Redis-cached ml-serving → **heuristic** historical average |
| `recommendations` | Rules + optional LLM/Gemini (template fallback) |

### 11.3 Key modules

| Module | Responsibility |
|--------|----------------|
| `auth` | JWT + refresh, OTP signup, password reset, cookies (web) |
| `air-quality` | Bundles, forecasts, predicted, recommendations |
| `trips` | Draft/plan/confirm/complete, OSRM driving routes |
| `location` | Nominatim geocoding, saved locations, Gemini insight tiles |
| `archive` | Journey history, carbon PDF export |
| `notifications` | In-app inbox + FCM |
| `admin` | ML proxy, drift, users/trips ops |
| `routing` | OSRM proxy |

### 11.4 ML client & cache

- `MlForecastClient` → `ML_SERVICE_URL` (default `http://localhost:8500`)
- Redis key `ml:forecast:all` — TTL default **900 s** (`ML_FORECAST_CACHE_TTL_SEC`)
- On ML failure: `source: heuristic` via historical averages

---

### 12. End-to-end user flows

### 12.1 Registration & login

```mermaid
sequenceDiagram
  participant C as Client (web/mobile)
  participant API as NestJS API
  participant SMTP as SMTP / Redis OTP

  C->>API: POST /auth/register/request-otp
  API->>SMTP: Send OTP
  C->>API: POST /auth/register/verify
  API-->>C: access + refresh (cookie or bearer)
  C->>API: GET /users/me
```

### 12.2 Home air quality (all clients)

```mermaid
sequenceDiagram
  participant C as Client
  participant API as NestJS API
  participant OM as Open-Meteo

  C->>API: GET /air-quality/home-bundle?lat&lon
  API->>OM: Current + hourly + daily AQ/weather
  API->>API: Health prefs + LLM/template insights
  API-->>C: current, hourly, daily, recommendations
```

**Note:** Home does **not** call the GCN-TransGRU student model — it uses Open-Meteo readings and API-side insight generation.

### 12.3 Predicted AQI — server path

```mermaid
sequenceDiagram
  participant C as Client
  participant API as NestJS API
  participant Redis as Redis
  participant ML as ml-serving
  participant OM as Open-Meteo

  C->>API: GET /air-quality/predicted?lat&lon
  API->>Redis: ml:forecast:all
  alt cache miss
    API->>ML: GET /forecast
    ML->>OM: 29-city window
    ML->>ML: ONNX inference
    ML-->>API: 29-city predictions
    API->>Redis: SETEX cache
  end
  API->>API: Nearest-city snap
  API-->>C: source=model, nextHour, aqi
```

### 12.4 Predicted AQI — mobile on-device path

```mermaid
sequenceDiagram
  participant App as Flutter
  participant ONNX as OnDeviceMlService
  participant OM as Open-Meteo
  participant API as NestJS API

  App->>ONNX: predict(lat, lon)
  ONNX->>OM: Fetch 29-city window
  ONNX->>ONNX: Build tensor + ONNX Runtime
  alt success
    ONNX-->>App: source=on_device
  else failure
    App->>API: GET /air-quality/predicted
    API-->>App: source=model or heuristic
  end
```

### 12.5 Trip planning with OSRM

```mermaid
sequenceDiagram
  participant C as Client
  participant API as NestJS API
  participant PG as PostgreSQL
  participant OSRM as OSRM (local)

  C->>API: POST /trips/drafts
  C->>API: GET /routing/driving (origin/dest)
  API->>OSRM: Route geometry
  API-->>C: Polyline + waypoints
  C->>API: POST /trips/:id/confirm
  API->>PG: Persist trip
```

### 12.6 Admin ML monitoring

```mermaid
sequenceDiagram
  participant Admin as Admin SPA
  participant API as NestJS API
  participant ML as ml-serving
  participant PG as PostgreSQL

  Admin->>API: GET /admin/ml/live-accuracy
  API->>ML: GET /evaluate/live-2h
  ML-->>API: MAE, R², per-city
  Note over API: Scheduler every 6h
  API->>PG: ml_drift_snapshots
```

---

### 13. Infrastructure & data stores

| Component | Role | Local default |
|-----------|------|---------------|
| **PostgreSQL** | Users, trips, locations, notifications, ML drift | `:5432` |
| **Redis** | OTP, JWT denylist, ML forecast cache, LLM cache | `:6379` |
| **Garage S3** | Avatars, carbon PDFs | `:3900` |
| **ml-serving** | ONNX inference | `:8500` |
| **API** | REST | `:3000` or `:8080` |
| **OSRM** | India driving graph (MLD) | `:5001` → container `:5000` |
| **Open-Meteo** | Live AQ + weather (external) | HTTPS |
| **Nominatim** | Geocoding (external) | HTTPS |
| **Firebase** | FCM push | Service account on API |

Start full stack: `npm run docker:up`  
Local dev (API/ML on host): see [Quick start](#quick-start-local-development)

---

### 14. Offline & resilience behavior

| Scenario | Behavior |
|----------|----------|
| ML serving down | API `predicted` → **heuristic**; Redis may serve stale cache briefly |
| Open-Meteo down | Home bundle / forecasts fail or partial; ML cannot build window |
| Mobile network loss (first load) | Error screen + Retry |
| Mobile network loss (after load) | Home may **keep last in-memory data** on silent refresh |
| On-device ML without internet | **Fails** — needs fresh Open-Meteo pull; no persisted 48h buffer |
| LLM/Gemini unavailable | Template **fallback** insights (`source: fallback`) |
| Web offline | React Query in-memory only; "Failed to load" + Retry |

There is **no full offline-first mode** or persisted AQ cache on clients today.

---

### 15. Report vs implementation — honest deltas

Use this section when cross-checking thesis claims:

| Claim (common in reports) | **Actual implementation** |
|---------------------------|---------------------------|
| TFLite ~43 KB on-device | **Not deployed** — ONNX **~1.51 MB** on mobile |
| Model powers home screen AQI | Home uses **Open-Meteo via API** (`home-bundle`); student model powers **`/predicted`** and trip-draft UX |
| Fully offline on-device inference | **No** — Open-Meteo fetch required each inference |
| Embedded ML on web | **No** — server/API only |
| Live eval on CPCB stations | Live eval uses **Open-Meteo** as reference |
| 9-city model | **29 cities** (`student-29city-v1`) |
| TFLite INT8 quantization | Pipeline exists but **fails** on LayerNormalization |

---

### 16. Reproducibility commands

```bash
# Full doc assets (charts + live eval JSON)
npm run ml:doc-assets

# Live 2h accuracy only
npm run ml:accuracy

# Offline / out-of-time training eval
cd ml/training && inv test-external

# ONNX parity gate
cd ml/training && inv parity

# E2E smoke (API + ML health)
npm run e2e:smoke
```

Generated metrics and charts are stored under **`docs/assets/model/`** and are **tracked in git** (not gitignored).

---

## Documentation

| Doc | Purpose |
|-----|---------|
| [**docs/model.md**](docs/model.md) | Model charts + offline & live metrics (with explanations) |
| [**docs/architecture.md**](docs/architecture.md) | System design — ML, serving, API, clients |
| [**docs/api-reference.md**](docs/api-reference.md) | REST + ML serving endpoints |
| [**docs/ui-guide.md**](docs/ui-guide.md) | Web, mobile, admin screens & flows |
| [**docs/README.md**](docs/README.md) | Documentation index |
| [docs/environment.md](docs/environment.md) | Environment variables |
| [docs/security-and-pending.md](docs/security-and-pending.md) | Security audit + deploy checklist |
| [services/api/docs/openapi.yaml](services/api/docs/openapi.yaml) | OpenAPI 3 spec |
| [services/api/README.md](services/api/README.md) · [services/ml-serving/README.md](services/ml-serving/README.md) | Backend services |
| [apps/web/README.md](apps/web/README.md) · [apps/mobile/README.md](apps/mobile/README.md) · [apps/admin/README.md](apps/admin/README.md) | Client apps |
| [ml/training/README.md](ml/training/README.md) | Training pipeline |

Legacy notes: docs/development/ (gitignored).

## Architecture overview

```mermaid
flowchart LR
  subgraph clients [Clients]
    Mobile[apps/mobile]
    Web[apps/web]
    Admin[apps/admin]
  end
  subgraph services [Services]
    API[services/api]
    ML[services/ml-serving]
  end
  subgraph data [Data]
    PG[(Postgres)]
    Redis[(Redis)]
    Garage[Garage S3]
  end
  Mobile -->|API + on-device ONNX| API
  Web --> API
  Admin --> API
  API --> PG
  API --> Redis
  API --> Garage
  API --> ML
  ML --> OpenMeteo[Open-Meteo]
```

## Security notes

- Set strong `JWT_SECRET` / `JWT_REFRESH_SECRET` before production.
- Set `ML_API_KEY` on ml-serving and `ML_SERVICE_API_KEY` on the API.
- Do not commit `.env` or `infrastructure/docker/garage.toml`.
- See [docs/security-and-pending.md](docs/security-and-pending.md).

## License

Private / thesis project.
