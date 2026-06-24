# Breathe — Fix & Production-Readiness Implementation Plan

> Closes every gap identified in `GAP_ANALYSIS.md` and the second-opinion review, and takes the system from "demo / report-mismatch" to **production-ready**.
>
> Audience: engineering. Style: modular, decoupled, microservice-friendly. This is a **high-level plan** (architecture, phases, tasks, acceptance criteria) — not line-by-line code.

**Companion docs:** `PROJECT_DOCUMENTATION.md` (what exists today) · `GAP_ANALYSIS.md` (report vs reality).

---

## 0. Are the gaps doable? — Short answer: yes, all of them.

| Gap class | Doable? | Effort | Key insight |
|---|---|---|---|
| ML model not serving / on-device | ✅ Yes | High | Switch the deployment target from **TFLite → ONNX Runtime**. ONNX runs server-side *and* on-device (`onnxruntime` Flutter pkg) and natively supports Transformer/BiGRU ops that break TFLite. The ONNX export already exists. |
| Real-time inference pipeline | ✅ Yes | High | Open-Meteo already gives 48h hourly history for all 9 cities → build the `(1,9,48,14)` tensor, apply saved scalers, run ONNX. |
| Trip edit, carbon export, notifications, logout revocation, hardcoded CO₂, help, dead middleware | ✅ Yes | Low–Med | Standard backend CRUD + mobile wiring. No research risk. |

**The only genuinely hard item is making the neural net serve live predictions** — and that is an engineering problem (data pipeline + runtime), not a research blocker. The recommended path removes the TFLite roadblock entirely.

---

## 1. Target architecture (after fixes)

Decoupled into a new **ML Inference microservice**, keeping NestJS as the API gateway/orchestrator (aligns with the modular/microservice approach).

```mermaid
flowchart LR
    subgraph Mobile [Flutter App]
        UI[Screens]
        ORT[on-device ONNX Runtime optional]
        UI -.->|optional offline / edge| ORT
    end

    subgraph API [NestJS API v1]
        AQ[AirQualityService]
        Pred[PredictionService new]
        Rest[other modules]
    end

    subgraph ML [ML Inference Service - FastAPI + ONNX Runtime - NEW]
        Win[Window builder 48x14x9]
        Scl[Scaler service training scalers]
        Inf[ONNX session student]
        Win --> Scl --> Inf
    end

    subgraph Data [Sources]
        OM[Open-Meteo history+current]
        RD[(Redis cache)]
        PG[(PostgreSQL)]
    end

    UI -->|JWT REST| AQ
    AQ --> Pred
    Pred -->|gRPC/REST| ML
    ML --> OM
    Pred --> RD
    Inf -->|next-hour PM2.5/PM10/NO2| Pred
    API --> PG
    ML -.->|publishes student.onnx + scalers + metadata| Mobile
```

**Two deployment modes for the model (ship both, flag-controlled):**
1. **Server-side inference (primary, reliable):** NestJS → ML microservice (ONNX Runtime). Always available, easy to update.
2. **On-device inference (the "embedded" claim):** bundle `student.onnx` + scalers in the app, run via `onnxruntime` Flutter package. Enables offline/edge prediction and satisfies the thesis's embedded-ML narrative.

---

## 2. Phased roadmap

Phases are ordered by impact and dependency. Each phase is independently shippable.

### Phase 1 — Make the ML model actually predict (server-side) 🔴 Critical
**Goal:** A live endpoint returns **model** forecasts (not Open-Meteo, not heuristic).

**Tasks**
1. **New ML Inference microservice** (`model-serving/`, FastAPI + `onnxruntime`):
   - Load `student_air_quality.onnx` once at startup (warm session).
   - `POST /infer` accepts a prepared `(1, 9, 48, 14)` tensor → returns `(9, 3)` normalized predictions + de-normalized µg/m³.
   - Health/readiness endpoints; Dockerfile; add to `docker-compose.yml`.
2. **Feature/window pipeline** inside the service:
   - Fetch **48h hourly history + current** for all 9 cities from Open-Meteo (the 8 sensor features) and derive the 6 cyclical temporal features.
   - **Export training scalers** from `data/cache/preprocessed_*.pkl` into a versioned `scalers.json` artifact shipped with the service; apply per-city MinMax exactly as training.
   - Handle missing data (forward-fill ≤ gap, clamp to train min/max) so out-of-range inputs degrade gracefully.
3. **NestJS `PredictionService`** (new, in `air-quality` module):
   - Calls the ML service; caches results in Redis (per city, short TTL, e.g. 30–60 min aligned to hourly cadence).
   - Rewire `GET /v1/air-quality/predicted` to return **model output** with a `source: "model"` field; keep the old heuristic as an explicit fallback (`source: "heuristic_fallback"`) when the ML service is down.

**Acceptance criteria**
- `GET /v1/air-quality/predicted?placeId=…` returns model-derived PM2.5/PM10/NO2 with `source: "model"` and a `modelVersion`.
- Tensor shape, feature order, and scalers match training (validated against `predict.py` on the same input → identical output within float tolerance).
- ML service has Docker image + compose entry + healthcheck.

**Risks & mitigations**
- *Single-city request needs all 9 cities* → service always builds the full 9-city tensor (cached in Redis), returns the requested city. Doable, documented limitation made invisible to the client.
- *Temporal drift (trained 2015–2020)* → expose `modelVersion` + log physical-unit error; schedule periodic retrain (Phase 6).

---

### Phase 2 — On-device / embedded inference (the thesis claim) 🔴 Critical
**Goal:** Make the embedded-ML claim true with a runtime that actually works.

**Decision: use ONNX Runtime on device, not TFLite.** Rationale: TFLite conversion fails on the model's Transformer/LayerNorm/GRU ops; ONNX Runtime Mobile supports them and the ONNX artifact already exists. (If TFLite is contractually required, see Phase 2-ALT.)

**Tasks**
1. Add `onnxruntime` (Flutter) dependency; bundle `student_air_quality.onnx` + `scalers.json` + `model_metadata.json` as app assets.
2. New `core/ml/` module in the app: window assembly (cache last 48h per city from API responses), scaler apply, ORT session, de-normalize.
3. **Offline/edge mode:** when network is unavailable or "on-device" flag is on, run the local model for the user's primary city and label the dashboard reading as on-device.
4. Quantize the ONNX model (`onnxruntime` dynamic/INT8 quantization) to shrink size → report the **real** quantized size (replaces the unsubstantiated 43 KB figure).

**Phase 2-ALT (only if TFLite mandatory):** re-author the student with TFLite-friendly ops (unidirectional GRU or LSTM, remove LayerNorm/`norm_first`, avoid dynamic Expand), re-run KD, then `TFLiteConverter` with `SELECT_TF_OPS` fallback. Higher effort, possible small accuracy cost.

**Acceptance criteria**
- App runs a forward pass on-device producing PM2.5/PM10/NO2 for the primary city with no network.
- On-device and server-side outputs match within tolerance for the same window.
- Documented real model size (quantized vs float).

---

### Phase 3 — Offline support (real caching) 🟠 Major
**Goal:** Deliver the "offline support" the report promises.

> **Important — how offline actually works (clears a common misconception).**
> "Offline" is **two separate mechanisms**, and only one of them touches the model:
>
> **(a) Offline data display — the realistic, primary offline feature.** Cache the last successful API responses in a local DB on the device. When there is no network, screens render the last-known data with a staleness badge. **This does not use the model at all** — most of that data (current AQI, hourly/daily forecast, weather) originates from Open-Meteo, so offline = "show what we last fetched."
>
> **(b) On-device model inference — the "embedded ML" bonus (Phase 2), with hard constraints.** Feeding cached data into the bundled ONNX model to compute a *fresh* prediction offline. This is **not** "save the user's last location and predict its 24-hour forecast." The model's architecture imposes:
> - **Fixed 9 Indian cities only** (Delhi, Mumbai, Bangalore, Chennai, Kolkata, Hyderabad, Pune, Ahmedabad, Thiruvananthapuram). It has **no node for an arbitrary user location**. If the user isn't in/near one of the 9 cities, the model cannot predict for them — offline you fall back to cached Open-Meteo data.
> - **Full tensor required:** all **9 cities × 48 h × 14 features** with the **training scalers**. You cannot give it "just the last location's data."
> - **Next-hour output only** (`forecast_steps: 1`). A 24-hour forecast requires either **iterative rollout** (feed each prediction back as input — error accumulates) or a **multi-horizon head** (not built yet — see Phase 9). The 24 h/daily numbers the app shows today come from **Open-Meteo**, not the model.
>
> **Net:** offline-for-arbitrary-users = cached Open-Meteo data (path a). Offline-with-model = next-hour PM2.5/PM10/NO2 for the 9 fixed cities only (path b), useful as an "edge demo" and for the thesis claim, not as a general offline forecaster.

**Tasks**
1. Add a local store (`hive` or `drift`) in `core/storage/` with a small schema + TTL/staleness metadata per record.
2. Cache last successful: home-bundle (current + forecasts + recommendations), saved locations + their AQI, upcoming trips, archive summary.
3. Repositories return cached data on network failure with a "stale since <time>" indicator; revalidate in background (works with existing `ActiveTabRefreshBus`).
4. Maintain a rolling **48 h × 14-feature buffer per city** (the 9 cities) from API responses so the Phase 2 on-device model has a valid input window offline.
5. Combine with Phase 2 on-device model: when offline **and** the primary location maps to one of the 9 cities, show an on-device next-hour estimate labelled "on-device / offline"; otherwise show cached Open-Meteo data with a staleness badge.

**Acceptance criteria:** airplane-mode launch shows last-known dashboard, saved locations, and trips with a staleness badge; no crashes/empty states; for a supported city, an on-device next-hour estimate is produced offline and clearly labelled.

---

### Phase 4 — Backend correctness & security 🟠 Major / 🟡 Medium
**Goal:** Close auth, data-integrity, and stubbed-endpoint gaps.

**Tasks**
1. **Token revocation / real logout:** persist `refreshTokenHash` (or a `jti` denylist) in DB/Redis; refresh verifies it's not revoked; logout clears it. Add refresh-token rotation on each refresh.
2. **Carbon report export → real:** generate an actual PDF from the user's completed trips (distance, AQI exposure, eco score) instead of a placeholder; ensure presigned URL flow end-to-end.
3. **Archive preservation:** compute `co2AvoidedKg` from real trip distance/mode instead of hardcoded `240`. Fix `/archive/journeys` `total` to a real DB count.
4. **Notifications delivery:** add FCM/APNs send (using stored push tokens); generate critical-AQI alerts from thresholds + user prefs; persist to the inbox table.
5. **ClientContextMiddleware:** either consume `req.clientContext` (e.g. prefer client coords in `AirQualityService`/`LocationService`) or remove it. No dead code.
6. **Help & Support:** populate real FAQ/help content (or back it with a small CMS table) instead of empty arrays.

**Acceptance criteria:** logout invalidates refresh tokens (verified by a revoked-token test); carbon PDF reflects real data; preservation/journey counts are computed; a test push notification is delivered; middleware is either used or gone; help returns real items.

---

### Phase 5 — Mobile feature completion 🟡 Medium
**Goal:** Wire up presentational-only screens and surface built-but-hidden features.

**Tasks**
1. **Trip edit/draft:** wire `edit_trip_draft_screen` Save/Confirm to `PATCH /v1/trips/:id` and `POST /v1/trips/:id/confirm`; remove mock data.
2. **Notification inbox UI:** make the bell open a screen backed by `GET /v1/notifications`; mark-as-read; badge unread count.
3. **Carbon export button:** call `POST /v1/archive/export-carbon-report` and open/download the returned URL.
4. **Aura/LLM transparency:** when `insights.source` is a fallback, show a subtle "AI insights unavailable" note instead of presenting fallback as live AI (matches reality, avoids overclaim).

**Acceptance criteria:** edits persist after reopening; inbox shows real notifications; export downloads a real PDF; fallback insights are visually distinguishable.

---

### Phase 6 — Production hardening & MLOps 🟢 Sustaining
**Goal:** Reliability, observability, and keeping the model current.

**Tasks**
1. **Config/secrets:** require strong `JWT_SECRET` etc. in prod (fail fast if defaults); document mandatory keys (LLM/Gemini optional, clearly flagged).
2. **Observability:** structured logging, request tracing, ML-service latency/error metrics; alert on heuristic-fallback rate (signals ML outages).
3. **Tests/CI:** unit + e2e for new endpoints; a golden-input test asserting ML service == `predict.py`; mobile widget tests for wired screens.
4. **Retraining loop:** scheduled retrain on fresh post-2020 Open-Meteo/CPCB data; version artifacts (`modelVersion`); blue-green swap of the ONNX in the ML service; track drift (physical-unit MAE + AQI-category accuracy).
5. **Rate limiting / abuse protection** on auth + heavy endpoints; tighten CORS for prod origins (currently permissive).

**Acceptance criteria:** CI green; dashboards live; one successful automated retrain → redeploy with version bump.

---

### Phase 7 — Admin Portal & Web App 🟢 New capability
**Goal:** A web-based admin/monitoring portal, plus (optionally) a web clone of the user app — all on the **same NestJS backend**.

**7.1 Backend prerequisites (small)**
- Add a **role** to `users` (`role: 'user' | 'admin'`, default `user`) + an `AdminGuard` (or `@Roles('admin')` decorator on top of the existing JWT guard).
- New **`admin` module** exposing read-mostly aggregation endpoints (all admin-guarded):
  - `GET /v1/admin/overview` — user counts, active users, trips created, top saved cities.
  - `GET /v1/admin/forecasts` — current **model** predictions for all 9 cities (PM2.5/PM10/NO2 next-hour) + `modelVersion` + drift indicators.
  - `GET /v1/admin/air-now` — Open-Meteo current AQI + all pollutants + **weather** per city.
  - `GET /v1/admin/model-health` — ML-service latency, heuristic-fallback rate, last retrain, per-pollutant test R²/MAE.
- These reuse `PredictionService` (Phase 1) + the Open-Meteo adapters; no new ML work.

**7.2 Be explicit about data sources (so the dashboard is honest)**

| Panel | Source | Notes |
|---|---|---|
| PM2.5 / PM10 / NO2 **forecast** | **Your model** (9 cities, next-hour) | The only thing the model produces |
| Current AQI + O₃ / SO₂ / CO / CO₂ | **Open-Meteo** (free, no key) | Already wired (`OpenMeteoAirQualityAdapter`) |
| **Weather** (temp / humidity / wind) | **Open-Meteo** (free) | Model does **not** predict weather — it only *consumes* temp/humidity as inputs |
| Ground-station measurements (optional overlay) | **OpenAQ** (free) / **WAQI–AQICN** (free token) | Real sensor data for validation |
| Users / trips / usage analytics | **PostgreSQL** | Operational metrics |

> Free external APIs to know: **Open-Meteo** (air + weather, no key, already used), **OpenAQ** (open ground-sensor data), **WAQI/aqicn.org** (station AQI, free token), **IQAir** (freemium). The model covers *only* PM2.5/PM10/NO2 forecasting; everything else (weather "guessing", other pollutants) comes from these APIs.

**7.3 Web frontend**
- **Admin portal:** build with **React + Vite** (best fit for data-dense dashboards; plays to the team's strength). Auth via the same JWT flow; admin role gates the app.
- **User web clone (optional):** two paths —
  - **Flutter Web** — reuse the existing app codebase for ~free. **Caveats:** `flutter_osm_plugin` has weak/no web support (swap to `flutter_map`, which works on web); `image_picker`, `permission_handler`, `geolocator` behave differently on web. Fastest, expect plugin friction.
  - **React + Vite user app** — more work, cleaner web UX, fully decoupled. Same API.
- Recommendation: **React+Vite for admin now**; do the **user web clone later** (try Flutter Web first with a map-layer swap; fall back to React if UX suffers).

**Acceptance criteria:** admin logs in, sees live 9-city model forecasts + Open-Meteo current/weather + usage analytics + model-health; non-admins are rejected; the web build is deployable behind the same API (CORS tightened to the portal origin).

---

### Phase 8 — Pollution-source geomapping 🟢 New capability (external-data layer)
**Goal:** Show **where pollution comes from** on a map in the admin portal.

> **Honest scope — the current model cannot do source attribution.** The GCN-TransGRU is a **forecasting** model (predicts concentrations); its graph edges encode **geographic proximity between cities** (haversine + Gaussian kernel), **not** causal source→receptor links. "Where does pollution originate" is a different problem — **source apportionment** (PMF / chemical mass balance) or **emissions/remote-sensing fusion**. So this phase is built as an **external-data visualization layer**, not a model output. (Phase 9 describes how higher spatial resolution can make this *model-assisted* later.)

**8.1 Data layers (all free)**
- **Sentinel-5P / TROPOMI** (Copernicus / Google Earth Engine) — satellite columns of **NO₂, SO₂, CO, aerosol (UVAI)**; excellent for visualizing emission hotspots over a region.
- **NASA FIRMS** — active fire / biomass-burning hotspots (stubble burning is a major North-India PM source).
- **OpenAQ** station density + **OpenStreetMap** industrial/major-road layers — proximity context.
- **Open-Meteo wind** (speed + direction) — already available; powers an **upwind-source heuristic**.

**8.2 Backend**
- New **`emissions` (or `geomap`) module**: scheduled jobs pull Sentinel-5P / FIRMS / OpenAQ into PostgreSQL (with PostGIS for geospatial queries) or cache to Redis; expose `GET /v1/admin/geomap?bbox=&layer=` returning GeoJSON tiles/heatmap points.
- **Upwind-source hint:** combine a measured/forecast hotspot with wind direction to flag *likely* upwind contributors — clearly labelled as a **heuristic inference aid**, not verified apportionment.

**8.3 Frontend (admin)**
- Map (MapLibre/Leaflet) with toggleable layers: concentration heatmap, Sentinel-5P NO₂/SO₂/CO, FIRMS fire dots, wind vectors, OpenAQ stations.
- Honest labelling: "Satellite-observed NO₂ column", "Fire hotspots (FIRMS)", "Likely upwind source (heuristic)" — never "model-detected source".

**Acceptance criteria:** admin sees a city/region map with at least concentration heatmap + Sentinel-5P + FIRMS + wind overlays, with source-attribution clearly framed as observational/heuristic.

---

### Phase 9 — Model accuracy & capability improvements 🟢 Research/upgrade
**Goal:** Raise real-world accuracy (especially live, post-2020), expand from **9 → ~30 cities**, enable true multi-hour forecasts, and lay groundwork for **model-assisted geomapping**.

> Today's headline R² ≈ 0.945 is on the **normalized, chronological 2015–2020 test split**. The gap that matters is **live** accuracy (temporal drift + out-of-distribution inputs). These items target that, ordered by expected ROI.

> **Hardware budget — RTX 5070 Ti (16 GB) / Ryzen 9 9000 / 32 GB RAM.** The current model is tiny (teacher ≈2.5 M params) and **massively under-utilizes this GPU**. With 16 GB VRAM (Blackwell → CUDA 12.8 / `cu128`, which `setup.ps1` already targets for RTX 50-series) you can comfortably:
> - **Scale the graph to ~30 city nodes** (or hundreds of station nodes) — bigger adjacency, more spatial signal.
> - **Grow the teacher** (deeper transformer/GRU, larger d_model/hidden) and use a **bigger batch size** + **mixed precision (AMP/bf16)** for faster epochs.
> - Train **multi-horizon heads** and **ensembles of teachers** before distillation.
> - Keep the **student compact** (KD) so on-device/ONNX deployment is unaffected.
> Practical note: 30–35 cities × 48 h × 14 features at batch 64–128 is still well under 16 GB; the constraint is **data quality**, not compute. Use Trackio/TensorBoard to monitor; 32 GB RAM handles the ~0.5–1 GB datasets easily.

**9.0 Dataset expansion & national coverage (9 → ~30 cities)** 🔴 *highest-impact item*

The model is currently limited to **9 cities** because that's what `data/raw/` holds. India has **far more** continuously-monitored cities (CPCB CAAQMS). Recommended target: **~30 cities** (stretch: 35), chosen for **continuous hourly multi-pollutant coverage 2015→2025** and **national spread** (N/S/E/W/NE).

**Latest datasets/sources found (free):**

| Source | Coverage | Range | Format | Use |
|---|---|---|---|---|
| **CPCB CAAQMS** (official) via `Vonter/india-cpcb-aqi` (GitHub) | Station-level, all CAAQMS | 15-min + hourly, **up to 2025** | Parquet / CSV.gz | **Primary** — freshest official hourly data |
| **`rachitgoyell/vayu-raw` / `vayu-cleaned`** (HuggingFace) | **29 cities** hourly (+277 cities daily bulletins) | 2015–2024 | CSV | Ready hourly multi-city; ⚠ clean CPCB `999` sentinel first |
| **`AayuShen/AQI-Prediction`** (GitHub) | **35 cities** processed | **2020–2025** | CSV | Recent multi-city to extend past 2020 |
| **Kaggle `rohanrao/air-quality-data-in-india`** (already in repo cache) | **26 cities** | 2015–2020 | CSV | Historical base (project already uses `city_hour.csv`) |
| **OpenAQ** (API v3 + S3 archive, free key) | Station-level, global | full history | CSV.gz / JSON | Gap-fill + extra stations; PM2.5/PM10/NO2/SO2/CO/O3 |
| **Open-Meteo Air Quality** (no key) | Global incl. India | **~92 days** past only | JSON | **Live/recent** inference inputs (Phase 1), not deep history |
| **Open-Meteo Historical Weather / ERA5** (no key) | Global, 1940→present | hourly | JSON | **Weather features** (temp, humidity, wind, BLH, precip) for all cities → feeds 9.2.4 |

**Recommended ~30-city set (regional spread, good CAAQMS coverage):**
- **North:** Delhi, Gurugram, Chandigarh, Amritsar, Jaipur, Lucknow, Kanpur, Varanasi
- **West:** Mumbai, Pune, Ahmedabad, Nagpur, Nashik
- **South:** Bengaluru, Chennai, Hyderabad, Kochi (Ernakulam), Thiruvananthapuram, Visakhapatnam, Amaravati, Coimbatore
- **East/Central:** Kolkata, Patna, Bhopal, Brajrajnagar, Jorapokhar, Talcher
- **Northeast/Hills:** Guwahati, Shillong, Srinagar *(+ Aizawl as stretch)*

> Honest caveat: not every CPCB city has clean, continuous hourly multi-pollutant data back to 2015. Strategy: **base 2015–2020** from the Kaggle/vayu set, **extend 2021–2025** from CPCB (Vonter)/AayuShen/OpenAQ, then **keep only cities passing a coverage threshold** (e.g. ≥ X% non-missing hourly rows across the full span). Cities below threshold are dropped or used only in later years. Expanding the city list **rebuilds the graph automatically** (`config.yaml: data.cities`) and changes the cache hash → full re-preprocess + retrain.

**9.1 Biggest, lowest-risk wins (data & normalization)**
1. **Extend the training window past 2020 → present** (see 9.0). Pull recent hourly data (CPCB/AayuShen/OpenAQ + Open-Meteo for live), invalidate the cache, retrain. This directly attacks temporal drift — usually the **single largest live-accuracy gain**.
2. **Robust scaling instead of plain MinMax.** Switch to standardization or quantile/robust scaling so 2024+ values outside the 2015–2020 min/max don't clip catastrophically. Improves out-of-distribution behavior.
3. **Better gap handling & QA** on ingest — clean the CPCB **`999` sentinel** (vayu), fix placeholder-column mis-mapping (report's noted risk), validate feature alignment per city.

**9.2 Feature enrichment (more signal → higher accuracy + geomapping synergy)**
4. **Add weather-forecast features** (wind speed/direction, boundary-layer height, precipitation, pressure) as model inputs — pollutant dispersion is wind/BLH-driven; this is a strong, cheap accuracy lever via Open-Meteo.
5. **Add satellite columns (Sentinel-5P NO₂/SO₂/CO/aerosol)** as features. These carry **spatial source signal**, improving accuracy **and** directly feeding Phase 8's geomap — the synergy you asked about.
6. **Calendar/holiday/stubble-burning-season flags** — capture known emission regimes.

**9.3 Architecture upgrades**
7. **Graph Attention Network (GAT) or learnable/dynamic adjacency** instead of the fixed haversine GCN. Lets the model *learn* spatial influence (incl. wind-driven, directional) rather than assuming distance-only symmetry — better spatial accuracy and a step toward source-aware modeling.
8. **Multi-horizon forecast head** (predict 24/48/72 h directly, or use a seq2seq/Temporal Fusion Transformer decoder) — makes the "24-hour forecast" claim genuinely model-driven instead of Open-Meteo.
9. **Increase spatial resolution: add monitoring **stations** as graph nodes** (not just 9 city centroids) using OpenAQ/CPCB stations. Finer nodes → (a) measurably better accuracy, (b) **enables a real model-driven heatmap** and intra-city geomapping → the path to *model-assisted* source insight in Phase 8.

**9.4 Training & reliability**
10. **Hyperparameter search** (Optuna/Bayesian) over depths, hidden sizes, KD α/β/ρ, LR schedule.
11. **Uncertainty quantification** (quantile loss or MC-dropout) → show confidence bands; flag low-confidence predictions instead of overstating them.
12. **Ensemble / stronger teacher** before distillation; keep the compact student via KD.
13. **Rolling-origin backtesting** + **physical-unit metrics + AQI-category accuracy** as the real acceptance gates (not just normalized R²).

**9.5 Rigorous evaluation on truly unseen data (make results "solid")** 🔴
The current split is chronological within 2015–2020. To prove generalization (and survive a viva), evaluate on data the model has **never seen**, three independent ways:
1. **Out-of-time (temporal) holdout — primary.** Train on 2015→2023, **hold out all of 2024–2025 entirely** as the test set. This is the honest "future data" test (extends the existing `inv test-external` post-2021 slice). Report physical-unit MAE/RMSE + AQI-category accuracy here, not just normalized R².
2. **Leave-cities-out (spatial) holdout.** Exclude a few cities **completely** from training; test the model on those unseen cities to measure spatial generalization (does the GCN transfer to new nodes?). Critical now that we go to ~30 cities.
3. **Live shadow test.** After deployment (Phase 1), log live predictions vs. next-hour ground truth (CPCB/Open-Meteo) for N weeks → real production accuracy, the number that actually matters.

**Acceptance gate:** no city or date in the test sets appears anywhere in training; report **both** normalized R² **and** physical-unit/AQI-category metrics; a model is only "better" if it wins on the **2024–2025 out-of-time** set, not the in-distribution split.

**Accuracy roadmap (ROI order):** **9.0 (expand to ~30 cities + extend to 2025)** → 9.1 (robust scaling/QA) → 9.2 (weather + satellite features) → 9.3.8 (multi-horizon) → 9.3.7/9.3.9 (GAT + station nodes) → 9.4 (tuning, UQ, ensembles) → **9.5 (unseen-data evaluation as the gate)**.

**Acceptance criteria:** retrain on post-2020 data with robust scaling improves **live** physical-unit MAE / AQI-category accuracy vs the current model; a multi-horizon head produces model-driven 24 h forecasts; station-node variant produces an intra-city heatmap.

> **Honest expectation-setting:** chasing higher *test-split* R² past ~0.95 has diminishing returns and risks overfitting the 2015–2020 distribution. The meaningful win is **closing the test→live gap** (drift, OOD, real-data dependency). Prioritize 9.1–9.2 accordingly.

---

## 3. Priority & sequencing

```
Critical (do first):  Phase 1  →  Phase 2
Major:                Phase 3,  Phase 4
Medium:               Phase 5
Sustaining:           Phase 6 (in parallel once Phase 1 lands)
New capabilities:     Phase 7 (admin/web) → Phase 8 (geomap)   [need Phase 1 first]
Model upgrades:       Phase 9 (start 9.1 data/scaling early; rest ongoing)
```

**Minimum to make the report's central claim true:** Phase 1 + Phase 2.
**Minimum to call it "production-ready":** Phases 1–4 + the security/observability subset of Phase 6.
**Admin portal + web:** Phase 7 (depends on Phase 1 for live model forecasts).
**Source geomapping:** Phase 8 (depends on Phase 7's admin shell + external-data jobs).
**Accuracy:** Phase 9 — do **9.1 (extend data + robust scaling)** as early as possible; it has the best live-accuracy ROI and feeds every other phase.

> **Dependency notes:** Phase 7 needs Phase 1 (live model). Phase 8 needs Phase 7 (admin shell) and benefits from Phase 9.5 (satellite features) + 9.9 (station nodes) for *model-assisted* maps. Phase 9.8 (multi-horizon) is what finally makes the "24-hour forecast" a real model output.

---

## 4. Gap → Phase traceability

| # | Gap (from review) | Severity | Phase |
|---|---|---|---|
| 1 | TFLite on-device not working / not bundled | 🔴 | 2 |
| 2 | ML model not serving live predictions | 🔴 | 1 |
| 3 | GCN-TransGRU inference module not live | 🔴 | 1 (+2) |
| 4 | Predicted AQI is heuristic, not model | 🔴 | 1 |
| 5 | Trip edit screen presentational only | 🟡 | 5 |
| 6 | Health advisory needs external API key | 🟡 | 5 (transparency) + 4 (config) |
| 7 | Logout doesn't revoke tokens | 🟡 | 4 |
| 8 | Carbon export is a stub | 🟡 | 4 (backend) + 5 (mobile) |
| 9 | Notification inbox not surfaced / no push | 🟡 | 4 (push) + 5 (UI) |
| 10 | CO₂ preservation hardcoded | 🟡 | 4 |
| 11 | Help & Support empty | 🟡 | 4 |
| 12 | Three-tier architecture not real at runtime | 🔴 | 1 + 2 |
| 13 | `predict.py` 9-city/48h/scaler caveat | 🟡 | 1 (window service hides it) |
| 14 | ClientContextMiddleware dead code | 🟡 | 4 |
| — | Offline support claimed, absent | 🟠 | 3 |

All 14 review items + the offline gap are covered.

### New scope (your follow-up requests)

| Request | Phase | Feasibility |
|---|---|---|
| Clarify how offline works (cache vs on-device model) | 3 (callout) | ✅ Documented; on-device model limited to 9 cities, next-hour |
| Admin dashboard to monitor forecast (pollution + weather) | 7 | ✅ Model = 9-city PM/NO₂ forecast; weather + other pollutants via Open-Meteo |
| Web clone of the user app (same UI/features, web) | 7.3 | ✅ Flutter Web (map swap) or React+Vite |
| Pollution **source** via geomapping | 8 | ⚠️ Not from current model; external satellite/fire/wind layers (model-assisted later via 9.2.5/9.3.9) |
| Increase model accuracy | 9 | ✅ Best ROI: expand to ~30 cities + extend data to 2025 + robust scaling + weather/satellite features |
| Expand beyond 9 cities (cover most of India) | 9.0 | ✅ ~30 cities (stretch 35) from CPCB/vayu/AayuShen/OpenAQ, 2015–2025 |
| Use my RTX 5070 Ti / 32 GB for the model | 9 (hardware note) | ✅ GPU is under-utilized; scale nodes/teacher/batch + AMP, keep student compact |
| Test on unseen data for a solid result | 9.5 | ✅ Out-of-time (2024–25) + leave-cities-out + live shadow test |

---

## 5. New components introduced (summary)

| Component | Type | Purpose |
|---|---|---|
| `model-serving/` | New microservice (FastAPI + ONNX Runtime) | Live model inference + window/scaler pipeline |
| `scalers.json` / `model_metadata.json` | Versioned artifacts | Reproduce training normalization at inference |
| `PredictionService` | NestJS service | Orchestrate ML calls, cache, fallback |
| `core/ml/` | Flutter module | On-device ONNX Runtime inference |
| `core/storage` (local DB) | Flutter | Offline caching |
| Token denylist / rotation | NestJS + Redis | Secure logout |
| Push delivery (FCM/APNs) | NestJS | Real alerts |
| `admin` module + `AdminGuard` + role | NestJS | Admin-only aggregation endpoints |
| Admin web portal | React + Vite | Forecast/pollution/weather/usage monitoring |
| User web app (optional) | Flutter Web or React+Vite | Web clone of the mobile app |
| `emissions`/`geomap` module (+ PostGIS) | NestJS | Sentinel-5P / FIRMS / OpenAQ ingest + GeoJSON |
| Geomap UI (MapLibre/Leaflet) | Web | Source/hotspot visualization layers |
| Multi-horizon head + station-node graph | Model (PyTorch) | Real 24h forecasts + intra-city heatmap |
| Expanded dataset (~30 cities, 2015–2025) | `data/raw/` + ingest scripts | National coverage; rebuilds graph + cache |
| Unseen-data eval harness (OOT + spatial + shadow) | Model + backend logging | Solid, defensible accuracy claims |

---

### Bottom line
The plan is fully achievable. The decisive move is **ONNX Runtime (server + on-device) instead of fighting TFLite** — that single decision unblocks the "embedded ML" claim and lets the trained model finally drive the live system. Everything else is conventional backend/mobile completion work with no research risk.

**On your follow-ups:**
- **Offline** = mostly response caching (path a); on-device model (path b) is real but limited to the **9 fixed cities, next-hour only** — not arbitrary-location 24h.
- **Admin portal + web clone** are straightforward on the existing API (Phase 7); be explicit that the model only supplies the **9-city PM2.5/PM10/NO₂ forecast**, while **weather and other pollutants come from Open-Meteo**.
- **Pollution-source geomapping** is **not** something the current model can output — it's an **external-data layer** (Sentinel-5P, FIRMS, wind). It can become *model-assisted* only after Phase 9 adds satellite features + station-level nodes.
- **Accuracy & coverage:** the highest-ROI move is **expanding 9 → ~30 cities and extending data to 2025** (CPCB/vayu/AayuShen/OpenAQ), with **robust scaling** and **weather + satellite features**. Your **RTX 5070 Ti / 32 GB** is under-utilized — scale nodes, teacher size, batch + mixed precision, keep the student compact via KD. Prove it with **unseen-data tests** (hold out all of 2024–2025 + leave-cities-out + live shadow) so the result is solid, not just an in-distribution R².
