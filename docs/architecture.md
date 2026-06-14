# Breathe — System Architecture

End-to-end architecture for the Breathe air-quality intelligence platform: data → training → ONNX → serving → API → clients.

---

## 1. Overview

Breathe forecasts **PM2.5, PM10, and NO2** across **29 Indian cities** using a **GCN-TransGRU** neural model. A large **teacher** is distilled into a compact **student** for server and on-device inference.

```mermaid
flowchart TB
  subgraph data [Data layer]
    CPCB[CPCB / vayu-raw CSVs]
    OpenMeteo[Open-Meteo live API]
  end

  subgraph ml_train [ml/training]
    Preprocess[Preprocess + graph]
    Teacher[Teacher GCN-TransGRU]
    KD[Knowledge distillation]
    Student[Student GCN-TransGRU]
    ONNX[ONNX export + parity]
    CPCB --> Preprocess --> Teacher --> KD --> Student --> ONNX
  end

  subgraph ml_serve [services/ml-serving]
    ORT[ONNX Runtime]
    Forecast[/forecast /infer /graph]
    ONNX --> ORT --> Forecast
    OpenMeteo --> Forecast
  end

  subgraph api [services/api]
    Nest[NestJS API]
    PG[(PostgreSQL)]
    Redis[(Redis)]
    Garage[Garage S3]
    Nest --> PG
    Nest --> Redis
    Nest --> Garage
    Nest --> ORT
  end

  subgraph clients [apps/]
    Web[web SPA]
    Mobile[mobile Flutter]
    Admin[admin dashboard]
  end

  Web --> Nest
  Mobile --> Nest
  Mobile -->|on-device ONNX| Student
  Admin --> Nest
  OpenMeteo --> Nest
```

---

## 2. ML model — GCN-TransGRU

### 2.1 Architecture

Each timestep applies a **Graph Convolutional Network (GCN)** over a city graph, then per-city **Transformer + bidirectional GRU**, then a linear **forecast head**.

```
INPUT  (B, C, W, F)     batch × 29 cities × 48 hours × 14 features
  │
  ▼
PER-TIMESTEP GCN        spatial mixing on haversine + k-NN graph
  │
  ▼
TRANSFORMER + BiGRU     temporal encoding per city
  │
  ▼
FORECAST HEAD           → (B, C, 3)  PM2.5, PM10, NO2
```

Implementation: `ml/training/src/models/gcn_transgru.py`

### 2.2 Input features (F = 14)

| Index | Feature | Source |
|-------|---------|--------|
| 0–2 | PM2.5, PM10, NO2 | Sensors / Open-Meteo |
| 3–5 | SO2, CO, O3 | Open-Meteo |
| 6–7 | temperature, humidity | Open-Meteo |
| 8–13 | hour_sin/cos, dow_sin/cos, month_sin/cos | Derived |

**Window size W = 48** (two diurnal cycles). **Normalization:** per-city MinMax on training data only (`scalers.json` in serving artifacts).

### 2.3 Spatial graph (29 cities)

| Parameter | Value |
|-----------|-------|
| Cities | 29 (see `config.yaml` / `model_metadata.json`) |
| Edge rule | Haversine distance ≤ **1500 km** |
| k-NN | **3** neighbors per city |
| Self-loops | Yes |
| Adjacency | Symmetric normalized Â = D⁻½ A D⁻½ (baked into ONNX for serving) |

### 2.4 Teacher hyperparameters

From `ml/training/config.yaml`:

| Component | Setting |
|-----------|---------|
| GCN hidden / out | 192 / 96, 2 layers, dropout 0.2 |
| Transformer d_model | 192, 8 heads, 4 layers, FFN 768, dropout 0.15 |
| GRU | hidden 320, 2 layers, dropout 0.2 |
| Output | 3 pollutants, 1 forecast step |
| Training | batch 96, lr 1e-3, cosine schedule, 100 epochs, AMP bf16 |
| Early stop | patience 15 |

### 2.5 Student hyperparameters (deployed model)

| Component | Setting |
|-----------|---------|
| GCN hidden / out | 32 / 32, 2 layers |
| Transformer | d_model 64, 4 heads, 2 layers, FFN 192 |
| GRU | hidden 96, 2 layers |
| KD | T=2.0, α=β=0.5, rep_weight=0.3, 120 epochs, lr 3e-4 |

**Deployed version:** `student-29city-v1` (`services/ml-serving/artifacts/model_metadata.json`)

### 2.6 Training pipeline

| Step | Command / path |
|------|----------------|
| Install | `cd ml/training && pip install -r requirements.txt` |
| Dataset | 29-city vayu-raw, 2022-08 → 2024-12-31 train window |
| Train teacher | `inv train-teacher` |
| Distill student | `inv train-student` |
| Out-of-time eval | `inv test-external` (2025 holdout) |
| Export ONNX | `inv export-serving` → `services/ml-serving/artifacts/` |
| Parity gate | `inv parity` (ONNX vs PyTorch) |

Config: `ml/training/config.yaml`  
Orchestration: `ml/training/tasks.py` (Invoke)

### 2.7 Artifacts (serving contract)

| File | Role |
|------|------|
| `student_air_quality.onnx` | Student model; adjacency baked in |
| `scalers.json` | Per-city MinMax min/max per feature |
| `model_metadata.json` | I/O shapes, city order, feature names, version |

**ONNX I/O:**

- Input: `(1, 29, 48, 14)` float32, normalized
- Output: `(1, 29, 3)` float32, normalized pollutants

---

## 3. ML serving (`services/ml-serving`)

FastAPI + ONNX Runtime microservice.

### 3.1 Endpoints

| Method | Path | Auth | Description |
|--------|------|------|-------------|
| GET | `/healthz`, `/readyz`, `/` | No | Model metadata + liveness |
| POST | `/infer` | Optional `X-API-Key` | Raw tensor → tensor (low-level) |
| GET | `/forecast` | Optional | Fetches Open-Meteo, runs model, returns physical units + US AQI |
| GET | `/forecast?lat=&lon=` | Optional | Nearest-city forecast |
| GET | `/graph` | Optional | City graph JSON for admin viz |
| GET | `/evaluate/live-2h` | Optional | Live accuracy vs Open-Meteo (2h lag) |

### 3.2 Live forecast flow

1. `build_window()` fetches Open-Meteo air + weather for all 29 cities.
2. Builds 48-hour tensor; applies per-city MinMax from `scalers.json`.
3. ONNX inference → denormalize → PM2.5/PM10/NO2 + US AQI.

### 3.3 Security

Set `ML_API_KEY` on ml-serving and `ML_SERVICE_API_KEY` on the API. Enable `ML_REQUIRE_AUTH=true` in production.

---

## 4. API layer (`services/api`)

NestJS monolith — auth, air quality, trips, archive, notifications, admin ML proxy.

### 4.1 Prediction strategy

1. **Model-first:** `MlForecastClient` calls ml-serving when `ML_SERVICE_URL` is set.
2. **Heuristic fallback:** historical averages when ML is unavailable.
3. **On-device (mobile):** bundled ONNX + Open-Meteo via `OnDeviceMlService` (optional, default on).

### 4.2 Key modules

| Module | Responsibility |
|--------|----------------|
| `auth` | JWT + refresh, OTP signup, password reset, HttpOnly cookies (web/admin) |
| `air-quality` | Home bundle, current, forecast, predicted, recommendations, composition |
| `trips` | Draft/plan/confirm/complete, OSRM driving routes |
| `location` | Geocoding, saved locations, Gemini insight tiles |
| `archive` | Journey history, carbon PDF export |
| `notifications` | In-app inbox + FCM push via Firebase Admin |
| `admin` | ML graph/forecast/drift, users/trips listing |
| `routing` | OSRM proxy for trip maps |

### 4.3 Data stores

| Store | Use |
|-------|-----|
| PostgreSQL | Users, trips, locations, notifications, ML drift snapshots |
| Redis | OTP pending state, JWT denylist, refresh reuse detection, LLM cache |
| Garage S3 | Avatars, carbon report PDFs |

### 4.4 Phase 3 — ML monitoring

- **Drift snapshots:** live 2h accuracy persisted to `ml_drift_snapshots`
- **Scheduler:** 6h cron when `ML_DRIFT_SCHEDULER_ENABLED=true`
- **Model versions:** `ml_model_versions` registry
- **Retrain script:** `infrastructure/scripts/ml-retrain-pipeline.mjs`

---

## 5. Clients

| App | Stack | Auth | ML access |
|-----|-------|------|-----------|
| **web** | React + Vite | HttpOnly cookies | Via API only |
| **mobile** | Flutter | Bearer JWT in secure storage | API + on-device ONNX |
| **admin** | React + Vite | HttpOnly cookies + admin role | API proxies ml-serving |

See [ui-guide.md](./ui-guide.md) for screens and flows.

---

## 6. Infrastructure

| Component | Role |
|-----------|------|
| `docker-compose.yml` | Postgres, Redis, Garage, ml-serving, API |
| `docker-compose.dev.yml` | Publishes localhost ports |
| OSRM (`--profile osrm`) | India driving routes for trip planning |
| Firebase | FCM push (service account on API) |

OSRM requires full MLD graph: extract → partition → customize. See `npm run docker:osrm-build`.

---

## 7. Related docs

- [**model.md**](./model.md) — architecture diagrams, offline & **live Open-Meteo evaluation**, forecast snapshots
- [api-reference.md](./api-reference.md) — REST + ML serving API detail
- [ui-guide.md](./ui-guide.md) — Web, mobile, admin UI
- [environment.md](./environment.md) — Environment variables
- [security-and-pending.md](./security-and-pending.md) — Deploy checklist
- [ml/training/README.md](../ml/training/README.md) — Training pipeline quick start
