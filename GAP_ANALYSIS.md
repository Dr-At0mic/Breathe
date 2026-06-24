# Breathe — Project Report vs. Implementation Gap Analysis

> Cross-reference of the submitted project report **"BREATHE: Air Quality Prediction Using Embedded Machine Learning and Deep Learning Models with Quantization Techniques"** (`project report/BREATHE (4).pdf`, 87 pages) against the actual codebase (`backend/`, `mobile_app/`, `model/Teacher Student Training/`).

**Generated:** Jun 11, 2026
**Companion document:** `PROJECT_DOCUMENTATION.md` (full implementation inventory)

---

## How to read this document

Each gap is tagged with a severity:

| Tag | Meaning |
|---|---|
| 🔴 **Critical** | Report claims something central that is **not implemented** or **contradicts the code/results**. Likely to be challenged in viva/evaluation. |
| 🟠 **Major** | Significant feature described as done but is partial, stubbed, or different in reality. |
| 🟡 **Minor** | Wording/terminology mismatch or small discrepancy; easily reworded. |
| 🔵 **Reverse gap** | Implemented in code but **not mentioned in the report** (report under-claims). |
| ✅ **Verified** | Report matches implementation. |

Categories:
- [A. Critical claims not realized](#a-critical-claims-not-realized)
- [B. Internal inconsistencies inside the report](#b-internal-inconsistencies-inside-the-report)
- [C. Partial / different implementations](#c-partial--different-implementations)
- [D. Features implemented but missing from the report](#d-features-implemented-but-missing-from-the-report-reverse-gaps)
- [E. Verified matches](#e-verified-matches)
- [F. Recommended actions](#f-recommended-actions)

---

## A. Critical claims not realized

### A1. 🔴 "TFLite INT8 model of ~43 KB deployed on device" — no TFLite artifact exists
**Report says** (Abstract p.4; §3.3 p.22; §3.3.1 p.23; Module 6 p.27; Algorithm Step 9 p.31; Comparison table p.41): a student model is quantized to an **INT8 TFLite binary of ≈43 KB** and runs **on-device** for inference.

**Reality:**
- `model/Teacher Student Training/exports/` contains only `student_air_quality.onnx` and `tf_savedmodel/`. **There is no `.tflite` file.**
- `model/.../docs/MODEL_ARCHITECTURE_AND_FLOW.md` §11.3 explicitly states *"TFLite conversion may **fail** on GRU/LayerNorm/Expand ops… ONNX export is supported… not on-device TFLite until conversion succeeds."*
- The exporter (`src/export/tflite_exporter.py`) treats TFLite as optional; `inv export --onnx-only` is the documented fallback.

**Impact:** The headline deliverable ("Embedded ML … Quantization", 43 KB on-device) is **not present** as a runnable artifact. The 94.48% in the comparison table labelled *"GCN-TransGRU + INT8 Quantization"* is actually the **float PyTorch student**, not a quantized model.

---

### A2. 🔴 Model is not integrated into the backend or mobile app (no embedded/on-device inference)
**Report says** (§3.3.1 tiers p.23; Module 6 "GCN-TransGRU Inference Module" p.27; Algorithm Steps 7–9 p.30–31; Output Display Module p.28): the constructed graph is fed into the deployed student model on device, producing the forecasts shown on the dashboard.

**Reality:**
- The Flutter app (`mobile_app/pubspec.yaml`) has **no `tflite_flutter`/ONNX runtime dependency** and bundles **no model asset**. No on-device inference code exists.
- The NestJS backend serves air quality from the **Open-Meteo adapter** (`OpenMeteoAirQualityAdapter`), not from the trained model. No ONNX runtime is wired into the API.
- `GET /v1/air-quality/predicted` is a **heuristic projection from historical averages** (`AirQualityService.getPredicted`), explicitly *not* the GCN-TransGRU model.
- The model is an **offline training/export pipeline** only.

**Note:** The report's own **Future Scope** (p.44) concedes this: *"Real-time inference using the exported ONNX or TFLite student model can support live predictions…"* — i.e. integration is future work, which contradicts the present-tense Module/Algorithm descriptions.

**Impact:** The "three integrated components" working together at runtime is **not** the current state; the ML model and the app/backend are decoupled.

---

### A3. 🔴 "24-hour forecasts for PM2.5, PM10, NO2" — model predicts next hour only
**Report says** (Module 6 p.27; Algorithm Step 9.3 p.31): generates **24-hour forecasts**.

**Reality:** `config.yaml` sets `forecast_steps: 1` and `teacher_model.forecast_steps: 1`. The forecast head outputs a single timestep `(B, C, 3)` = **next-hour** prediction. The 24h/daily forecasts the *app* shows come from **Open-Meteo**, not the model.

**Note:** The report's §4.3 Limitations (p.43) correctly says *"forecasts only PM2.5, PM10, and NO2 for one step ahead, with multi-day horizons not fully implemented"* — directly contradicting the Module/Algorithm "24-hour" claims.

---

### A4. 🔴 "Offline support / offline caching" — not implemented beyond token storage
**Report says** (Abstract p.4 "offline support"; §3.3.1 tier 3 p.23 "offline caching… implemented as self contained feature modules"; Output Display Module p.28 "offline cached data").

**Reality:**
- `mobile_app/pubspec.yaml` has **no local database** (no `sqflite`, `hive`, `isar`, `drift`).
- The only persistence is `shared_preferences` via `TokenStorage` (auth tokens + a cached user JSON blob). There is **no offline cache of air-quality data, forecasts, trips, or locations**, and **no offline mode** in any screen. Screens show loading/error states and require the network.

**Impact:** "Offline support" as a feature is **absent**; only auth tokens survive offline.

---

## B. Internal inconsistencies inside the report

These are contradictions **within the report itself** (the code clarifies which side is right). Evaluators may notice these.

### B1. 🔴 Teacher/Student parameter counts contradict each other
| Source in report | Teacher params | Student params | Compression |
|---|---|---|---|
| Abstract (p.4) & §3.3 (p.22) & §3.1 (p.20) | **~285k (284,917)** | **~43k (43,347)** | ~6.6× |
| Results Table 4.1 (p.37) & §4.1 (p.36) & §4.2 (p.41) | **2,523,203** | **466,115** | **5.4×** |

**Code says:** `config.yaml` defines the **large** model (teacher GCN 128/64, transformer d_model 128 / 3 layers / 8 heads / ffn 512, GRU 256×2; student d_model 64 / GRU 96). This matches the **Results table (2.52M / 466k, 5.4×)**, confirmed by the model docs (`MODEL_ARCHITECTURE_AND_FLOW.md` §7: student ~466K). The 285k/43k figures come from an **older/smaller config** (still echoed in the model `README.md`) and are **stale**.

**Fix:** Standardize on **2,523,203 / 466,115 / 5.4×** throughout (abstract, §3.1, §3.3). Remove the 285k/43k figures.

### B2. 🔴 "~43 KB" size is tied to the stale 43k-parameter model
The 43 KB figure follows from the old 43k-param student + INT8. With the actual **466k-param** student and **no TFLite produced**, the 43 KB claim is unsupported. (See A1.)

### B3. 🟡 "INT8 Quantization" attributed to the reported accuracy
The comparison table (p.41) lists *"Breathe (Student KD) — GCN-TransGRU + INT8 Quantization — 94.48%"*. The 94.48% is the **float student** R² from `logs/eval_reports`. No INT8/TFLite model was evaluated. Reword to *"distilled student (float / ONNX)"* unless a quantized model is actually benchmarked.

---

## C. Partial / different implementations

### C1. 🟠 IQAir data provider not implemented
**Report** (Module 3 p.26): *"adapter design allows the system to switch between data providers such as **IQAir** and Open-Meteo."*
**Reality:** `backend/src/shared/adapters/` implements only `AirQualityStubAdapter` and `OpenMeteoAirQualityAdapter`. The adapter **pattern** exists (so IQAir *could* be added), but **no IQAir adapter is written**. Reword to "designed to allow swapping providers (e.g. IQAir) — currently Open-Meteo + stub implemented."

### C2. 🟠 "Personalized alerts / AQI alerts" — no push delivery
**Report** (Abstract p.4 "personalized alerts"; Future scope "AQI alerts").
**Reality:** Backend stores notification settings and a push token (`POST /v1/users/me/push-token`) and has a notification **inbox** endpoint, but there is **no push-notification delivery pipeline** (no FCM/APNs send), and the app's notification bell is a no-op. Alerts are not actually pushed.

### C3. 🟠 Trip "predicted air quality forecasts along routes" uses real-time AQI, not the model
**Report** (Module 9 p.28; Algorithm 11.1 p.32): route-level **predicted** AQI.
**Reality:** `RouteAqiScoringService` samples the OSRM route polyline and queries **Open-Meteo current AQI** per sample to score/rank routes. It is real-time AQI sampling, not GCN-TransGRU prediction. Functionally present and valuable, but "predicted" should read "real-time AQI along route."

### C4. 🟡 "Redis handles session caching" — sessions are stateless
**Report** (§3.3.1 p.23): Redis for "session caching and OTP based authentication."
**Reality:** Redis stores **signup OTP pending state** and **LLM/Gemini insight caches**. JWT auth is **stateless** (no server-side sessions; refresh tokens are not stored — `users.refreshTokenHash` is unused). Reword "session caching" → "OTP state + AI-insight response caching."

### C5. 🟡 Backend "modules" in report ≠ NestJS modules
**Report** §3.4 lists 10 functional modules mixing **ML-pipeline stages** (Preprocessing, Graph Construction, GCN Inference, AQI Assessment) with **app features**. The actual **NestJS** modules are: `auth`, `user`, `location`, `air-quality`, `trips`, `routing`, `archive`, `content`, `config`, `notifications`. This is a conceptual vs. code-structure mismatch (not wrong, but worth clarifying so the architecture chapter maps to real folders).

### C6. 🟡 Outlier window: "7-day" vs 168-hour rolling
**Report** (Module 4 p.27; Algorithm 5.1 p.30): rolling Z-score over a **7-day window**. **Code:** 168-hour rolling window = 7 days. ✅ consistent (just note the unit). The model `README.md` separately says "7-day window, ±3.5σ" — config uses `outlier_z_threshold: 3.5`. Consistent.

---

## D. Features implemented but missing from the report (reverse gaps)

These exist in code but the report does not document them. Adding them would **strengthen** the report (shows more work done).

| 🔵 | Feature | Where |
|---|---|---|
| D1 | **User profile management + avatar upload** (Garage/S3 presigned) | `user` module; `profile_header_section` |
| D2 | **Saved locations** with primary selection, per-location AQI, **AI insight tiles**, 24h mini-forecast | `location` module; `saved_locations`/`location_details_edit` screens |
| D3 | **Journey Archive** (completed trips), eco-grade/percentile, **carbon report export** | `archive` module; `archive_screen`, `trip_log_details` |
| D4 | **LLM "Aura" insights (OpenAI-compatible)** + **Google Gemini insight tiles**, with Redis caching & drift-based revalidation | `shared/insights`, `auraInsightEnabled` pref |
| D5 | **Regional AQI comparison** (directional peers) and **peak-pollution windows** | `air-quality` module; `forecast_insights_screen` |
| D6 | **Self-hosted OSRM routing** infrastructure + AQI route scoring strategies (`low_aqi`/`fastest`) | `routing` module; `docker-compose` osrm profile |
| D7 | **Home-bundle aggregation endpoint** (single call powering the dashboard) | `GET /v1/air-quality/home-bundle` |
| D8 | **Notifications inbox**, **app config**, **help/content** endpoints | `notifications`, `config`, `content` modules |
| D9 | **Client geo-context headers** on every request (`X-Client-*`) + background refresh bus | mobile `core/network`, `core/refresh` |
| D10 | **Post-training out-of-time evaluation** (`inv test-external`, post-2021 slice) + PDF/PNG eval reports | model `scripts/`, `logs/eval_reports/` |

> Note: The report mentions 9 cities; the codebase includes **Thiruvananthapuram** as the 9th city (`config.yaml`), plus a `scripts/build_trivandrum.py` supplemental — worth naming explicitly.

---

## E. Verified matches

The following report claims are **accurately implemented** (✅):

- Hybrid **GCN-TransGRU** architecture: per-timestep GCN (dense adjacency, no torch_geometric) + Transformer encoder (norm_first, GELU) + **Bidirectional GRU** + forecast head. Matches sample code in Appendix-B (pp.58–71) and `src/models/gcn_transgru.py`.
- **Knowledge distillation** teacher→student (frozen teacher; MSE logit + projected hidden-rep loss). Matches `kd_loss.py`.
- Targets **PM2.5, PM10, NO2**; inputs 8 sensor + 6 sinusoidal temporal features (F=14); **W=48** window; **9 Indian cities**; chronological 70/15/15 split. Matches `config.yaml`.
- Preprocessing: rolling Z-score (3.5σ), interpolation, per-city MinMax (train-only fit), cyclical time encoding. ✅
- Spatial graph: Haversine distance + Gaussian-kernel edge weights + **k-NN fallback (≥3 neighbors)** + self-loops + normalized adjacency D̂^-½ Â D̂^-½. ✅
- Reported metrics (Student R² ≈ 94.5%, MAE ≈ 0.015, RMSE ≈ 0.027, normalized) are consistent with `logs/eval_reports/` and the model docs (~0.94). ✅
- Export pipeline **PyTorch → ONNX** (opset-17). ✅ (TFLite step is the unmet part — see A1.)
- Backend: **NestJS + PostgreSQL + Redis + Garage (S3)**, **JWT bearer auth + email OTP via Redis**, **Open-Meteo adapter**, **Nominatim geocoding**. ✅ (Appendix-B `app.module.ts`/`main.ts` match the repo.)
- Mobile: **Flutter**, **GetIt DI**, **feature-driven structure**, **JWT-secured REST**, **dynamic AQI dashboard**, **OpenStreetMap** integration, **health profile**, **trip planning**, **weather integration**. ✅ (Appendix-B `main.dart` matches the repo.)

---

## F. Recommended actions

Pick per item: **(I) Implement** to match the report, or **(R) Reword** the report to match reality.

| # | Gap | Suggested resolution |
|---|---|---|
| A1 | 43 KB TFLite on-device | **R** (preferred): state ONNX is the deployed artifact and TFLite/43 KB is future work. **I**: get INT8 TFLite conversion working (simplify GRU/LayerNorm) and bundle via `tflite_flutter`. |
| A2 | Model not integrated | **R**: move "inference module / on-device" claims to Future Scope (already partly there). **I**: serve ONNX from the backend or embed in app. |
| A3 | "24-hour forecasts" by model | **R**: say model = **next-hour**; 24h/daily UI = Open-Meteo. (Align Module 6 & Algorithm with §4.3.) |
| A4 | Offline support | **R**: remove/soften "offline support/caching". **I**: add a local cache (e.g. `hive`/`sqflite`) for last AQI + trips. |
| B1/B2 | Param counts & 43 KB | **R**: use **2,523,203 / 466,115 / 5.4×** everywhere; drop 285k/43k. |
| B3 | "INT8 Quantization" accuracy label | **R**: label the 94.48% as **distilled student (float/ONNX)**. |
| C1 | IQAir | **R**: "designed for provider swap (e.g. IQAir); Open-Meteo implemented." |
| C2 | Push alerts | **R** or **I**: implement FCM/APNs, or describe as settings/inbox only. |
| C3 | Route "predicted" AQI | **R**: "real-time AQI sampled along route." |
| C4 | "session caching" | **R**: "OTP state + AI-insight caching." |
| D1–D10 | Undocumented features | **I (docs)**: add these to §3.4 / results / screenshots — they are real and add value. |

---

### Bottom-line summary

- The **deep-learning model itself** (architecture, KD, preprocessing, graph, training, metrics, ONNX export) is **faithfully implemented and matches the report**. ✅
- The **"embedded / on-device / INT8 TFLite ~43 KB / integrated real-time inference"** narrative is the **main gap**: the quantized on-device model and its integration into the app/backend **do not currently exist** (the app/backend use Open-Meteo; only ONNX is exported). 🔴
- The report has **internal numeric inconsistencies** (285k/43k vs 2.52M/466k) that should be unified. 🔴
- **"Offline support"** and **"IQAir provider"** and **"push alerts"** are stated but not implemented. 🟠
- Conversely, the codebase contains **many shipped features the report omits** (profile, saved locations, archive/carbon, AI insights, regional/peaks, OSRM routing) — documenting them would make the report stronger. 🔵
