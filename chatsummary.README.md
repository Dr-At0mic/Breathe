# Breathe — Working Session Summary

> A portable summary of the analysis + planning session so you can pick up on your PC.
> **Read these in order:** `PROJECT_DOCUMENTATION.md` → `GAP_ANALYSIS.md` → `fix_implementation_plan.README.md`. This file ties them together and records decisions made in chat.

**Date:** Jun 11, 2026 · **Updated:** Jun 12, 2026

---

## 0. Progress update — Jun 12, 2026 (Phase 9.0/9.5 + Phase 1 shipped)

> Implementation began. See `IMPLEMENTATION_SUMMARY.md` (repo root) for the full
> build log, file inventory, and how to run it. Short version:

**✅ Phase 9.0 — dataset expanded 9 → 29 cities.** New ingestion
(`model/Teacher Student Training/scripts/build_cities.py`, `inv data-cities`)
builds per-city hourly CSVs from HuggingFace `rachitgoyell/vayu-raw` (29 cities,
2022-08→2025-11, µg/m³ pollutants + humidity) + Open-Meteo ERA5 temperature.
`config.yaml` updated (29 cities + lat/lon, `time_start 2022-08-05`,
`time_end 2024-12-31`, 2025 held out).

**✅ Retrained (teacher→student KD) on RTX 5070 Ti** with bf16 AMP + TF32.
Results — **Student (490k params): R² 0.950 test / 0.932 out-of-time 2025**;
Teacher (4.86M): 0.921 / 0.905. Both pass quality gates. (Note: a `lr=2e-3`
bump caused the teacher to diverge ~epoch 26; the best epoch-22 checkpoint was
preserved and used, and LR was reverted to the stable `1e-3`.)

**✅ Phase 9.5 — out-of-time validation** on never-seen 2025 data passed
(student R² 0.932; small 0.018 generalization gap).

**✅ Phase 1 — model now serves live predictions (server-side).** New
`model-serving/` microservice (FastAPI + ONNX Runtime) loads the student ONNX,
fetches a live 48h Open-Meteo window for all 29 cities, and returns next-hour
PM2.5/PM10/NO₂. NestJS `GET /v1/air-quality/predicted` rewired to return model
output (`source: "model"` + `modelVersion`), with the old heuristic kept as an
explicit `source: "heuristic_fallback"`. **Validated end-to-end on the real
stack** (Docker container + Postgres + Redis + backend): Delhi PM2.5 34→AQI 97,
Mumbai 24→AQI 77; nearest-city snap and fallback both confirmed. Training-parity
gate passed (ONNX vs torch Δ ≤ 3e-7).

**Status vs plan:** Phases **9.0, 9.5, 1 = DONE**. Next: **Phase 2** (on-device
ONNX in Flutter — the "embedded ML" claim). The mobile UI already shows model
forecasts via the rewired endpoint (no UI change needed for server-side). Other
pending work (Phase 3–8, 9.2+ multi-horizon) is separate features, not just UI.

---

## 1. What was produced this session (4 docs in repo root)

| File | What it is |
|---|---|
| `PROJECT_DOCUMENTATION.md` | Full implementation inventory of the whole repo — backend (NestJS), mobile (Flutter), ML model. Endpoints, entities, adapters, screens, model architecture, infra, env vars. |
| `GAP_ANALYSIS.md` | Report (`project report/BREATHE (4).pdf`) vs. actual code. Severity-tagged gaps, internal report inconsistencies, reverse gaps, recommended actions. |
| `fix_implementation_plan.README.md` | Production-readiness plan that closes every gap. 9 phases, architecture, dataset expansion, accuracy roadmap, hardware notes, unseen-data testing. |
| `chatsummary.README.md` | This file. |

---

## 2. The project in one paragraph

**Breathe** = 3 components: a **NestJS** modular-monolith backend (PostgreSQL + Redis + Garage S3 + Open-Meteo/Nominatim/OSRM/LLM), a **Flutter** mobile app (Home / Trips / Profile tabs), and a **PyTorch GCN-TransGRU** air-quality forecasting model (teacher→student knowledge distillation, ONNX export). 51 REST endpoints. The model forecasts next-hour PM2.5/PM10/NO₂ across 9 Indian cities.

---

## 3. The single most important finding

**(Original finding — now partially RESOLVED, see §0.)** The ML model was **NOT connected to the live system**. The app/backend served air quality from **Open-Meteo**, not the trained model; `GET /air-quality/predicted` was a **heuristic average**. As of Jun 12 this is **fixed server-side** (Phase 1): `/predicted` now returns real model output with a `source` field. The remaining unrealized piece is the **on-device/embedded** claim (TFLite ~43 KB) — addressed by **Phase 2** using ONNX Runtime on-device (TFLite stays infeasible due to LayerNorm/Transformer ops; only ONNX is used).

---

## 4. Key gaps (from `GAP_ANALYSIS.md`)

**🔴 Critical**
- TFLite on-device not working / not bundled.
- ML model not serving live predictions (Open-Meteo does the work).
- "Predicted AQI" is heuristic, not model output.
- Model predicts **next-hour only** (`forecast_steps: 1`), not the "24-hour forecast" the report's module/algorithm sections claim.
- Report **internal contradiction**: abstract says teacher ≈285k / student ≈43k (6.6×); Results Table 4.1 says **2,523,203 / 466,115 (5.4×)**. Code matches the **Results table**; the 285k/43k numbers are stale.
- "Offline support" claimed but absent (only auth tokens persist).

**🟠 / 🟡**
- IQAir provider named but not implemented (only Open-Meteo + stub).
- Push "alerts" — settings/token/inbox exist but **no push delivery**.
- Logout doesn't revoke tokens (`refreshTokenHash` unused).
- Trip edit screen is presentational only (no PATCH call).
- Carbon export is a stub PDF; mobile button is a no-op.
- Notification inbox endpoint exists but not surfaced (bell is no-op).
- Archive `co2AvoidedKg` hardcoded to 240; `/archive/journeys` `total` is page length.
- Help & Support empty; `ClientContextMiddleware` is dead code.

**🔵 Reverse gaps (built but NOT in the report):** profile/avatar, saved locations + AI insight tiles, journey archive + carbon export, LLM "Aura"/Gemini insights, regional comparison + peak windows, OSRM route scoring, home-bundle endpoint, notifications/config/help.

---

## 5. The fix plan (phases in `fix_implementation_plan.README.md`)

**Decisive decision: use ONNX Runtime (server + on-device), NOT TFLite.** TFLite fails on Transformer/LayerNorm/BiGRU ops; ONNX Runtime handles them and runs both server-side and on-device. ONNX already exists.

| Phase | Focus | Status |
|---|---|---|
| **1** 🔴 | ML inference **microservice** (FastAPI + ONNX Runtime) + window/scaler pipeline; rewire `/air-quality/predicted` to real model output | ✅ **DONE** (Jun 12) |
| **2** 🔴 | On-device ONNX Runtime in Flutter (the "embedded" claim) | ⏭️ next |
| **3** 🟠 | Real offline caching (hive/drift) + 48h-per-city buffer for on-device model | pending |
| **4** 🟠 | Backend: token revocation, real carbon PDF, computed CO₂, push delivery, consume/remove middleware, real help content | pending |
| **5** 🟡 | Mobile: wire trip edit, notification inbox UI, carbon export button, AI-fallback transparency | pending |
| **6** 🟢 | Hardening + MLOps (secrets, observability, CI, retraining loop, rate limiting/CORS) | pending |
| **7** 🟢 | **Admin portal** (React+Vite) + optional **web clone** of user app — same NestJS API | pending |
| **8** 🟢 | **Pollution-source geomapping** (external-data layer) | pending |
| **9** 🟢 | **Model accuracy & capability** upgrades (see §7) | 9.0 ✅, 9.5 ✅, rest pending |

---

## 6. Discussion answers (decisions recorded in chat)

**Offline — how it actually works (two mechanisms):**
- (a) **Data display** = cache last API responses (mostly Open-Meteo) → show with staleness badge. No model involved.
- (b) **On-device model** = real but constrained: **9 fixed cities only, full 9×48×14 tensor + training scalers, next-hour only**. NOT "save last location → predict 24h". Arbitrary-location offline = cached Open-Meteo.

**Admin dashboard (Phase 7):** doable on the same API with an `admin` role + guard. Be explicit about data sources:
- **Model** → only the 9-city PM2.5/PM10/NO₂ forecast.
- **Open-Meteo (free)** → weather (temp/humidity/wind) + other pollutants (O₃/SO₂/CO/CO₂). The model does NOT predict weather.
- **PostgreSQL** → user/trip/usage analytics.
- Free APIs: Open-Meteo (used), OpenAQ, WAQI/aqicn, IQAir (freemium).

**Web clone (Phase 7.3):** Flutter Web (reuse code, but swap `flutter_osm_plugin`→`flutter_map`, plugin friction) OR React+Vite (cleaner, more work). Recommendation: React+Vite for admin; Flutter Web first for a quick user clone.

**Pollution-source geomapping (Phase 8):** the **current model cannot do source attribution** (its graph is geographic proximity, not source→receptor). Build it as an **external-data layer**: Sentinel-5P (NO₂/SO₂/CO/aerosol), NASA FIRMS fires, OpenAQ, OSM, + wind-based "likely upwind source" heuristic — all labelled as observational/heuristic. Becomes *model-assisted* only after Phase 9 adds satellite features + station-level nodes.

---

## 7. Model improvement plan (Phase 9) — what we agreed

**Hardware (RTX 5070 Ti 16 GB / Ryzen 9 9000 / 32 GB):** GPU is **under-utilized** (teacher only ~2.5M params). Blackwell → CUDA 12.8 (`cu128`, already in `setup.ps1`). Can scale: ~30 city nodes (or hundreds of station nodes), bigger/deeper teacher, larger batch (64–128), mixed precision (AMP/bf16), ensembles — while keeping the **student compact** via KD. Constraint is data quality, not compute.

**9.0 — Expand 9 → ~30 cities (highest impact).** Latest free datasets found:
| Source | Cities | Range |
|---|---|---|
| CPCB via `Vonter/india-cpcb-aqi` (GitHub) | all CAAQMS stations | hourly, **to 2025** (primary/freshest) |
| `rachitgoyell/vayu-raw` (HuggingFace) | 29 (+277 daily) | 2015–2024 (clean `999` sentinel) |
| `AayuShen/AQI-Prediction` (GitHub) | 35 | 2020–2025 |
| Kaggle `rohanrao/air-quality-data-in-india` (already in cache) | 26 | 2015–2020 (base) |
| OpenAQ (API v3 + S3, free key) | global | full history (gap-fill) |
| Open-Meteo (no key) | global | AQ ~92 days (live) + ERA5 weather 1940→now |

Target **~30 cities** (stretch 35), national spread (N/S/E/W/NE). Strategy: base 2015–2020 (Kaggle/vayu) + extend 2021–2025 (CPCB/AayuShen/OpenAQ) → drop cities below a coverage threshold. Editing `config.yaml: data.cities` rebuilds graph + cache.

**Accuracy roadmap (ROI order):** 9.0 (more cities + data to 2025) → robust scaling/QA → weather + satellite features → multi-horizon head (real 24h forecasts) → GAT/learnable adjacency + station nodes → tuning/UQ/ensembles → **unseen-data evaluation as the gate**.

**9.5 — Unseen-data testing (to make results solid):**
1. **Out-of-time:** train 2015→2023, hold out **all of 2024–2025** as test.
2. **Leave-cities-out:** exclude some cities entirely from training, test on them.
3. **Live shadow test:** log live predictions vs next-hour ground truth post-deploy.
Gate: no test city/date in training; report physical-unit + AQI-category metrics, not just normalized R²; "better" must win on the **2024–2025 out-of-time** set.

> Honest note: pushing test-split R² past ~0.95 is low-value; the real win is closing the **test→live** gap.

---

## 8. Where we agreed to start

**Begin with the MODEL.** Suggested order when back at the PC:
1. **Phase 9.0** — build data ingestion for ~30 cities (CPCB/Vonter + AayuShen + OpenAQ on top of existing 2015–2020), clean `999` sentinel, apply coverage threshold, update `config.yaml`.
2. Verify pipeline rebuilds graph + cache on the bigger city set.
3. Retrain (robust scaling, leverage 5070 Ti: bigger batch + AMP + scaled teacher) → distill student.
4. Validate with Phase 9.5 unseen-data tests.
5. Then Phase 1 (serve the model) → Phase 2 (on-device).

**Have ready:** Kaggle API token (`~/.kaggle/kaggle.json`) + a free OpenAQ API key.

---

## 9. Quick repo facts (for reference)

- **Backend:** `backend/` — NestJS 10, modules: auth, user, location, air-quality, trips, routing, archive, content, config, notifications. Prefix `/v1`. Docker: Postgres + Redis + Garage (+ OSRM profile).
- **Mobile:** `mobile_app/` — Flutter, get_it DI, Dio, tabs Home/Trips/Profile (Profile = ArchiveScreen).
- **Model:** `model/Teacher Student Training/` — `config.yaml` (9 cities, W=48, F=14, forecast_steps=1), `main.py` pipeline, `tasks.py` (invoke), exports `student_air_quality.onnx`, checkpoints teacher/student `.pt`. Docs: `docs/MODEL_ARCHITECTURE_AND_FLOW.md`.
- **Report:** `project report/BREATHE (4).pdf` (87 pages).
