# GCN-TransGRU Model — Architecture, Evaluation & Live Predictions

Complete reference for the Breathe air-quality forecasting model: **student-29city-v1** (29 Indian cities, PM2.5 / PM10 / NO2).

Related: [architecture.md](./architecture.md) (system-wide) · [api-reference.md](./api-reference.md) (inference API)

---

## 1. Model architecture

The deployed **student** is a spatio-temporal graph network: per-timestep **GCN** over a city graph → **Transformer** → **BiGRU** → linear forecast head.

![GCN-TransGRU student architecture](./assets/model/architecture.png)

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

---

## 3. Live inference flow

At runtime the model never sees the training CSVs. ml-serving (or mobile on-device ONNX) assembles a fresh window from **Open-Meteo** and applies the exact training scalers.

![Live inference data flow](./assets/model/inference_flow.png)

```
Open-Meteo (29 cities × 52h) → 48-step tensor → MinMax norm → ONNX → denormalize → AQI
```

---

## 4. Offline evaluation (training hold-outs)

Student model evaluated on data **not used in gradient updates** during the final training run. Training window ends **2024-12-31**; **2025** is a fully out-of-time slice.

![Offline R² comparison](./assets/model/offline_r2.png)

| Split | PM2.5 R² | PM10 R² | NO2 R² | Overall R² |
|-------|----------|---------|--------|------------|
| Held-out test (chronological 15%) | 0.954 | 0.911 | 0.972 | **0.945** |
| Out-of-time 2025 (never in training) | 0.912 | 0.910 | 0.959 | **0.927** |

**Parity gate:** ONNX vs PyTorch max absolute error ≈ **4×10⁻⁷** (`inv parity`).

Reproduce offline eval:

```bash
cd ml/training
inv test-external          # out-of-time 2025
python scripts/test_model.py   # held-out test + PDF report under logs/eval_reports/
```

---

## 5. Real-time evaluation (Open-Meteo — not training data)

This is the **production sanity check**: compare live model output against **current** Open-Meteo readings across all 29 cities. Protocol:

1. Fetch live hourly air + weather (last ~52 h).
2. Build input window whose **last row is T−2h** (2-hour publication lag).
3. Model predicts **T−1h** (one-step ahead).
4. Compare to Open-Meteo at **T** (current hour) and to aligned **T−1h** (fair baseline).

![Live accuracy metrics](./assets/model/live_accuracy.png)

### Latest run (auto-generated)

| Field | Value |
|-------|-------|
| Evaluated at | 2026-06-14T22:59 UTC |
| Model version | student-29city-v1 |
| Input window ends | 2026-06-14T20:00 |
| Model predicts for | 2026-06-14T21:00 |
| Compared to current hour | 2026-06-14T22:00 |

**vs current Open-Meteo (29 cities each pollutant):**

| Pollutant | MAE (µg/m³) | RMSE | R² | MAPE |
|-----------|-------------|------|-----|------|
| PM2.5 | 6.99 | 10.85 | 0.892 | 14.6% |
| PM10 | 10.61 | 19.91 | 0.960 | 12.9% |
| NO2 | 3.26 | 5.15 | 0.917 | 19.9% |
| **Overall** | **6.95** | **13.42** | **0.958** | **15.8%** |

**Fair 1-step baseline (pred T−1h vs actual T−1h):** PM2.5 R²=0.898 · PM10 R²=0.938 · NO2 R²=0.981

Full per-city JSON: [`live_eval_report.json`](./assets/model/live_eval_report.json)

### PM2.5 prediction quality (all cities)

![Predicted vs actual PM2.5](./assets/model/prediction_scatter_pm25.png)

High-pollution cities (Delhi, Gurugram, Lucknow, Patna) appear in the upper-right; the model tracks magnitude with some lag on rapid spikes.

---

## 6. Live forecast snapshot

Current model output for all 29 cities (physical units, from Open-Meteo window at generation time).

![PM2.5 geographic distribution](./assets/model/pm25_map.png)

![Top cities by predicted PM2.5](./assets/model/forecast_top_cities.png)

### Sample predictions (µg/m³)

| City | PM2.5 | PM10 | NO2 | Notes |
|------|-------|------|-----|-------|
| Delhi | 104.3 | 388.8 | 63.5 | Highest PM2.5 in snapshot |
| Gurugram | 91.9 | 337.5 | 70.3 | NCR cluster |
| Lucknow | 84.4 | 291.1 | 20.6 | |
| Patna | 69.2 | 133.5 | 39.7 | |
| Mumbai | 15.8 | 40.8 | 7.0 | Coastal, lower PM2.5 |
| Bengaluru | 10.1 | 16.3 | 18.9 | |

Full snapshot: [`live_forecast_snapshot.json`](./assets/model/live_forecast_snapshot.json)  
As-of: **2026-06-14T22:00** (IST-aligned Open-Meteo window)

---

## 7. How to regenerate assets

From repo root (requires ml-serving venv + network for Open-Meteo):

```bash
npm run ml:doc-assets
```

This runs `services/ml-serving/scripts/generate_doc_assets.py` and writes:

| File | Content |
|------|---------|
| `architecture.png` | Block diagram |
| `spatial_graph.png` | 29-city GCN graph map |
| `offline_r2.png` | Training hold-out R² bars |
| `inference_flow.png` | Live data pipeline |
| `live_accuracy.png` | Real-time MAE / R² chart |
| `prediction_scatter_pm25.png` | Pred vs actual scatter |
| `forecast_top_cities.png` | Top-12 PM2.5 bar chart |
| `pm25_map.png` | Geographic PM2.5 bubbles |
| `live_eval_report.json` | Full accuracy JSON |
| `live_forecast_snapshot.json` | All-city forecast JSON |
| `manifest.json` | Generation metadata |

Manual accuracy only:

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
