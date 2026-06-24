# Breathe — Full Project Implementation Documentation

> Air Quality Prediction & Travel Wellness platform.
> This document is a complete, implementation-accurate inventory of everything that currently exists in the repository. It is intended for **report comparison / gap analysis** — to verify nothing in the project report is missing and to flag anything that is partial, stubbed, or not yet wired.

**Generated:** Jun 11, 2026
**Repository root:** `d:\Breathe`

---

## Table of Contents

1. [System Overview](#1-system-overview)
2. [Repository Layout](#2-repository-layout)
3. [High-Level Architecture](#3-high-level-architecture)
4. [Backend — NestJS API](#4-backend--nestjs-api)
5. [Mobile App — Flutter](#5-mobile-app--flutter)
6. [ML Model — GCN-TRANSGRU (Teacher/Student)](#6-ml-model--gcn-transgru-teacherstudent)
7. [Data Model (Database)](#7-data-model-database)
8. [Complete API Endpoint Catalog](#8-complete-api-endpoint-catalog)
9. [Infrastructure & Deployment](#9-infrastructure--deployment)
10. [Configuration / Environment Variables](#10-configuration--environment-variables)
11. [Feature Inventory Matrix](#11-feature-inventory-matrix)
12. [Known Gaps, Stubs & Partial Implementations](#12-known-gaps-stubs--partial-implementations)

---

## 1. System Overview

**Breathe** is a three-part system:

| Component | Stack | Location | Purpose |
|---|---|---|---|
| **Backend API** | NestJS 10 (TypeScript), PostgreSQL, Redis, S3/Garage | `backend/` | Modular-monolith REST API serving the mobile app |
| **Mobile App** | Flutter (Dart, SDK ^3.11), Material 3 | `mobile_app/` | Cross-platform (Android/iOS) consumer client |
| **ML Model** | Python / PyTorch, ONNX, TFLite | `model/Teacher Student Training/` | Multi-city air-quality forecasting (GCN-TRANSGRU + knowledge distillation) |

**Core product capabilities**
- Email + OTP authentication, JWT sessions
- Real-time current air quality (AQI), hourly/daily forecasts, historical trends
- Personalized health recommendations driven by user health preferences + optional LLM ("Aura" insights)
- Saved locations with per-location AQI, insight tiles, and 24h forecast
- Trip planning with AQI-optimized driving routes (OSRM + per-route AQI scoring)
- Journey archive (completed trips), eco-grade, carbon report export
- On-device/edge-targeted forecasting model (compressed student via distillation)

---

## 2. Repository Layout

```
d:\Breathe
├── backend/                      # NestJS REST API (modular monolith)
│   ├── src/
│   │   ├── main.ts               # Bootstrap (prefix, validation, CORS)
│   │   ├── app.module.ts         # Root module, TypeORM, global JWT guard
│   │   ├── modules/              # Domain modules (10)
│   │   └── shared/               # Adapters, entities, guards, redis, mail, storage, insights
│   ├── docker/                   # garage.toml, osrm-data
│   ├── docs/                     # API.md, openapi.yaml, v1_home.md, profile_v1.md
│   ├── scripts/                  # docker-up, setup-garage, start
│   ├── docker-compose.yml        # Postgres + Redis + Garage + (OSRM profile)
│   └── package.json
│
├── mobile_app/                   # Flutter client
│   ├── lib/
│   │   ├── main.dart             # Entry, DI bootstrap, auth-gated routing
│   │   ├── core/                 # di, network, storage, theme, location, permissions, refresh, widgets, utils
│   │   ├── data/                 # models + repositories
│   │   └── features/             # auth, home, main, profile, trips
│   ├── android/ ios/             # Platform projects
│   ├── docs/                     # API integration guides, openapi.yaml
│   └── pubspec.yaml
│
└── model/Teacher Student Training/
    ├── main.py                   # Full training pipeline orchestrator
    ├── predict.py                # Inference CLI
    ├── tasks.py                  # Invoke tasks (setup/data/train/test/export)
    ├── config.yaml               # Hyperparameters
    ├── src/                      # data, models, training, export, utils
    ├── scripts/                  # download_data, test_model, export_only, etc.
    ├── checkpoints/              # teacher_best.pt, student_best.pt
    ├── exports/                  # student_air_quality.onnx, tf_savedmodel
    ├── data/                     # raw/ (9 city CSVs), cache/
    ├── logs/                     # TensorBoard events, eval_reports (PDF/PNG)
    └── docs/                     # MODEL_ARCHITECTURE_AND_FLOW.md, IMPROVEMENT_PLAN.md
```

---

## 3. High-Level Architecture

```mermaid
flowchart LR
    subgraph Mobile [Flutter Mobile App]
        UI[Feature Screens]
        Repos[Repositories]
        Dio[Dio ApiClient + interceptors]
        UI --> Repos --> Dio
    end

    subgraph API [NestJS Backend v1]
        Ctrl[Controllers]
        Svc[Services]
        Ad[Adapters]
        Ctrl --> Svc --> Ad
    end

    subgraph Infra [Infrastructure]
        PG[(PostgreSQL)]
        RD[(Redis)]
        GR[(Garage S3)]
    end

    subgraph Ext [External Providers]
        OM[Open-Meteo AQ + Weather]
        NM[Nominatim / Google Places]
        OS[OSRM routing]
        LLM[OpenAI / Gemini]
    end

    Dio -->|HTTPS Bearer JWT| Ctrl
    Svc --> PG
    Svc --> RD
    Svc --> GR
    Ad --> OM
    Ad --> NM
    Svc --> OS
    Svc --> LLM

    subgraph ML [ML Model offline]
        Train[GCN-TRANSGRU train + KD]
        ONNX[student.onnx / tflite]
        Train --> ONNX
    end
    ONNX -.->|future on-device / server inference| API
```

- **Backend** = modular monolith (single deployable, domain modules). Not microservices.
- **Auth** = JWT Bearer (access + refresh). Global guard; routes opt out via `@Public()`.
- **Adapters pattern** decouples geocoding / air-quality / weather providers (stub vs real).
- **ML model** is currently an **offline training & export pipeline**; its ONNX/TFLite artifacts are produced but **not yet wired into the live backend** (backend uses Open-Meteo for AQ data). See gaps section.

---

## 4. Backend — NestJS API

**Stack:** NestJS 10, TypeORM 0.3 (PostgreSQL), Passport-JWT, ioredis, nodemailer, AWS SDK v3 (S3/Garage), undici.
**Global prefix:** `/v1` (`API_PREFIX`). **Default port:** `3000`.

### 4.1 Bootstrap & Global Config (`main.ts`, `app.module.ts`)

| Setting | Value |
|---|---|
| Global prefix | `process.env.API_PREFIX` (default `v1`) |
| Validation | `ValidationPipe` — `whitelist: true`, `transform: true`, implicit conversion on |
| CORS | `enableCors()` (permissive default) |
| Global guard | `JwtAuthGuard` via `APP_GUARD` (all routes protected unless `@Public()`) |
| Middleware | `ClientContextMiddleware` on all routes (`*`) |
| TypeORM | `DATABASE_URL` (preferred) or discrete `DB_*`; `autoLoadEntities: true`; `synchronize` ON when `NODE_ENV !== production`; SSL when `DB_SSL=true` |
| Global modules | `ConfigModule` (global), `StorageModule`, `RedisModule`, `MailModule`, `InsightsModule` |
| Feature modules | Auth, User, Location, AirQuality, Trips, Routing, Archive, Content, Config, Notifications |

### 4.2 Domain Modules (10)

| Module | Endpoints | Responsibility |
|---|---|---|
| **auth** | 5 | Login, email-OTP signup (request + verify), refresh, logout |
| **user** | 8 | Profile, avatar upload, health preferences, notification settings, push token |
| **location** | 9 | Current location, place search/details, saved-locations CRUD, set-primary |
| **air-quality** | 11 | Home bundle, current, hourly/daily forecast, historical, predicted, recommendations, regional comparison, peaks, composition |
| **trips** | 9 | List upcoming/draft, create, draft, update, confirm, complete, delete, driving route |
| **routing** | 1 | OSRM driving route |
| **archive** | 5 | Summary, journeys list/detail, preservation, carbon report export |
| **config** | 1 | App config (public, static) |
| **content** | 1 | Help & support links |
| **notifications** | 1 | Notification inbox |

**Total: 51 endpoints** (6 public: 5 auth + `GET /v1/config`).

### 4.3 Authentication & Authorization

- **Access token**: `JWT_SECRET`, expiry `JWT_EXPIRES_IN` (default 3600s), payload `{ sub, email }`.
- **Refresh token**: `JWT_REFRESH_SECRET` (falls back to `JWT_SECRET`), expiry `JWT_REFRESH_EXPIRES_IN` (default 604800s / 7 days), payload `{ sub, email, jti }`.
- **JWT strategy** (`jwt.strategy.ts`): extracts Bearer, validates payload, loads `User` by `sub`.
- **Refresh is stateless** — verifies refresh JWT, reloads user, issues new pair. *No server-side refresh-token storage or revocation* (the `users.refreshTokenHash` column exists but is unused). **Logout** returns a success message only (no token invalidation).
- **OTP signup flow**:
  1. `POST /auth/register/request-otp` → checks email free, generates 6-digit OTP, bcrypt-hashes OTP (cost 8) and password (cost 10), stores pending JSON in Redis `breathe:register:{email}` (TTL 600s), emails OTP.
  2. `POST /auth/register/verify` → reads pending, verifies OTP, creates user (`emailVerified: true`), deletes Redis key, returns tokens + user.

### 4.4 Air Quality Service — key logic

- **Location resolution**: `lat`+`lon` OR `placeId` (via geocoding `getPlaceDetails`); otherwise `400`.
- **`getHomeBundle`**: single aggregated payload — current + hourly + daily + recommendations + `forecastExtras` (regional comparison + peaks), built with `Promise.allSettled`, one LLM pass.
- **`getCurrent`**: parallel air + weather; merges weather into metrics; LLM/Aura insight enrichment honoring `auraInsightEnabled`.
- **`getPredicted`**: synthetic projection derived from historical average (**not** the ML model — a heuristic).
- **`getRegionalComparison`**: reference point + 3 bearings (38°/152°/274°) within radius; haversine filter; reverse-geocoded peer labels.
- **`getPeaks`**: morning rush (6–9), midday (11–15), evening rush (17–20) bands from hourly forecast; `relativeIntensity = avg/maxAqi`.
- **`buildRecommendations`**: word-capped copy (env limits); asthma/pollen/UV extras gated by user prefs + AQI thresholds.

### 4.5 Adapters (provider abstraction) — `src/shared/adapters`

| Token | Env switch | Implementations | External API |
|---|---|---|---|
| `GEOCODING` | `GEOCODING_PROVIDER` | `GeocodingStubAdapter`, `GeocodingNominatimAdapter` (+ optional Google Places details) | Nominatim `/search` `/reverse` `/lookup`; Google Place Details |
| `AIR_QUALITY` | `AIR_QUALITY_PROVIDER` | `AirQualityStubAdapter`, `OpenMeteoAirQualityAdapter` | Open-Meteo Air Quality API (pm2.5/pm10/O₃/NO₂/SO₂/CO/CO₂) |
| `WEATHER` | `WEATHER_PROVIDER` | `WeatherStubAdapter`, `OpenMeteoWeatherAdapter` | Open-Meteo Forecast API (temp/humidity/wind) |

- Nominatim results cached in Postgres `coordinate_place_lookup` (not Redis).
- AQI level buckets (both AQ adapters): ≤50 Good, ≤100 Moderate, ≤150 USG, ≤200 Unhealthy, ≤300 Very Unhealthy, else Hazardous.

### 4.6 Routing & AQI scoring — `src/modules/routing`

- **`OsrmClient`**: requires `OSRM_BASE_URL` (else `503`). Calls `/route/v1/driving/{coords}?overview=simplified&geometries=geojson&alternatives=…`.
- **`RouteAqiScoringService`**: samples the route polyline (up to `ROUTE_AQI_MAX_SAMPLES`, default 20), fetches AQI per sample, ranks by `low_aqi` (mean AQI) or `fastest` (duration), annotates each route with `aqiAlongRoute { meanAqi, maxAqi, sampleCount }`, `recommended`, `rank`. Consumed by Trips driving-route endpoint.

### 4.7 Shared services — `src/shared`

| Area | Detail |
|---|---|
| **Redis** | `REDIS_URL`/`REDIS_HOST`. Caches: signup OTP (`breathe:register:*`, 600s), LLM AQ insights (`breathe:llm:aq:v2:*`), Gemini saved-location tiles (`breathe:gemini:tiles:v2:*`). Cache revalidated when AQI/pollutant metrics drift beyond env deltas. |
| **Mail** | Nodemailer SMTP; `sendOtpEmail` (HTML + text template). Dev: logs OTP if SMTP unset; prod: throws if unconfigured. |
| **Storage** | Garage/S3 (AWS SDK v3). Avatars `avatars/{userId}.{ext}`, carbon reports `reports/{userId}-carbon-report.pdf`. Returns presigned URLs (3600s); rewrites localhost via `PUBLIC_MEDIA_BASE_URL`. |
| **Insights (LLM)** | `enrichAirQualityContext`: OpenAI-compatible chat completions (`LLM_API_KEY`) → `{ summary, tips }`; rule-based fallback. `savedLocationInsightTiles`: Google Gemini (`GEMINI_API_KEY`) → 2 tiles; static fallback. Both gated by `auraInsightEnabled` and Redis-cached. |
| **Middleware** | `ClientContextMiddleware`: reads `X-Client-Latitude/Longitude/Location-Label/Accuracy/Source` headers into `req.clientContext` (logged; not yet consumed by services). |
| **Decorators/Guards** | `@Public()`, `@CurrentUser()`, `JwtAuthGuard`. |
| **Utils** | `coordKeys(lat, lon)` rounds to 5 decimals (~1.1m) for dedup + lookup cache keys. |

---

## 5. Mobile App — Flutter

**Stack:** Flutter (Dart SDK ^3.11), Material 3, `dio`, `get_it`, `shared_preferences`, `geolocator`, `permission_handler`, `flutter_osm_plugin`, `flutter_map` + `latlong2`, `image_picker`, `google_fonts`, `flutter_dotenv`.

**Layering:** Presentation (feature screens) → Repositories → `ApiClient` (Dio) → Backend `/v1`.

### 5.1 App entry & core

- **`main.dart`**: loads `.env`, runs `setupInjection`, edge-to-edge system UI, routes to `MainShell` (if logged in) or `LoginScreen`. Named routes `/home`, `/register`. Global `breatheNavigatorKey` used to force `LoginScreen` on dead session.
- **DI (`core/di/injection.dart`)** via `get_it`: `TokenStorage`, `ClientGeoContext`, `TokenRefreshService`, `ActiveTabRefreshBus`, `ApiClient`, and 6 repositories (Auth, AirQuality, Location, User, Trips, Archive).
- **Network (`core/network`)**:
  - `ApiClient` (Dio) interceptors: (1) inject client geo headers, (2) Bearer auth, (3) 401 → single refresh + retry → else `onSessionExpired`, (4) optional debug logging (redacts auth).
  - `api_config.dart`: `API_BASE_URL` (default `https://api.breathe.app/v1`), background refresh interval (default 300s), home-bundle timeout (60s), emulator/LAN localhost rewrite for media URLs.
  - `token_refresh_service.dart`: separate Dio, coalesces concurrent refreshes, clears storage on failure.
- **Storage (`core/storage/token_storage.dart`)**: SharedPreferences keys for access/refresh tokens, expiry, cached user JSON.
- **Location (`core/location`)**: `ClientGeoContext` (ChangeNotifier holding lat/lon/accuracy/label/source; GPS via geolocator; backend label sync); `SessionLocationBootstrap` (once-per-session permission + GPS).
- **Permissions (`core/permissions`)**: location when-in-use at startup; photos on demand (avatar).
- **Refresh (`core/refresh`)**: `ActiveTabRefreshBus` — per-tab tick notifiers pulsed by `MainShell` timer.
- **Theme (`core/theme`)**: Material 3 light, Manrope/Inter via google_fonts, green primary `#1C6D25`.
- **Widgets/Utils**: `AppTopNav` (location pin + label + notifications icon), `SafeNetworkImage` (robust image loader with decode fallback), responsive helpers, avatar URL normalization.

### 5.2 Data layer

**Models (`data/models`)** — 23 model files including: `auth_response`, `register_otp_sent`, `user_brief`, `health_preferences`, `notification_settings`, `current_location`, `place_search_result`, `saved_location_item`, `air_quality_*` (current, hourly, daily, peaks, regional_comparison, recommendations, params), `home_air_data`, `trip_list_models`, `trip_detail_model`, `driving_route_model`, `archive_models`.

**Repositories (`data/repositories`)** map 1:1 to backend endpoints:

| Repository | Calls |
|---|---|
| `AuthRepository` | login, request/verify register OTP, logout, isLoggedIn |
| `AirQualityRepository` | current, hourly, daily, regional comparison, peaks, recommendations, home-bundle, forecast-extras |
| `LocationRepository` | current, list/detail saved, search, place details, add/update/delete saved, set-primary |
| `UserRepository` | getMe, patch profile, upload avatar, health prefs (get/patch), notifications (get/patch) |
| `TripsRepository` | list upcoming/drafts, get trip, driving route, complete, create, create draft |
| `ArchiveRepository` | summary, journeys list, journey detail |

### 5.3 Features / Screens

Three bottom tabs in `MainShell` (IndexedStack + nested navigators): **HOME**, **TRIPS**, **PROFILE** (Profile tab renders `ArchiveScreen` = profile + archive combined).

| Feature | Screens |
|---|---|
| **auth** | `login_screen`, `register_screen` (2-step OTP) |
| **home** | `home_screen` (AQI gauge, key metrics, 24h outlook, health recs — loads `/air-quality/home-bundle`), `air_quality_metrics_detail_screen` (pollutant breakdown), `forecast_insights_screen` (trends 24h/7d, peaks, regional, health guidance) |
| **main** | `main_shell` (tabs, nested navigators, periodic refresh bus, frosted bottom nav) |
| **profile** | `archive_screen` (profile hub + archive), `health_preferences_screen`, `saved_locations_screen`, `add_new_location_screen`, `map_picker_screen` (OSM), `location_details_edit_screen`, `trip_log_details_screen`; widgets: `profile_header_section`, `profile_menu_cards`, `profile_logout_card`, `profile_footer`, `saved_location_map_card` |
| **trips** | `trips_screen` (upcoming/drafts tabs), `plan_ahead_screen` (create trip/draft, search + map pick, transport, AQI optimize toggle), `trip_details_screen` (detail + driving route map via flutter_map + complete), `edit_trip_draft_screen` (**UI-only, no API**) |

### 5.4 Notable mobile behaviors

- Client geo (`X-Client-*`) headers attached to every request.
- Home performance optimized via single `home-bundle` aggregation endpoint.
- Periodic background refresh per active tab (default 5 min); some screens additionally poll.
- Avatar upload: gallery pick → multipart `POST /users/me/avatar`; URL normalization for emulator/LAN.
- Driving route map drawn only when OSRM geometry is "trustworthy", else hero image fallback.

---

## 6. ML Model — GCN-TRANSGRU (Teacher/Student)

**Location:** `model/Teacher Student Training/`. **Stack:** Python, PyTorch (CUDA cu128), ONNX, onnx2tf/TFLite, scikit-learn, pandas, matplotlib/seaborn, TensorBoard, Invoke (`tasks.py`).

### 6.1 Purpose

Forecast **next-hour** concentrations of **PM2.5, PM10, NO₂** simultaneously across **9 Indian cities** (Delhi, Mumbai, Bangalore, Chennai, Kolkata, Hyderabad, Pune, Ahmedabad, Thiruvananthapuram), then compress a large **teacher** into a compact **student** via knowledge distillation for edge/mobile deployment.

### 6.2 Pipeline (`main.py`)

```
load config → preprocess CSVs → build spatial graph → dataloaders
→ train teacher → eval teacher → KD student → eval student
→ export ONNX (→ TFLite optional) → visualisations
```

### 6.3 Data pipeline (`src/data`)

- **Input:** one CSV per city in `data/raw/` with `datetime`, `PM2.5`, `PM10`, `NO2`, `SO2`, `CO`, `O3`, `temperature`, `humidity`. Missing city → synthetic fallback.
- **Steps:** resample 1h + short-gap fill → time slice → rolling Z-score outlier removal (168h window, 3.5σ) → interpolate ≤6h, clip negatives → 6 cyclical temporal features → cross-city alignment → per-city MinMax (fit on train only) → sliding windows (W=48) → chronological 70/15/15 split → pickle cache (`data/cache/preprocessed_<hash>.pkl`).
- **Tensors:** `X (B, C=9, W=48, F=14)`, `y (B, C=9, P=3)`. 14 features = 8 sensor + 6 temporal (hour/dow/month sin·cos).

### 6.4 Spatial graph (`graph_builder.py`)

9 city nodes; edges via haversine ≤ `distance_threshold_km` (1500) with k-NN fallback (top 3) + self-loops; Gaussian-kernel edge weights; normalized adjacency D̂^-½ Â D̂^-½, fixed across batch/inference.

### 6.5 Model architecture (`gcn_transgru.py`)

- **GCN encoder** (dense batched adjacency, no torch_geometric): per-timestep spatial mixing → node embeddings.
- **TRANSGRU block** per city: linear projection + sinusoidal positional encoding → Transformer encoder (norm_first) → BiGRU; output `2 × gru_hidden`.
- **Forecast head**: Linear→GELU→Dropout→Linear → `(B, C, 3)`.
- Forward returns `(logits, hidden_rep)`.

| Component | Teacher | Student |
|---|---|---|
| GCN hidden/out | 128 / 64 | 32 / 32 |
| Transformer d_model / layers / heads | 128 / 3 / 8 | 64 / 2 / 4 |
| GRU hidden / layers | 256 / 2 | 96 / 2 |
| Params | ~1.8M+ | ~466K (~4× smaller) |

Student adds `kd_proj` to align hidden size with teacher for representation distillation.

### 6.6 Knowledge distillation (`kd_loss.py`, `train_student.py`)

Regression KD (MSE-based, not classification softmax):
```
L_total = β·MSE(student, gt) + α·[(1-ρ)·MSE(student_logits, teacher_logits) + ρ·MSE(student_hidden_proj, teacher_hidden)]
```
Config defaults: `alpha=0.5`, `beta=0.5`, `rep_weight ρ=0.3`, `kd_epochs=120`, `kd_lr=3e-4`. Teacher frozen during KD. (`temperature=2.0` kept for API only.)

### 6.7 Training, evaluation, export

- **Teacher:** WeightedHuberLoss (inverse-std per-target weights), Adam + weight decay, warmup→cosine LR, grad clip 1.0, early stop patience 15, best `checkpoints/teacher_best.pt`, TensorBoard `logs/teacher/`.
- **Evaluation (`scripts/test_model.py`, `inv test`):** test split only; R²/MAE/RMSE/MAPE per pollutant; PDF + PNG reports in `logs/eval_reports/` (parity, residuals, **PM2.5 Indian-NAQI confusion matrix**); quality gates R² ≥ 0.50, MAE ≤ 0.20 (normalized). `inv test-external` evaluates post-2020 slice for drift.
- **Typical test R² ≈ 0.94** (normalized) for teacher and student.
- **Export (`tflite_exporter.py`, `export_only.py`):** Student → ONNX (opset-17, input `(1,9,48,14)`, output `(1,9,3)`) → TF SavedModel → TFLite INT8 PTQ (optional). **ONNX is the reliable path**; TFLite conversion can fail on GRU/LayerNorm ops. Artifacts present: `exports/student_air_quality.onnx`, `exports/tf_savedmodel/`.
- **Inference (`predict.py`):** modes `--mode test`, CSV per city, or manual entry; needs 48 consecutive hours + training scalers + all 9 cities for best results.

### 6.8 Operational (Invoke `tasks.py`)

`inv setup | data | train | test | test-teacher | test-student | test-external | export [--onnx-only] | predict | params | tensorboard | clean`.

---

## 7. Data Model (Database)

PostgreSQL via TypeORM. `synchronize` auto-creates schema in non-production.

```mermaid
erDiagram
    users ||--o{ saved_locations : has
    users ||--o{ trips : has
    users ||--o{ notifications : has
    users ||--|| user_health_preferences : has
    users ||--|| user_notification_settings : has

    users {
        uuid id PK
        string email UK
        string passwordHash
        string displayName
        string avatarUrl
        json badges
        bool emailVerified
        string refreshTokenHash
        timestamp createdAt
    }
    trips {
        uuid id PK
        uuid userId FK
        string tripName
        string destination
        string status
        string transportMode
        bool aqiOptimizationEnabled
        timestamp completedAt
        int completedSnapshotAqi
    }
    saved_locations {
        uuid id PK
        uuid userId FK
        string title
        string address
        string label
        string icon
        float lat
        float lon
        bool isPrimary
    }
    coordinate_place_lookup {
        uuid id PK
        double latKey
        double lonKey
        string displayName
    }
    notifications {
        uuid id PK
        uuid userId FK
        string type
        string title
        text body
        bool read
    }
    user_health_preferences {
        uuid userId PK
        bool pollen
        bool asthmaFriendly
        bool uv
        bool pm25
        bool auraInsightEnabled
    }
    user_notification_settings {
        uuid userId PK
        bool enabled
        bool criticalAqiAlerts
        string pushToken
        string platform
    }
```

**Tables (7):** `users`, `trips`, `saved_locations`, `coordinate_place_lookup` (global reverse-geocode cache), `notifications`, `user_health_preferences`, `user_notification_settings`.

Key constraints: `users.email` unique; `saved_locations` unique `(userId, latKey, lonKey)` with `@BeforeInsert/Update` coord-key sync; cascade delete from `users`. `trips.status ∈ {upcoming, draft, completed}`; `transportMode ∈ {car, train, plane, air, sea, rail}`. Completed trips store AQI snapshot columns (destination + primary origin).

---

## 8. Complete API Endpoint Catalog

> Base: `/v1`. All require `Authorization: Bearer <accessToken>` except those marked **Public**.

### Auth
| Method | Path | Auth | Body |
|---|---|---|---|
| POST | `/auth/login` | Public | `{ email, password }` |
| POST | `/auth/register/request-otp` | Public | `{ email, password, displayName }` |
| POST | `/auth/register/verify` | Public | `{ email, otp(6 digits) }` |
| POST | `/auth/refresh` | Public | `{ refreshToken }` |
| POST | `/auth/logout` | JWT | — |

### User
| Method | Path | Notes |
|---|---|---|
| GET | `/users/me` | profile |
| PATCH | `/users/me` | `displayName?`, `avatarUrl?` |
| POST | `/users/me/avatar` | multipart `file` (≤5MB) |
| GET / PATCH | `/users/me/health-preferences` | pollen, asthmaFriendly, uv, pm25, auraInsightEnabled |
| GET / PATCH | `/users/me/notifications` | enabled, criticalAqiAlerts |
| POST | `/users/me/push-token` | `{ token, platform(android\|ios) }` |

### Location
| Method | Path | Notes |
|---|---|---|
| GET | `/locations/current` | `lat? lon? useDeviceLocation?` |
| GET | `/locations/search` | `q, limit?, types?` |
| GET | `/locations/places/:placeId` | place details |
| GET | `/locations/saved` | `search? label?` → + cleanestToday, activeZonesCount |
| POST | `/locations/saved` | add (AddSavedLocationDto) |
| GET | `/locations/saved/:id` | + AQI, composition, insight tiles, 24h forecast |
| PATCH | `/locations/saved/:id` | update |
| DELETE | `/locations/saved/:id` | delete |
| POST | `/locations/saved/:id/set-primary` | set primary |

### Air Quality
| Method | Path | Notes |
|---|---|---|
| GET | `/air-quality/home-bundle` | aggregated home payload |
| GET | `/air-quality/forecast-extras` | regional comparison + peaks |
| GET | `/air-quality/current` | current AQI + insights |
| GET | `/air-quality/forecast/hourly` | `hours?` (24) |
| GET | `/air-quality/forecast/daily` | `startDate? endDate?` |
| GET | `/air-quality/historical` | trends + averageAqi |
| GET | `/air-quality/predicted` | heuristic projection |
| GET | `/air-quality/recommendations` | health rec card |
| GET | `/air-quality/regional-comparison` | `radiusKm?(25) limit?(3)` |
| GET | `/air-quality/peaks` | `windowDays?(14)` |
| GET | `/air-quality/composition` | pm25, co2, humidity |

(All accept `lat`+`lon` or `placeId`.)

### Trips
| Method | Path | Notes |
|---|---|---|
| GET | `/trips` | `status=upcoming\|draft`, `limit? offset?` |
| GET | `/trips/:id` | `compareWithPrimarySaved?` |
| GET | `/trips/:id/driving-route` | OSRM + AQI scoring |
| POST | `/trips` | create (CreateTripDto) |
| POST | `/trips/drafts` | create draft |
| PATCH | `/trips/:id` | update |
| POST | `/trips/:id/confirm` | draft → upcoming |
| POST | `/trips/:id/complete` | → completed + snapshot |
| DELETE | `/trips/:id` | delete |

### Routing / Archive / Config / Content / Notifications
| Method | Path | Notes |
|---|---|---|
| GET | `/routing/driving` | `fromLat,fromLon,toLat,toLon, alternatives?` |
| GET | `/archive/summary` | distance, avg AQI, eco grade/percentile |
| GET | `/archive/journeys` | `limit?(20) offset?(0)` |
| GET | `/archive/journeys/:id` | journey detail |
| GET | `/archive/preservation` | CO₂ avoided (hardcoded) |
| POST | `/archive/export-carbon-report` | presigned PDF URL |
| GET | `/config` | **Public** app config |
| GET | `/content/help` | help links |
| GET | `/notifications` | inbox `limit? offset?` |

---

## 9. Infrastructure & Deployment

**`docker-compose.yml`** services:

| Service | Image | Ports | Role |
|---|---|---|---|
| postgres | postgres:16-alpine | 5432 | Primary DB (breathe/breathe) |
| redis | redis:7-alpine | 6379 | OTP state + LLM cache (AOF persistence) |
| garage | dxflrs/garage:v2.1.0 | 3900–3903 | S3-compatible object storage |
| garage-webui | khairul169/garage-webui | 3909 | Admin UI only (NOT S3 API) |
| osrm | osrm/osrm-backend:v5.24.0 | 5001→5000 | Self-hosted driving directions (profile `osrm`; builds graph from India Geofabrik extract) |

- **Backend Dockerfile** present; npm scripts: `start:dev`, `start:prod`, `docker:up` (`scripts/docker-up.mjs`), `docker:down`, `docker:logs`.
- **Garage setup**: `scripts/setup-garage.ps1/.sh` creates bucket + keys; presigned avatar/report URLs must use S3 port **3900** (not UI 3909).
- **OSRM**: default downloads India extract (~1.5GB+) and builds MLD graph.
- Mobile app build outputs in `mobile_app/build/`; launcher icons via `flutter_launcher_icons` (`assets/logo.png`).

---

## 10. Configuration / Environment Variables

**Backend (`.env`)** — grouped:

| Group | Keys |
|---|---|
| App | `NODE_ENV`, `PORT`, `API_PREFIX`, `TYPEORM_LOGGING` |
| JWT | `JWT_SECRET`, `JWT_EXPIRES_IN`, `JWT_REFRESH_SECRET`, `JWT_REFRESH_EXPIRES_IN` |
| DB | `DATABASE_URL` or `DB_HOST/PORT/USERNAME/PASSWORD/DATABASE`, `DB_SSL` |
| Redis | `REDIS_URL` or `REDIS_HOST/PORT` |
| Mail | `SMTP_HOST/PORT/SECURE/USER/PASS/FROM` |
| Storage | `GARAGE_ENDPOINT/REGION/BUCKET/ACCESS_KEY/SECRET_KEY/PUBLIC_URL`, `PUBLIC_MEDIA_BASE_URL` |
| Air/Weather | `AIR_QUALITY_PROVIDER`, `WEATHER_PROVIDER`, `OPEN_METEO_AIR_URL`, `OPEN_METEO_WEATHER_URL`, fetch retry/timeout |
| Geocoding | `GEOCODING_PROVIDER`, `NOMINATIM_*`, `GOOGLE_PLACES_API_KEY` |
| Routing | `OSRM_BASE_URL`, `OSRM_FETCH_TIMEOUT_MS`, `OSRM_PBF_URL`, `ROUTE_AQI_MAX_SAMPLES` |
| LLM | `LLM_API_KEY/BASE_URL/MODEL`, `REFRESH_IN`, `LLM_CACHE_TTL_SEC`, `LLM_REVALIDATE_*_DELTA`, recommendation word caps |
| Gemini | `GEMINI_API_KEY/MODEL`, `GEMINI_REVALIDATE_*_DELTA` |

**Mobile (`.env`)**: `API_BASE_URL`, `API_DEBUG_LOG`, `IS_EMULATOR`, `LAN_HOST`, `BACKGROUND_REFRESH_INTERVAL_SEC`, `HOME_BUNDLE_RECEIVE_TIMEOUT_MS`.

**Model (`config.yaml`)**: `data.*` (window_size 48, cities, ratios), `graph.*`, `teacher_model.*`, `student_model.*`, `training.*`, `knowledge_distillation.*`, `evaluation.post_training_slice_start`, `output.*`.

---

## 11. Feature Inventory Matrix

> Use this section directly against the project report to verify coverage. Status: ✅ implemented & wired · 🟡 partial/heuristic/stub · 🔴 not implemented.

| # | Feature | Backend | Mobile | Status |
|---|---|---|---|---|
| 1 | Email/password login | `/auth/login` | login_screen | ✅ |
| 2 | Email OTP registration | request-otp + verify | register_screen (2-step) | ✅ |
| 3 | JWT access + refresh tokens | issue/verify | auto-refresh interceptor | ✅ |
| 4 | Logout | endpoint (no invalidation) | logout card | 🟡 (no server-side revocation) |
| 5 | User profile | `/users/me` | profile header | ✅ |
| 6 | Avatar upload | Garage/S3 presigned | image_picker upload | ✅ |
| 7 | Health preferences | get/patch | health_preferences_screen | ✅ |
| 8 | Notification settings | get/patch | profile toggle | ✅ |
| 9 | Push token registration | endpoint | repo method present | 🟡 (no push delivery service) |
| 10 | Current location / reverse geocode | Nominatim + DB cache | ClientGeoContext | ✅ |
| 11 | Place search & details | Nominatim (+Google opt) | search UI | ✅ |
| 12 | Saved locations CRUD | full | saved_locations + edit | ✅ |
| 13 | Set primary location | endpoint | edit screen | ✅ |
| 14 | Per-location AQI + insight tiles | Gemini/static | location detail | ✅ |
| 15 | Current AQI + weather | Open-Meteo | home gauge | ✅ |
| 16 | Hourly forecast | Open-Meteo | 24h outlook | ✅ |
| 17 | Daily forecast | Open-Meteo | forecast insights | ✅ |
| 18 | Historical trends | Open-Meteo | (via insights) | ✅ |
| 19 | Predicted AQI | heuristic (avg-based) | — | 🟡 (not ML model) |
| 20 | Health recommendations | rule + LLM | home + insights | ✅ |
| 21 | LLM "Aura" insights | OpenAI-compatible | gated by pref | ✅ (needs API key) |
| 22 | Regional comparison | bearings + haversine | forecast insights | ✅ |
| 23 | Peak pollution windows | hourly bands | forecast insights | ✅ |
| 24 | Air composition | endpoint | metrics detail | ✅ |
| 25 | Home bundle aggregation | single endpoint | home_screen | ✅ |
| 26 | Trip create / draft / confirm | full | plan_ahead_screen | ✅ |
| 27 | Trip update (PATCH) | endpoint | edit_trip_draft (UI only) | 🟡 (mobile not wired to PATCH) |
| 28 | Trip detail + air timeline | full | trip_details_screen | ✅ |
| 29 | Driving route (OSRM) | OSRM client | flutter_map polyline | ✅ (needs OSRM running) |
| 30 | AQI-optimized route scoring | RouteAqiScoringService | route map | ✅ |
| 31 | Trip complete + AQI snapshot | endpoint | complete button | ✅ |
| 32 | Journey archive summary | endpoint | archive screen | ✅ |
| 33 | Journey list + detail | endpoints | trip_log_details | ✅ |
| 34 | Eco grade / preservation | computed/hardcoded | archive UI | 🟡 (preservation hardcoded) |
| 35 | Carbon report export | presigned PDF (stub content) | export button | 🟡 (export button no-op in UI) |
| 36 | Notification inbox | endpoint | top-nav icon | 🟡 (icon no-op; inbox not surfaced) |
| 37 | Help & support | endpoint | menu (stub) | 🟡 |
| 38 | App config | public endpoint | — | ✅ |
| 39 | ML forecasting model | — | — | 🟡 (trained + ONNX exported, not served) |
| 40 | On-device TFLite model | — | — | 🔴 (TFLite export unreliable) |

---

## 12. Known Gaps, Stubs & Partial Implementations

These are the items most likely to differ from a written report — review explicitly:

1. **ML model not integrated with live API.** The GCN-TRANSGRU teacher/student is fully trained and exported to ONNX, but the backend serves air-quality from **Open-Meteo**, not the model. `GET /air-quality/predicted` is a **heuristic** (historical-average projection), not model inference.
2. **TFLite / on-device inference incomplete.** ONNX export works; INT8 TFLite conversion can fail on GRU/LayerNorm ops. No model bundled in the Flutter app.
3. **Refresh-token revocation absent.** Refresh is stateless; `users.refreshTokenHash` exists but is unused; logout does not invalidate tokens.
4. **`edit_trip_draft_screen` is presentational only** — Confirm/Save just pop the navigator; no `PATCH /trips/:id` call. (Backend PATCH exists.)
5. **Carbon report content is a stub PDF**; mobile export button is a no-op.
6. **Notification inbox endpoint exists but is not surfaced** in the UI (top-nav bell is a no-op); no push delivery pipeline (only token storage).
7. **Help & Support** is a stub (empty items in backend; no-op menu in app).
8. **Archive `preservation` value is hardcoded** (`co2AvoidedKg: 240`); `/archive/journeys` `total` returns page length, not full DB count.
9. **`ClientContextMiddleware`** reads client geo headers but no service consumes `req.clientContext` yet.
10. **Third-party keys required for full experience**: LLM (`LLM_API_KEY`), Gemini (`GEMINI_API_KEY`), and self-hosted OSRM (`OSRM_BASE_URL`) are optional — without them the app falls back to rule-based copy / no driving routes.
11. **`predict.py` multi-city caveat**: requires all 9 cities + 48h window + training scalers for meaningful output; temporal drift (trained 2015–2020) affects current-year accuracy.

---

*Document covers backend (`backend/src`), mobile app (`mobile_app/lib`), and ML model (`model/Teacher Student Training`). For deeper per-file detail see `backend/docs/`, `mobile_app/docs/`, and `model/Teacher Student Training/docs/MODEL_ARCHITECTURE_AND_FLOW.md`.*
