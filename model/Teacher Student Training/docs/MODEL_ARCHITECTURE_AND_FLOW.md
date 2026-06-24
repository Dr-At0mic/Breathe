# Model Architecture and End-to-End Flow

This document describes the **Breathe** Phase-1 air-quality forecasting pipeline: what components are combined, how data moves through the system, how the **GCN-TRANSGRU** teacher and student models work, and how training, evaluation, and export fit together.

**Project root:** `model/Teacher Student Training/`

---

## Table of contents

1. [Purpose and design goals](#1-purpose-and-design-goals)
2. [High-level system overview](#2-high-level-system-overview)
3. [Techniques combined in this pipeline](#3-techniques-combined-in-this-pipeline)
4. [Data pipeline](#4-data-pipeline)
5. [Spatial graph (multi-city)](#5-spatial-graph-multi-city)
6. [Model architecture: GCN-TRANSGRU](#6-model-architecture-gcn-transgru)
7. [Teacher vs student](#7-teacher-vs-student)
8. [Knowledge distillation](#8-knowledge-distillation)
9. [Training flow](#9-training-flow)
10. [Evaluation and reporting](#10-evaluation-and-reporting)
11. [Export and deployment](#11-export-and-deployment)
12. [Inference (`predict.py`)](#12-inference-predictpy)
13. [Configuration reference](#13-configuration-reference)
14. [Project layout and entry points](#14-project-layout-and-entry-points)
15. [Operational commands](#15-operational-commands)
16. [Known limitations and real-time caveats](#16-known-limitations-and-real-time-caveats)

---

## 1. Purpose and design goals

The system forecasts **next-hour** concentrations of three pollutants—**PM2.5**, **PM10**, and **NO2**—simultaneously across **nine Indian cities**, using:

- **Real hourly CPCB-style data** (one CSV per city under `data/raw/`), when available
- **Spatial context** via a graph over cities (pollution and weather propagate regionally)
- **Temporal context** via a 48-hour input window (two full diurnal cycles)
- A **large teacher** model for accuracy, then a **compact student** via **knowledge distillation** for mobile/edge deployment

**Phase-1 prediction horizon:** one step ahead (`forecast_steps: 1`). Config also lists longer horizons (`24`–`144` hours) for future work; the current head outputs a single timestep.

**Typical held-out test performance** (normalised space, chronological 15% test split): R² ≈ **0.94** for both teacher and student after full training on 2015–2020 data (exact numbers depend on cache and config hash).

---

## 2. High-level system overview

```mermaid
flowchart TB
    subgraph ingest [Data ingest]
        Kaggle[Kaggle / manual CSVs]
        Raw[data/raw/*.csv]
        Kaggle --> Raw
    end

    subgraph prep [Preprocessing]
        Outliers[Z-score outlier removal]
        Temporal[Cyclical time features]
        Align[Cross-city time alignment]
        Scale[Per-city MinMax — train only]
        Windows[Sliding windows W=48]
        Split[Chronological 70/15/15]
        Raw --> Outliers --> Temporal --> Align --> Scale --> Windows --> Split
        Cache[(data/cache/preprocessed_*.pkl)]
        Split --> Cache
    end

    subgraph graph [Spatial graph]
        Haversine[Haversine distances]
        Edges[Threshold + k-NN edges]
        Adj[Normalised adjacency D^-½ Â D^-½]
        Haversine --> Edges --> Adj
    end

    subgraph train [Training]
        Teacher[Teacher GCN-TRANSGRU]
        KD[Knowledge distillation]
        Student[Student GCN-TRANSGRU]
        Teacher --> KD --> Student
        CKPT_T[(checkpoints/teacher_best.pt)]
        CKPT_S[(checkpoints/student_best.pt)]
        Teacher --> CKPT_T
        Student --> CKPT_S
    end

    subgraph eval [Evaluation]
        Test[scripts/test_model.py]
        PDF[PDF + PNG reports]
        TB[TensorBoard]
        Test --> PDF
    end

    subgraph deploy [Deployment]
        ONNX[exports/student_air_quality.onnx]
        TFLite[exports/student_air_quality.tflite]
        Student --> ONNX
        ONNX -.->|optional| TFLite
    end

    Cache --> graph
    Cache --> train
    Adj --> train
    CKPT_S --> eval
    CKPT_S --> deploy
```

**Orchestrators:**

| Entry point | Role |
|-------------|------|
| `main.py` | Full pipeline: preprocess → graph → train teacher → KD student → eval → export → plots |
| `tasks.py` (`inv …`) | User-facing tasks: `setup`, `data`, `train`, `test`, `export`, `predict`, etc. |
| `scripts/test_model.py` | Held-out test evaluation + PDF/PNG reports |
| `scripts/export_only.py` | Export student checkpoint without retraining |
| `predict.py` | Interactive / CSV / manual inference |

---

## 3. Techniques combined in this pipeline

| Technique | Where | Why |
|-----------|--------|-----|
| **Graph Convolutional Network (GCN)** | `src/models/gcn_transgru.py` | Propagate information between cities at each timestep; capture regional pollution patterns |
| **Transformer encoder** | `TRANSGRUBlock` | Long-range temporal dependencies within the 48-hour window (attention over timesteps) |
| **Bidirectional GRU** | `TRANSGRUBlock` | Smooth sequential encoding; final state summarizes past and future context in the window |
| **Sinusoidal positional encoding** | `PositionalEncoding` | Give the transformer explicit order of hours in the window |
| **Per-timestep spatial encoding** | Teacher/student forward | GCN runs at **every** hour in the window, not only on the last step—spatial context evolves with time |
| **Feature fusion** | `torch.cat([x, gcn_out], dim=-1)` | Concatenate raw node features with GCN embeddings before the temporal block |
| **MinMax scaling (per city)** | `preprocessing.py` | Map sensors to [0, 1]; scalers fit on **train split only** to avoid leakage |
| **Rolling Z-score outlier handling** | `zscore_outlier_removal` | Robustness to bad sensor readings |
| **Cyclical time encoding** | `add_temporal_features` | Hour, day-of-week, month as sin/cos (no arbitrary ordinality) |
| **Knowledge distillation (regression)** | `kd_loss.py` | Compress teacher into student while matching logits and hidden representations |
| **Weighted Huber loss** | `train_teacher.py` | Balance PM2.5 / PM10 / NO2 contribution (inverse-variance weights from train set) |
| **Early stopping + cosine LR** | Teacher & student training | Stable convergence; best checkpoint by validation loss |
| **ONNX export** | `tflite_exporter.py` | Cross-platform inference (Flutter server, ONNX Runtime) |
| **INT8 PTQ (optional)** | TFLite path | Smaller mobile model; conversion can fail on complex GRU/LayerNorm ops |

There is **no** `torch_geometric` dependency: GCN is implemented with dense batched adjacency multiply (`torch.bmm`).

---

## 4. Data pipeline

Implementation: `src/data/preprocessing.py`, orchestrated by `run_preprocessing()`.

### 4.1 Raw inputs

- **Location:** `data/raw/<city>.csv` (lowercase city name)
- **Expected columns:** `datetime` (or aliases), plus  
  `PM2.5`, `PM10`, `NO2`, `SO2`, `CO`, `O3`, `temperature`, `humidity`
- **Source:** Kaggle CPCB-style datasets via `inv data`, or manual placement
- **Fallback:** If a city CSV is missing, `generate_synthetic_data()` fills that city (logged as synthetic)

### 4.2 Preprocessing steps (in order)

```
Raw CSV per city
    → Resample to 1 h, forward-fill short gaps (≤3 h)
    → Slice by config time_start / time_end
    → Z-score outlier removal (rolling window 168 h, threshold 3.5σ)
    → Interpolate gaps ≤6 h, clip negatives
    → Add temporal features (6 columns)
    → Align all cities to common [start, end] intersection
    → Fit MinMaxScaler per city on TRAIN rows only
    → Transform all splits with frozen scalers
    → Sliding windows (W=48) → predict hour W+1 targets
    → Chronological train 70% / val 15% / test 15%
    → Pickle cache: data/cache/preprocessed_<config_hash>.pkl
```

### 4.3 Feature and target tensors

| Symbol | Shape (per batch item) | Description |
|--------|------------------------|-------------|
| **B** | batch size (e.g. 32) | Number of window samples |
| **C** | 9 | Cities (graph nodes) |
| **W** | 48 | Input timesteps (`data.window_size`) |
| **F** | 14 | Features per timestep per city |
| **P** | 3 | Targets: PM2.5, PM10, NO2 |

**14 input features (F):**

| Index | Columns |
|-------|---------|
| 0–7 | `PM2.5`, `PM10`, `NO2`, `SO2`, `CO`, `O3`, `temperature`, `humidity` |
| 8–13 | `hour_sin`, `hour_cos`, `dow_sin`, `dow_cos`, `month_sin`, `month_cos` |

**3 targets (P):** subset of pollutants at the **next** hour after the window.

### 4.4 Train / validation / test split

- **Chronological only**—no random shuffling across time for splitting
- **Train:** earliest 70% of windows per city (after alignment)
- **Val:** next 15%
- **Test:** last 15% (used by `inv test` and never for gradient updates during training)

Changing `config.yaml` (`window_size`, `time_end`, city list, ratios) changes the cache hash; delete `data/cache/preprocessed_*.pkl` to force rebuild.

### 4.5 DataLoader batch shape

`MultiCityDataset` (`src/data/dataset.py`) returns:

- `X_batch`: `(B, C, W, F)`
- `y_batch`: `(B, C, P)`

All cities in a sample share the **same window index** after time alignment (required for coherent GCN batches).

---

## 5. Spatial graph (multi-city)

Implementation: `src/data/graph_builder.py`.

### 5.1 Nodes and edges

- **Nodes:** 9 cities from `config.yaml` (`data.cities`) with lat/lon
- **Edges:**
  1. Connect city *i* → *j* if haversine distance ≤ `graph.distance_threshold_km` (default **1500 km**)
  2. **k-NN fallback:** each node gets at least `top_k_neighbors` (default **3**) edges by nearest distance
  3. **Self-loops** optional (`self_loops: true`)

### 5.2 Edge weights

Gaussian kernel on distance:

\[
w_{ij} = \exp\left(-\frac{d_{ij}^2}{2\sigma^2}\right), \quad \sigma = \text{mean of non-zero distances}
\]

### 5.3 Normalised adjacency for GCN

`build_normalised_adj()` produces dense **Â_norm** = D̂^{-1/2} Â D̂^{-1/2} of shape `(C, C)`, shared across the batch and fixed at inference.

Typical graph: **9 nodes, ~63 directed edges** (with self-loops), logged by `city_graph_summary()`.

---

## 6. Model architecture: GCN-TRANSGRU

Implementation: `src/models/gcn_transgru.py`.

### 6.1 Data flow (single forward pass)

```
INPUT  x : (B, C, W, F)
         adj : (C, C)

FOR each timestep t in 0..W-1:
    x_t = x[:, :, t, :]           → reshape to (B*W, C, F) batched over all t
    gcn_out_t = GCNEncoder(x_t, adj)   → (B*W, C, gcn_out_channels)

gcn_out : (B, C, W, gcn_out_channels)
x_cat   = concat(x, gcn_out, dim=-1)   → (B, C, W, F + gcn_out)

FOR each city c (flattened as B*C sequences):
    seq = x_cat[:, c, :, :]       → (B*C, W, F + gcn_out)
    h   = TRANSGRUBlock(seq)      → (B*C, 2 * gru_hidden)

hidden_bc : (B, C, 2 * gru_hidden)
logits    = ForecastHead(hidden_bc) → (B, C, P)
```

### 6.2 GCN encoder

- Stack of `gcn_num_layers` (default **2**) `GCNConvLayer` + `BatchNorm1d` + **GELU** + dropout
- Update rule per layer: `H' = GELU(BN(Â_norm @ H @ W + b))`
- Operates on **all cities at once** for each timestep slice

### 6.3 TRANSGRU block (per city sequence)

| Stage | Details |
|-------|---------|
| Input projection | Linear to `d_model` if needed |
| Positional encoding | Sinusoidal, max_len 512 |
| Transformer encoder | `num_layers`, `nhead`, `dim_feedforward`, GELU, **norm_first=True** |
| BiGRU | `num_layers`, `hidden_size`; output = concat(last forward, last backward) |

Output dimension per city: **`2 × gru_hidden_size`**.

### 6.4 Forecast head

```
Linear(hidden → hidden/2) → GELU → Dropout(0.1) → Linear(hidden/2 → P)
```

Applied per city on the GRU summary vector.

### 6.6 Forward API

Both models return:

```python
logits, hidden_rep = model(x, adj)
# logits:     (B, C, P)
# hidden_rep: (B, C, H)  — teacher: native BiGRU size; student: projected for KD
```

---

## 7. Teacher vs student

Configured in `config.yaml` under `teacher_model` and `student_model`.

| Component | Teacher (typical) | Student (typical) |
|-----------|-------------------|-------------------|
| GCN hidden / out | 128 / 64 | 32 / 32 |
| Transformer `d_model` | 128 | 64 |
| Transformer layers / heads | 3 / 8 | 2 / 4 |
| FFN dim | 512 | 192 |
| GRU hidden | 256 | 96 |
| GRU layers | 2 | 2 |
| **Parameters** | ~1.8M+ (run `inv params`) | ~466K (example from trained run) |
| **Compression** | — | ~4× smaller vs teacher |

The student shares the **same input layout** (`F=14`, `W=48`, `C=9`) and graph `adj` as the teacher.

**Student-only:** `kd_proj` linear layer maps student hidden size → teacher hidden size for representation distillation.

---

## 8. Knowledge distillation

Implementation: `src/models/kd_loss.py`, training loop in `src/training/train_student.py`.

### 8.1 Loss formulation (regression)

Unlike classification KD (Hinton softmax + temperature), this pipeline uses **MSE** on continuous pollutants:

```
L_total = β · L_hard + α · L_kd

L_hard  = MSE(student_logits, ground_truth)

L_kd    = (1 - ρ) · L_logit + ρ · L_rep

L_logit = MSE(student_logits, teacher_logits.detach())
L_rep   = MSE(student_hidden_proj, teacher_hidden.detach())
```

Default weights from config (`knowledge_distillation`):

| Parameter | Default | Meaning |
|-----------|---------|---------|
| `alpha` | 0.5 | Weight on KD term |
| `beta` | 0.5 | Weight on hard label term (`α + β = 1`) |
| `rep_weight` (ρ) | 0.3 | Fraction of KD from hidden-state matching |
| `temperature` | 2.0 | API compatibility only; **not used** in MSE mode |
| `kd_epochs` | 120 | Student training epochs |
| `kd_lr` | 3e-4 | Student learning rate |

Teacher weights are **frozen** during KD.

---

## 9. Training flow

### 9.1 Teacher (`train_teacher.py`)

1. **Loss:** `WeightedHuberLoss` with per-target weights (inverse std from train targets)
2. **Optimizer:** Adam + weight decay
3. **Scheduler:** linear warmup (`warmup_epochs`) then cosine annealing
4. **Regularisation:** gradient clip (`gradient_clip: 1.0`), dropout in GCN/transformer/GRU/head
5. **Early stopping:** on validation loss (`patience: 15`)
6. **Checkpoint:** best `checkpoints/teacher_best.pt` (model state, epoch, val loss)
7. **Logging:** TensorBoard `logs/teacher/`; per-epoch train/val **R²** → `logs/plots/teacher_r2_curve.png`
8. **Epoch metric:** `epoch_r2_score()` on train and val loaders

### 9.2 Student KD (`train_student.py`)

1. Load trained teacher; freeze parameters
2. Same dataloaders and `adj` as teacher
3. **Loss:** `KDLoss` as above; validation uses plain MSE on student vs targets
4. **Checkpoint:** `checkpoints/student_best.pt`
5. **Logging:** TensorBoard `logs/student_kd/`; R² curve → `logs/plots/student_r2_curve.png`

### 9.3 Full pipeline sequence (`main.py`)

```
1. load config, seed, device, dirs
2. load raw CSVs → run_preprocessing()
3. build_graph() → build_normalised_adj()
4. build_dataloaders()
5. compute per-target loss weights
6. train_teacher()  [or load checkpoint if --skip-teacher]
7. evaluate teacher on test_loader
8. train_student_kd()  [or load if --skip-student]
9. evaluate student on test_loader
10. export ONNX → TFLite  [unless --skip-export]
11. optional visualisations → logs/plots/
```

### 9.4 What “accuracy” means here

- Primary metric: **R²** in **normalised** [0, 1] target space on the chronological test split
- R² ≈ 0.945 → model explains ~94.5% of variance on held-out windows
- Physical-unit metrics (µg/m³) are computed via `inverse_transform_targets()` for reporting and AQI confusion matrices
- **Quality gates** in `test_model.py`: R² ≥ 0.50 and MAE ≤ 0.20 (normalised)

---

## 10. Evaluation and reporting

### 10.1 `inv test` (`scripts/test_model.py`)

- Uses **only** the test DataLoader (real data if CSVs exist)
- Evaluates teacher and/or student; prints tables; exit code 1 if gates fail
- **Outputs** under `logs/eval_reports/`:
  - `eval_report_<timestamp>.pdf` — metrics, parity plots, sample table, **PM2.5 AQI confusion matrix** pages
  - `residuals_<model>.png` — residual histograms per pollutant
  - `confusion_matrix_pm25_<model>.png` — Indian AQI category CM (physical µg/m³)
  - `r2_per_pollutant.png` — bar chart when both models run

### 10.2 AQI confusion matrix

`src/utils/aqi_bins.py` maps PM2.5 (µg/m³) to **Indian NAQI** categories (Good → Hazardous). Used for interpretability, not training loss.

### 10.3 Post-training / out-of-time eval

`inv test-external` evaluates rows **after** the training cutoff (`evaluation.post_training_slice_start`, default 2021-01-01) to measure temporal drift without training on those dates.

### 10.4 TensorBoard

```powershell
inv tensorboard
# or: tensorboard --logdir logs
```

Scalars include losses, learning rate, and R² (%).

---

## 11. Export and deployment

Implementation: `src/export/tflite_exporter.py`, `scripts/export_only.py`.

### 11.1 Export chain

```
Student PyTorch (student_best.pt)
    → StudentInferenceWrapper (adj baked in as buffer)
    → ONNX  (exports/student_air_quality.onnx)
    → TensorFlow SavedModel (onnx2tf)  [optional]
    → TFLite INT8 PTQ  [optional]
```

**Critical:** dummy export tensors must use **`n_features=14`**, matching training. Mismatch (e.g. F=8) causes shape errors at export or inference.

### 11.2 ONNX input/output

- **Input:** `x` shape `(batch, C, W, F)` = `(1, 9, 48, 14)` typical
- **Output:** `(batch, C, P)` = `(1, 9, 3)` pollutant predictions (normalised)

### 11.3 TFLite status

TFLite conversion may **fail** on GRU/LayerNorm/Expand ops depending on converter version. **ONNX export is supported** and suitable for:

- Server-side ONNX Runtime
- Flutter via platform channels (not on-device TFLite until conversion succeeds)

Use:

```powershell
inv export --onnx-only
```

### 11.4 Mobile / Flutter intent

- **Target:** TFLite student model on device
- **Current practical path:** ONNX on backend API, or fix/simplify student for TFLite compatibility

---

## 12. Inference (`predict.py`)

Loads checkpoint + preprocessing cache (scalers, `window_size`).

| Mode | Description |
|------|-------------|
| `--mode test` | Random/synthetic window smoke test |
| `--city X --input file.csv` | Last 48 hours from CSV for one city |
| `--city X --manual` | Interactive entry of sensor readings |

**Requirements for meaningful predictions:**

1. **48 consecutive hours** of valid features (including temporal encodings derived from timestamps)
2. **All 9 cities** represented in the tensor passed to the model—or consistent handling of missing cities (see caveats)
3. **Same scalers** as training (`preprocessed_*.pkl`)
4. Values should lie near the training distribution; extreme future values clip poorly under MinMax

Inference uses the same `adj` and graph as training.

---

## 13. Configuration reference

Primary file: `config.yaml`. Fast/debug variant: `config_fast.yaml`.

| Section | Key knobs |
|---------|-----------|
| `data` | `window_size`, `time_start`, `time_end`, `train/val/test_ratio`, `cities`, `outlier_z_threshold` |
| `graph` | `distance_threshold_km`, `top_k_neighbors`, `self_loops` |
| `teacher_model` | GCN / transformer / GRU dimensions, `output_dim`, `gcn_in_channels` (set at runtime from F) |
| `student_model` | Smaller dims (same API) |
| `training` | `batch_size`, `epochs`, `learning_rate`, `patience`, `scheduler`, `seed` |
| `knowledge_distillation` | `alpha`, `beta`, `rep_weight`, `kd_epochs`, `kd_lr` |
| `evaluation` | Post-training date slice for external test |
| `output` | Checkpoint paths, `logs_dir`, `exports_dir` |

Setting `time_end: null` extends raw loading to the latest timestamp in each CSV (requires cache invalidation and retrain for models to use new years).

---

## 14. Project layout and entry points

```
Teacher Student Training/
├── config.yaml                 # Main hyperparameters
├── main.py                     # Full training pipeline
├── tasks.py                    # Invoke task definitions
├── predict.py                  # Standalone inference CLI
├── requirements.txt
├── setup.ps1                   # venv + PyTorch cu128 (RTX 50-series)
│
├── data/
│   ├── raw/                    # <city>.csv
│   ├── processed/
│   └── cache/                  # preprocessed_*.pkl, scaler state
│
├── src/
│   ├── data/
│   │   ├── preprocessing.py
│   │   ├── graph_builder.py
│   │   └── dataset.py
│   ├── models/
│   │   ├── gcn_transgru.py     # Teacher & student
│   │   └── kd_loss.py
│   ├── training/
│   │   ├── train_teacher.py
│   │   ├── train_student.py
│   │   └── epoch_metrics.py
│   ├── export/
│   │   └── tflite_exporter.py
│   └── utils/
│       ├── config.py
│       ├── metrics.py
│       ├── aqi_bins.py
│       ├── eval_plots.py
│       ├── eval_pdf_report.py
│       └── visualisation.py
│
├── scripts/
│   ├── test_model.py
│   ├── export_only.py
│   └── ...
│
├── checkpoints/
│   ├── teacher_best.pt
│   └── student_best.pt
├── logs/
│   ├── pipeline.log
│   ├── teacher/ / student_kd/   # TensorBoard
│   ├── plots/                   # Training & EDA plots
│   └── eval_reports/            # PDF + PNG evaluation
└── exports/
    └── student_air_quality.onnx
```

---

## 15. Operational commands

From project root with `.venv` activated (or use `.venv\Scripts\inv.exe`):

| Command | Action |
|---------|--------|
| `inv setup` | Create venv, install deps, PyTorch CUDA wheel |
| `inv data` | Download Kaggle datasets → `data/raw/` |
| `inv train` | Run `main.py` full pipeline |
| `inv test` | Held-out evaluation + PDF/PNG reports |
| `inv test-teacher` / `inv test-student` | Single-model test |
| `inv test-external` | Evaluate on post-2020 slice |
| `inv export` | Export student; add `--onnx-only` if TFLite fails |
| `inv predict` | Run `predict.py` (pass `--args="..."`) |
| `inv params` | Parameter counts |
| `inv tensorboard` | Launch TensorBoard |
| `inv clean` | Remove cache, logs, checkpoints, exports |

**Kaggle credentials:** `~/.kaggle/kaggle.json` or `KAGGLE_USERNAME` / `KAGGLE_KEY` environment variables (not hardcoded in tasks).

---

## 16. Known limitations and real-time caveats

Understanding these avoids misinterpreting poor live predictions:

| Issue | Impact |
|-------|--------|
| **Temporal drift** | Model trained largely on 2015–2020; 2024+ conditions may differ (COVID, policy, sensors) |
| **MinMax extrapolation** | Values outside train min/max map poorly when normalised |
| **Multi-city tensor at inference** | `predict.py` may zero-fill or flat-line non-primary cities if not all CSVs are fed—hurts GCN spatial signal |
| **Placeholder columns in some downloads** | Toluene/NH3 mis-mapped to temp/humidity in some ingest scripts degrades features |
| **Synthetic cities** | Missing CSV → synthetic city data; mixed real/synthetic graph |
| **One-step horizon** | Model predicts next hour only; not multi-day forecasts despite `forecast_horizons` in config |
| **TFLite** | Export path incomplete on some environments; use ONNX for production until resolved |
| **MAPE on test** | Can be NaN when normalised targets near zero |

For production real-time use: feed a full **48×14** window per city, apply **training scalers**, prefer **student** checkpoint for latency, and monitor **physical-unit** error and AQI category accuracy on recent labeled data.

---

## Related documents

- `README.md` — Quick start and structure (some parameter counts may differ from current `config.yaml`)
- `docs/IMPROVEMENT_PLAN.md` — Roadmap and enhancement ideas
- `docs/IMPROVEMENTS_BY_COMPOSER2.md` — Prior improvement notes

---

*Last updated to match the codebase as of the graph/evaluation integration (GCN-TRANSGRU, 9 cities, W=48, F=14, KD student export path).*
