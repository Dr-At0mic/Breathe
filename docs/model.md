# GCN-TransGRU Model — Architecture, Evaluation & Live Predictions

Complete reference for the Breathe air-quality forecasting model: **student-29city-v1** (29 Indian cities, PM2.5 / PM10 / NO2).

Related: [architecture.md](./architecture.md) (system-wide) · [api-reference.md](./api-reference.md) (inference API)

---

## 1. Model architecture

The deployed **student** is a spatio-temporal graph network: per-timestep **GCN** over a city graph → **Transformer** → **BiGRU** → linear forecast head.

![GCN-TransGRU student architecture](./assets/model/architecture.png)

**What this diagram shows:** The end-to-end inference stack for `student-29city-v1`. Raw Open-Meteo data is assembled into a normalized `(1, 29, 48, 14)` tensor. Each hour passes through a 2-layer GCN that mixes information across geographically connected cities, then a Transformer and bidirectional GRU capture temporal patterns per city. The forecast head outputs three normalized pollutants (PM2.5, PM10, NO2), which are denormalized with `scalers.json`. The large **teacher** (~4.86M params) is used only during training; knowledge distillation produces the deployable **student** (~490k params). Adjacency is baked into the ONNX graph so runtime needs a single input tensor.

| Component | Student (deployed) | Teacher (training only) |
|-----------|-------------------|-------------------------|
| Input shape | `(1, 29, 48, 14)` normalized | Same |
| GCN | 32 → 32, 2 layers | 192 → 96, 2 layers |
| Transformer | d=64, 4 heads, 2 layers | d=192, 8 heads, 4 layers |
| GRU | hidden 96, 2 layers bi | hidden 320, 2 layers bi |
| Output | `(1, 29, 3)` PM2.5, PM10, NO2 | Same |
| Parameters | ~490k | ~4.86M |
| Export | ONNX (~1.5 MB), adjacency baked in | PyTorch checkpoint |

Implementation: `ml/training/src/models/gcn_transgru.py`  
Serving artifacts: `services/ml-serving/artifacts/`

### Input features (14)

| # | Feature | Source |
|---|---------|--------|
| 0–2 | PM2.5, PM10, NO2 | Open-Meteo / sensors |
| 3–5 | SO2, CO, O3 | Open-Meteo |
| 6–7 | temperature, humidity | Open-Meteo ERA5 |
| 8–13 | hour/dow/month sin/cos | Derived (Asia/Kolkata) |

Window **W = 48 hours** (two diurnal cycles). Normalization: per-city MinMax from training data (`scalers.json`).

---

## 2. Spatial graph

Cities are nodes; edges connect pairs within **1500 km** (Gaussian weight on haversine distance) plus **k=3** nearest-neighbor fallback for isolated nodes. Self-loops included. Adjacency is symmetric normalized **Â** and baked into the ONNX graph.

![29-city spatial graph](./assets/model/spatial_graph.png)

**What this diagram shows:** The **29 Indian cities** as GCN nodes and their connectivity. Edges link city pairs within **1500 km** (Gaussian weight on haversine distance) plus **k=3** nearest-neighbor links so isolated nodes still receive spatial context. Line thickness reflects edge weight. This graph is fixed at export time and embedded in the ONNX model.

---

## 3. Live inference flow

At runtime the model never sees the training CSVs. ml-serving (or mobile on-device ONNX) assembles a fresh window from **Open-Meteo** and applies the exact training scalers.

![Live inference data flow](./assets/model/inference_flow.png)

**What this diagram shows:** The **production data path** from external APIs to user-facing AQI. Open-Meteo supplies ~52 hours of air-quality and weather for all cities; the service builds a 48-step window, normalizes with training scalers, runs ONNX, denormalizes to µg/m³, and derives US EPA AQI and health copy. The 2-hour lag protocol (window ends at T−2h, predicts T−1h) matches the live evaluation in §5.

```
Open-Meteo (29 cities × 52h) → 48-step tensor → MinMax norm → ONNX → denormalize → AQI
```

---

## 4. Offline evaluation (training hold-outs)

Student model evaluated on **CPCB / vayu-raw CSV data** not used in gradient updates during the final training run. Training window ends **2024-12-31**; **2025** is a fully out-of-time slice.

![Offline R² comparison](./assets/model/offline_r2.png)

**What this chart shows:** **R² by pollutant** on two rigorous offline splits. Blue bars = chronological 15% held-out test (within the training window). Orange bars = **2025 only** (never seen during fitting). High R² on both splits indicates the student generalizes across time and geography on historical sensor data. Full JSON: [`offline_metrics.json`](./assets/model/offline_metrics.json).

| Split | PM2.5 R² | PM10 R² | NO2 R² | Overall R² |
|-------|----------|---------|--------|------------|
| Held-out test (chronological 15%) | 0.954 | 0.911 | 0.972 | **0.945** |
| Out-of-time 2025 (never in training) | 0.912 | 0.910 | 0.959 | **0.927** |

**Parity gate:** ONNX vs PyTorch max absolute error ≈ **4×10⁻⁷** (`inv parity`).

Reproduce offline eval and **additional training plots** (residuals, confusion matrices, PDF reports):

```bash
cd ml/training
inv test-external          # out-of-time 2025 → logs/eval_reports/*.pdf
inv test --model student   # held-out test + PNG plots in logs/plots/
python scripts/test_model.py
```

After training, `inv train` also writes loss curves and R² epoch plots to `ml/training/logs/plots/`.

---

## 5. Real-time evaluation (Open-Meteo — not training data)

This is the **production sanity check**: compare live model output against **current** Open-Meteo readings across all 29 cities (not CPCB CSVs). Protocol:

1. Fetch live hourly air + weather (last ~52 h).
2. Build input window whose **last row is T−2h** (2-hour publication lag).
3. Model predicts **T−1h** (one-step ahead).
4. Compare to Open-Meteo at **T** (current hour) and to aligned **T−1h** (fair baseline).

![Live accuracy metrics](./assets/model/live_accuracy.png)

**What this chart shows:** **MAE** (left) and **R²** (right) per pollutant when the model’s T−1h prediction is compared to Open-Meteo at the **current** hour across all 29 cities. This is a stricter operational test than offline CSV eval because it uses live APIs and includes publication lag.

### Latest run (auto-generated — `npm run ml:doc-assets`)

| Field | Value |
|-------|-------|
| Evaluated at | 2026-06-15T10:35 UTC |
| Model version | student-29city-v1 |
| Input window ends | 2026-06-15T08:00 |
| Model predicts for | 2026-06-15T09:00 |
| Compared to current hour | 2026-06-15T10:00 |

**vs current Open-Meteo (29 cities each pollutant):**

| Pollutant | MAE (µg/m³) | RMSE | R² | MAPE |
|-----------|-------------|------|-----|------|
| PM2.5 | 3.85 | 6.15 | 0.965 | 10.7% |
| PM10 | 25.00 | 59.50 | 0.851 | 23.5% |
| NO2 | 2.02 | 2.87 | 0.821 | 56.9% |
| **Overall** | **10.29** | **34.58** | **0.876** | **30.4%** |

**Fair 1-step baseline (pred T−1h vs actual T−1h):** PM2.5 R²=0.954 · PM10 R²=0.858 · NO2 R²=0.973

Full per-city JSON: [`live_eval_report.json`](./assets/model/live_eval_report.json)

### PM2.5 prediction quality (all cities)

![Predicted vs actual PM2.5](./assets/model/prediction_scatter_pm25.png)

**What this chart shows:** Each point is one city. X-axis = Open-Meteo PM2.5 at the current hour; Y-axis = model prediction for T−1h. Points near the red dashed line are accurate; scatter above/below indicates lag on rapid spikes. High-pollution NCR cities (Delhi, Gurugram, Lucknow) cluster in the upper-right — the model tracks magnitude but can under-predict sudden peaks.

---

## 6. Live forecast snapshot

Current model output for all 29 cities (physical units, from Open-Meteo window at generation time).

![PM2.5 geographic distribution](./assets/model/pm25_map.png)

**What this map shows:** Bubble **size and color** encode predicted PM2.5 (µg/m³) at each city’s coordinates. Darker/larger bubbles = higher pollution. Useful for verifying spatial coherence (e.g. NCR cluster vs coastal cities).

![Top cities by predicted PM2.5](./assets/model/forecast_top_cities.png)

**What this chart shows:** Side-by-side bars for the **top 12 cities** by model-predicted PM2.5 vs Open-Meteo **current** readings. Validates that the live snapshot is plausible and highlights where model and API disagree.

### Sample predictions (µg/m³)

| City | PM2.5 | PM10 | NO2 | Notes |
|------|-------|------|-----|-------|
| Gurugram | 121.4 | 436.9 | 22.0 | Highest PM2.5 in snapshot |
| Delhi | 104.3 | 389.7 | 16.9 | NCR cluster |
| Lucknow | 83.1 | 357.8 | 7.5 | |
| Bengaluru | 17.4 | 31.8 | 3.0 | Lower tier |
| Mumbai | 15.8 | 44.7 | 2.9 | Coastal |

Full snapshot: [`live_forecast_snapshot.json`](./assets/model/live_forecast_snapshot.json)  
As-of: **2026-06-15T10:00** (IST-aligned Open-Meteo window)

---

## 7. How to regenerate all visualizations & metrics

From repo root (requires `npm run ml:install` once + network for Open-Meteo):

```bash
npm run ml:doc-assets
```

This runs `services/ml-serving/scripts/generate_doc_assets.py` and writes **committed** assets under `docs/assets/model/`:

| File | Content |
|------|---------|
| `architecture.png` | GCN-TransGRU block diagram |
| `spatial_graph.png` | 29-city GCN graph map |
| `offline_r2.png` | Training hold-out R² bars |
| `offline_metrics.json` | Offline R² JSON (CPCB hold-outs) |
| `inference_flow.png` | Live data pipeline |
| `live_accuracy.png` | Real-time MAE / R² chart |
| `prediction_scatter_pm25.png` | Pred vs actual scatter (29 cities) |
| `forecast_top_cities.png` | Top-12 PM2.5 bar chart |
| `pm25_map.png` | Geographic PM2.5 bubbles |
| `live_eval_report.json` | Full live accuracy JSON |
| `live_forecast_snapshot.json` | All-city forecast JSON |
| `manifest.json` | Generation metadata |

**Training pipeline plots** (when `ml/training/data/raw/` CSVs exist):

```bash
cd ml/training
inv data-cities && inv train-student
inv test --model student    # R² bars, residuals, confusion matrices → logs/
inv test-external           # 2025 out-of-time PDF report
```

Manual live accuracy only (no PNG regeneration):

```bash
npm run ml:accuracy
# or GET http://localhost:8500/evaluate/live-2h
```

Admin dashboard also surfaces live accuracy at `/` and drift at `/ml-ops`.

---

## 8. Training pipeline (summary)

```bash
cd ml/training
inv data-cities && inv train-teacher && inv train-student
inv export-serving && inv parity
```

| Step | Output |
|------|--------|
| `train-teacher` | `checkpoints/teacher_best.pt` |
| `train-student` | `checkpoints/student_best.pt` (KD from teacher) |
| `export-serving` | `services/ml-serving/artifacts/*.onnx` + scalers + metadata |
| `parity` | Fails CI if ONNX ≠ PyTorch |

Config: `ml/training/config.yaml` · Details: [ml/training/README.md](../ml/training/README.md)

---

## 9. Deployment surfaces

| Surface | Path | Notes |
|---------|------|-------|
| ml-serving | `GET /forecast`, `POST /infer` | Server-side ONNX |
| NestJS API | `GET /v1/air-quality/predicted` | Model-first, Redis cache |
| Flutter mobile | `OnDeviceMlService` | Bundled ONNX, `source: on_device` |
| Admin | `GET /v1/admin/ml/*` | Graph, forecast, drift |

---

## 10. Honest caveats

- **Live eval uses Open-Meteo**, not CPCB ground stations — good for operational drift checks, not regulatory certification.
- **T−2h lag protocol** means “vs current” is stricter than aligned 1-step; both are reported.
- **TFLite INT8** export fails on this architecture; deployment is **ONNX** only.
- **Offline R²** on curated test splits will be higher than live Open-Meteo checks — both are reported here intentionally.

Regenerate this page’s charts after retraining or before thesis submission: `npm run ml:doc-assets`.
