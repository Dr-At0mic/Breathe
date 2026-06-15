# Breathe ML Training

PyTorch pipeline: **teacher GCN-TransGRU** → knowledge distillation → **student** → ONNX export for `services/ml-serving`.

**29 cities** · window **W=48** · **14 features** · targets PM2.5, PM10, NO2

## Quick start

```bash
cd ml/training
python -m venv .venv
.venv\Scripts\activate          # Windows
pip install -r requirements.txt
```

```bash
inv data-cities                 # Build 29-city CSVs from vayu-raw + ERA5
inv train-teacher               # Large teacher (~4.86M params)
inv train-student               # KD student (~490k params)
inv test-external               # Out-of-time eval (2025 holdout)
inv export-serving              # → services/ml-serving/artifacts/
inv parity                      # ONNX vs PyTorch gate
```

Config: `config.yaml` · Orchestration: `tasks.py` (Invoke)

## Layout

```
ml/training/
├── config.yaml           # Hyperparameters (teacher, student, KD, graph)
├── tasks.py              # Invoke tasks
├── src/
│   ├── models/gcn_transgru.py
│   ├── training/         # train_teacher, train_student
│   ├── export/           # ONNX export for serving
│   └── data/             # preprocessing, graph, dataset
├── data/raw/             # Per-city CSVs (generated)
├── checkpoints/          # Best weights (gitignored)
└── exports/              # Local export staging (gitignored)
```

## Model summary

| | Teacher | Student (deployed) |
|---|---------|-------------------|
| GCN | 192/96, 2 layers | 32/32, 2 layers |
| Transformer | d=192, 8 heads, 4 layers | d=64, 4 heads, 2 layers |
| GRU | hidden 320, 2 layers | hidden 96, 2 layers |
| KD | — | T=2, α=β=0.5, 120 epochs |

Serving version: `student-29city-v1` in `services/ml-serving/artifacts/model_metadata.json`.

## Results (reference)

| Metric | Held-out test | Out-of-time 2025 |
|--------|---------------|------------------|
| Overall R² | 0.945 | 0.927 |

## Docs

- [**Model guide**](../../docs/model.md) — visualizations, offline metrics, **live Open-Meteo testing**, prediction reports
- [Architecture](../../docs/architecture.md) — full ML → serving → API flow
- [ML serving README](../../services/ml-serving/README.md) — inference contract
- [Environment](../../docs/environment.md) — training paths, artifact locations

Regenerate charts and live eval reports (committed under `docs/assets/model/`):

```bash
npm run ml:doc-assets    # from repo root — PNGs + live_eval_report.json + offline_metrics.json
```

Additional training-only plots (residuals, PDF reports) when CSVs exist:

```bash
inv test --model student   # → ml/training/logs/plots/
inv test-external          # → ml/training/logs/eval_reports/
```

> TFLite INT8 export is not supported for this architecture; deployment uses **ONNX** (server + mobile).
