# Phase 1 — Multi-City Embedded Air Quality Intelligence

> **Deep Learning Pipeline (Python/PyTorch)**

---

## 📁 Project Structure

```
Major Project/
├── config.yaml                    # Central hyperparameter configuration
├── main.py                        # End-to-end orchestrator
├── requirements.txt               # Python dependencies
│
├── scripts/
│   ├── smoke_test.py              # Quick forward-pass validation
│   └── verify_params.py           # Model parameter count check
│
├── src/
│   ├── data/
│   │   ├── preprocessing.py       # Outlier removal, MinMax scaling, sliding windows
│   │   ├── graph_builder.py       # Spatial city graph (haversine + Gaussian kernel)
│   │   └── dataset.py             # PyTorch Dataset & DataLoader wrappers
│   │
│   ├── models/
│   │   ├── gcn_transgru.py        # Teacher & Student GCN-TRANSGRU architecture
│   │   └── kd_loss.py             # Knowledge Distillation loss (KL + rep MSE)
│   │
│   ├── training/
│   │   ├── train_teacher.py       # Teacher training loop + evaluation
│   │   └── train_student.py       # KD student training loop + evaluation
│   │
│   ├── export/
│   │   └── tflite_exporter.py     # ONNX → TF → TFLite INT8 PTQ export
│   │
│   └── utils/
│       ├── config.py              # YAML loader, seed, device, logging setup
│       ├── metrics.py             # MAE, RMSE, R², MAPE (per-pollutant)
│       └── visualisation.py       # Matplotlib/Seaborn plots
│
├── data/
│   ├── raw/                       # Place city CSVs here (one per city)
│   ├── processed/                 # Auto-generated processed artefacts
│   └── cache/                     # Pickle cache (auto-regenerated if deleted)
│
├── checkpoints/                   # Best model weights saved here
├── logs/                          # Training logs + TensorBoard events
└── exports/                       # ONNX + TFLite outputs
```

---

## 🏗️ Architecture

### Teacher Model (~284,917 parameters)

```
INPUT (B, C, W, F)       B=batch | C=8 cities | W=20 timesteps | F=8 features
       │
       ▼
┌─────────────────────────────────────────────────────┐
│  GCN ENCODER  (2 × GCNConv + BN + GELU + Dropout)   │
│  Spatial dependencies: 8 cities → node embeddings   │
│  out: (B, C, 32)                                    │
└─────────────────────────────────────────────────────┘
       │
       ▼
┌─────────────────────────────────────────────────────┐
│  TRANSGRU BLOCK  (per city)                          │
│  ├─ Linear projection + Sinusoidal Positional Enc.   │
│  ├─ Transformer Encoder (4-head MHA, 2 layers)       │  
│  └─ GRU (2 layers, hidden=128)                       │
│  out: (B×C, 128)                                    │
└─────────────────────────────────────────────────────┘
       │
       ▼
┌─────────────────────────────────────────────────────┐
│  FORECAST HEAD  (Linear→GELU→Dropout→Linear)         │
│  out: (B, C, 3)  → PM2.5, PM10, NO2                 │
└─────────────────────────────────────────────────────┘
```

### Student Model (~43,347 parameters)

Shares the same API but with compressed dimensions:
- GCN: 1 layer, hidden=16
- Transformer: 1 layer, d_model=32, 4-head MHA, ffn=64  
- GRU: 1 layer, hidden=32

Includes a **KD projection layer** to align student hidden states with teacher representations for representation-level distillation.

---

## ⚙️ Preprocessing Pipeline

| Step | Method | Details |
|------|--------|---------|
| Outlier Detection | Rolling Z-score | 7-day window, threshold ±3.5σ |
| Gap Filling | Time interpolation | Max 6-hour gap, clip negatives |
| Normalisation | MinMaxScaler | Per-city, fitted on train split only |
| Windowing | Sliding buffer | W=20 timesteps, stride=1 |
| Split | Chronological | 70% train / 15% val / 15% test |

---

## 📊 Knowledge Distillation

```
L_total = β·L_hard  +  α·L_kd

L_kd    = (1-λ)·KL(softmax(s/T) || softmax(t/T))·T²
        +  λ·MSE(student_hidden_proj, teacher_hidden)

T = 4.0  (temperature)
α = 0.7  (KD weight)
β = 0.3  (hard-label weight)
```

---

## 🚀 Quick Start

### 1. Install dependencies

```bash
pip install -r requirements.txt
```

### 2. Smoke test (no data required — uses synthetic generation)

```bash
python scripts/smoke_test.py
python scripts/verify_params.py
```

### 3. Run the full pipeline

```bash
python main.py
```

### 4. Resume or skip stages

```bash
# Skip teacher training (load from checkpoint)
python main.py --skip-teacher

# Skip TFLite export
python main.py --skip-export

# All flags
python main.py --skip-teacher --skip-student --skip-export --skip-viz
```

### 5. Monitor with TensorBoard

```bash
tensorboard --logdir logs/
```

---

## 📂 Real Data Format

Place one CSV per city in `data/raw/delhi.csv`, `data/raw/mumbai.csv`, etc.

**Required columns** (names case-sensitive):

| Column | Description |
|--------|-------------|
| `datetime` | ISO datetime (hourly) |
| `PM2.5` | PM2.5 µg/m³ |
| `PM10` | PM10 µg/m³ |
| `NO2` | NO₂ µg/m³ |
| `SO2` | SO₂ µg/m³ |
| `CO` | CO mg/m³ |
| `O3` | O₃ µg/m³ |
| `temperature` | °C |
| `humidity` | % |

> **Missing columns** are filled with `NaN` and imputed — the pipeline is fault-tolerant.  
> If no CSVs exist, realistic **synthetic data** is automatically generated for development.

---

## 🎯 Target Metrics

| Metric | Target |
|--------|--------|
| R² (PM2.5) | > 0.91 |
| R² (PM10)  | > 0.91 |
| R² (NO2)   | > 0.91 |
| TFLite size | ≈ 43 KB |

---

## 📦 Export Artefacts

| File | Description |
|------|-------------|
| `exports/student_air_quality.onnx` | ONNX opset-17 model |
| `exports/student_air_quality.tflite` | INT8 quantised TFLite (~43 KB) |
| `checkpoints/teacher_best.pt` | Best teacher weights |
| `checkpoints/student_best.pt` | Best student weights |
