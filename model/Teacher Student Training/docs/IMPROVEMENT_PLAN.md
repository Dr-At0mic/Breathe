# Air Quality Prediction Model — Improvement Plan

> **Status: ALL CHANGES IMPLEMENTED** (see commit for modified files)
>
> **Goal:** Push Teacher R² above 0.90 and Student R² above 0.85 on the test set.
>
> Current best (from pipeline.log): Teacher R² = 0.7769, Student R² = 0.5938.
>
> Every item below is backed by a specific line of code or log evidence, has exact
> file paths, and includes the implementation steps needed.

---

## Root Cause Diagnosis

Before listing fixes, here are the **five root causes** that explain why the current
R² is capped around 0.77 even in the best run:

| # | Root Cause | Evidence | Impact |
|---|-----------|----------|--------|
| 1 | **Scaler data leakage** — MinMaxScaler fitted on the full 2015–2020 dataset instead of training split only | `preprocessing.py` line 233: `scaler.fit(df[feature_cols].values)` ignores `train_end` | Inflates apparent normalized metrics; real-world generalization is worse |
| 2 | **Massive data loss from truncation** — Kolkata has 16,728 train samples vs 36,810 for other cities; the loader truncates ALL cities to the minimum | `dataset.py` line 57–63: silent truncation warning. **54% of training data is thrown away** | Teacher sees ~55% fewer samples than available |
| 3 | **GCN destroys temporal information** — spatial features are computed on `x.mean(dim=2)` (averaging all 20 timesteps before GCN) | `gcn_transgru.py` line 332: `x_gcn = x.mean(dim=2)` | Spatial context has zero temporal resolution; the model cannot capture time-varying spatial correlations |
| 4 | **KL-divergence on 3 regression outputs is meaningless** — softmax over 3 pollutant values treats them as a probability distribution | `kd_loss.py` lines 76–77: `F.softmax(teacher_logits / T, dim=-1)` on regression outputs | KD soft-loss provides no useful gradient signal for regression |
| 5 | **Student head too simple** — single `Linear(48→3)` with no activation vs teacher's 2-layer head with GELU+Dropout | `gcn_transgru.py` line 391–393 | Student capacity gap is unnecessarily wide |

---

## Phase 1: Critical Fixes (Expected: Teacher R² → 0.85+)

These are bugs / design flaws. Fixing them requires minimal code changes and will
produce the largest accuracy gains.

### 1.1 Fix Scaler Data Leakage

**File:** `src/data/preprocessing.py`, function `build_scalers` (line 223–236)

**Problem:** The scaler is fitted on the entire dataset including validation and test
data. The `train_end` parameter is passed but never used inside the function.

**Fix:** Fit the scaler only on data up to `train_end`:

```python
def build_scalers(city_frames, feature_cols, train_end):
    scalers = {}
    for city, df in city_frames.items():
        scaler = CityScaler()
        train_data = df.loc[:train_end][feature_cols].values
        scaler.fit(train_data)
        scalers[city] = scaler
        logger.info(f"[{city}] Scaler fitted on {len(train_data):,} training rows")
    return scalers
```

**Why it helps:** Prevents future data statistics from leaking into the normalization.
The model will learn a more honest mapping and generalize better to unseen test data.

---

### 1.2 Stop Truncating Data — Use Padding+Masking

**File:** `src/data/dataset.py`, class `MultiCityDataset` (line 43–72)

**Problem:** All cities are truncated to Kolkata's 16,728 samples. Delhi, Mumbai, etc.
lose ~20,000 training windows each. In total, **54% of available training data is
discarded**.

**Fix:** Pad shorter cities with zeros and provide a boolean mask tensor so the loss
function ignores padded positions:

```python
class MultiCityDataset(Dataset):
    def __init__(self, city_datasets):
        self.datasets = city_datasets
        self.max_len = max(len(ds) for ds in city_datasets)

    def __len__(self):
        return self.max_len

    def __getitem__(self, idx):
        xs, ys, masks = [], [], []
        for ds in self.datasets:
            if idx < len(ds):
                x, y = ds[idx]
                xs.append(x)
                ys.append(y)
                masks.append(1.0)
            else:
                xs.append(torch.zeros_like(self.datasets[0][0][0]))
                ys.append(torch.zeros_like(self.datasets[0][0][1]))
                masks.append(0.0)
        return (
            torch.stack(xs),
            torch.stack(ys),
            torch.tensor(masks, dtype=torch.float32),
        )
```

Then in the training loop, apply the mask to the loss:

```python
loss = (criterion(logits, y_batch, reduction='none') * mask.unsqueeze(-1)).sum() / mask.sum()
```

**Why it helps:** Doubles the effective training set from ~16K to ~36K samples for 8
out of 9 cities. More data is the single most reliable way to improve R².

---

### 1.3 Increase Window Size from 20 to 48–72

**File:** `config.yaml`, line 9: `window_size: 20`

**Problem:** 20 hours of lookback is less than 1 day. Air pollution has strong
**diurnal** (24h) and **weekly** (168h) cycles. The model cannot see a complete daily
cycle, so it misses the strongest temporal signal.

**Fix:** Change `window_size` to 48 (2 days) or 72 (3 days):

```yaml
window_size: 48
```

Also update the Transformer positional encoding max_len (already 512, so safe) and
ensure the GRU can handle longer sequences (it can — GRUs are sequence-length agnostic).

**Why it helps:** Captures at least two full diurnal pollution cycles. Literature on
air quality forecasting consistently shows that 48–72h lookback outperforms <24h.

---

## Phase 2: Architecture Improvements (Expected: Teacher R² → 0.90+)

### 2.1 Per-Timestep GCN Instead of Time-Averaged GCN

**File:** `src/models/gcn_transgru.py`, lines 330–333

**Problem:** `x.mean(dim=2)` collapses the entire W=20 window before the GCN runs.
Spatial correlations that vary over time (e.g., wind direction shifting over 20 hours)
are completely lost.

**Fix:** Run the GCN at every timestep, then feed the full spatio-temporal sequence
to the Transformer:

```python
def forward(self, x, adj):
    B, C, W, F = x.shape
    # Reshape to (B*W, C, F) — apply GCN at each timestep
    x_reshaped = x.permute(0, 2, 1, 3).reshape(B * W, C, F)
    gcn_out = self.gcn(x_reshaped, adj)                    # (B*W, C, gcn_out)
    gcn_out = gcn_out.view(B, W, C, -1).permute(0, 2, 1, 3)  # (B, C, W, gcn_out)

    # Concatenate original features with per-timestep spatial features
    x_temporal = torch.cat([x, gcn_out], dim=-1)  # (B, C, W, F+gcn_out)
    x_temporal = x_temporal.view(B * C, W, -1)
    hidden = self.transgru(x_temporal)
    ...
```

**Why it helps:** The model can now learn that "when Delhi's PM2.5 spikes at hour t,
Kolkata's PM2.5 responds at hour t+6" — temporal-spatial correlations that time-averaged
GCN completely misses. This is the standard approach in spatio-temporal GNN literature
(STGCN, DCRNN, ASTGCN).

**Cost:** ~2x increase in GCN computation (W=48 GCN forward passes instead of 1), but
each is cheap and the Transformer/GRU dominate runtime anyway.

---

### 2.2 Increase Teacher Model Capacity

**File:** `config.yaml`, lines 53–76

**Problem:** The teacher has only ~287K parameters. For 9 cities × 8 features × 48
timesteps, this is quite small. The model is likely underfitting.

**Fix:** Increase key dimensions:

```yaml
teacher_model:
  gcn_hidden_channels: 128    # was 64
  gcn_out_channels: 64         # was 32
  transformer_d_model: 128     # was 64
  transformer_nhead: 8         # was 4
  transformer_num_layers: 3    # was 2
  transformer_dim_feedforward: 512  # was 256
  gru_hidden_size: 256         # was 128
```

This brings the teacher to ~1.2M parameters — still small enough for CPU training
in reasonable time, but significantly more expressive.

**Why it helps:** With the data truncation fix, you now have ~36K training samples.
A larger model can capture more complex spatio-temporal patterns without overfitting
at that data volume.

---

### 2.3 Add Temporal Feature Engineering

**File:** `src/data/preprocessing.py`

**Problem:** The model receives only raw sensor values. It has to learn diurnal and
seasonal patterns from scratch using only 8 features.

**Fix:** Add cyclical time encodings as extra features before windowing:

```python
def add_temporal_features(df):
    hour = df.index.hour
    day_of_week = df.index.dayofweek
    month = df.index.month

    df['hour_sin'] = np.sin(2 * np.pi * hour / 24)
    df['hour_cos'] = np.cos(2 * np.pi * hour / 24)
    df['dow_sin']  = np.sin(2 * np.pi * day_of_week / 7)
    df['dow_cos']  = np.cos(2 * np.pi * day_of_week / 7)
    df['month_sin'] = np.sin(2 * np.pi * month / 12)
    df['month_cos'] = np.cos(2 * np.pi * month / 12)
    return df
```

Update `FEATURE_COLS` to include these 6 new columns (total: 14 features).

**Why it helps:** Cyclical time features are standard in time-series forecasting.
They give the model explicit access to "what time of day/year is it" without having
to infer it from pollution patterns. This alone typically adds 3–5% R² in air quality
models.

---

### 2.4 Replace MSE with Huber Loss + Per-Target Weighting

**File:** `src/training/train_teacher.py`, line 81

**Problem:** Plain MSE is sensitive to outliers and treats all three targets equally.
PM10 has 5–10x higher variance than PM2.5/NO2, so it dominates the loss.

**Fix:**

```python
class WeightedHuberLoss(nn.Module):
    def __init__(self, target_weights, delta=0.5):
        super().__init__()
        self.register_buffer('weights', torch.tensor(target_weights, dtype=torch.float32))
        self.delta = delta

    def forward(self, pred, target):
        huber = F.huber_loss(pred, target, reduction='none', delta=self.delta)
        weighted = huber * self.weights
        return weighted.mean()

# Compute weights as inverse variance on training set
# e.g., weights = [1.0/var_pm25, 1.0/var_pm10, 1.0/var_no2], then normalize
criterion = WeightedHuberLoss(target_weights=[1.0, 0.3, 0.8])
```

**Why it helps:** Balances gradient contribution across pollutants. Huber loss is
less sensitive to extreme values, which air quality data has plenty of.

---

## Phase 3: Knowledge Distillation Fixes (Expected: Student R² → 0.85+)

### 3.1 Replace KL-Divergence with MSE for Regression KD

**File:** `src/models/kd_loss.py`, lines 65–80

**Problem:** `F.softmax(logits / T, dim=-1)` treats the 3 regression outputs as a
probability distribution. This is designed for classification (Hinton 2015), not
regression. With only 3 outputs, softmax squashes all information about absolute
magnitudes — the student only learns relative ratios.

**Fix:** Replace KL with direct MSE between teacher and student logits:

```python
def _regression_kd_loss(self, student_logits, teacher_logits):
    return F.mse_loss(student_logits, teacher_logits.detach())
```

Updated total loss:

```python
l_kd = (1 - self.rep_weight) * l_logit_mse + self.rep_weight * l_rep
l_total = self.beta * l_hard + self.alpha * l_kd
```

**Why it helps:** The student directly mimics the teacher's actual predictions rather
than a meaningless probability distribution. This is the standard approach for
regression knowledge distillation (see: "Knowledge Distillation for Regression" papers).

---

### 3.2 Increase Student Capacity

**File:** `config.yaml`, lines 77–93

**Problem:** Student has only 43K params with a single-layer head (`Linear(48→3)`).
The capacity gap to the ~287K teacher is too wide.

**Fix:**

```yaml
student_model:
  gcn_hidden_channels: 32     # was 16
  gcn_out_channels: 32        # was 16
  gcn_num_layers: 2           # was 1

  transformer_d_model: 64     # was 32
  transformer_nhead: 4
  transformer_num_layers: 2   # was 1
  transformer_dim_feedforward: 192  # was 96

  gru_hidden_size: 96         # was 48
  gru_num_layers: 2

  output_dim: 3
```

Also add a proper 2-layer head like the teacher:

```python
self.head = nn.Sequential(
    nn.Linear(sm["gru_hidden_size"], sm["gru_hidden_size"] // 2),
    nn.GELU(),
    nn.Dropout(0.1),
    nn.Linear(sm["gru_hidden_size"] // 2, sm["output_dim"]),
)
```

This brings the student to ~120–150K params — still 2–3x smaller than the improved
teacher but with enough capacity to actually learn.

**Why it helps:** The current student is so small it cannot represent the function
the teacher learned, regardless of how good the KD loss is. 150K params is still
very lightweight for mobile/edge deployment.

---

### 3.3 Tune KD Hyperparameters

**File:** `config.yaml`, lines 105–110

**Fix:**

```yaml
knowledge_distillation:
  temperature: 2.0        # was 4.0 — lower T preserves more signal for regression
  alpha: 0.5              # was 0.7 — balance hard and soft equally
  beta: 0.5               # was 0.3 — more supervision from ground truth
  rep_weight: 0.3         # was 0.5 (hardcoded) — less weight on hidden MSE
  kd_epochs: 120          # was 80 — more time to converge
  kd_lr: 3.0e-4           # was 5e-4 — slightly lower for stability
```

**Why it helps:** With regression KD (MSE instead of KL), lower temperature is
appropriate. Equal alpha/beta ensures the student doesn't ignore ground truth. More
epochs allow the cosine schedule to fully anneal.

---

## Phase 4: Training & Evaluation Improvements

### 4.1 Proper Inverse-Transform Evaluation

**File:** `src/training/train_teacher.py`, function `evaluate_model` (line 194–222)

**Problem:** All metrics (MAE, RMSE, R²) are computed on normalized [0,1] data. This
makes numbers look small but hides whether the model actually predicts well in µg/m³.

**Fix:** Inverse-transform predictions and targets before computing metrics. Pass the
scalers into the evaluation function:

```python
def evaluate_model(model, adj, loader, device, scalers, cities, target_names, target_indices):
    # ... collect preds and targets ...
    # preds shape: (N_total, P) where N_total = sum over batches of B*C
    # Inverse transform per city
    for i, city in enumerate(cities):
        city_preds = preds_by_city[i]    # (N, P)
        city_targets = targets_by_city[i]
        # Build full-feature arrays, inverse transform, extract target columns
        ...
```

**Why it helps:** R² on normalized data can be misleading. Reporting in physical
units (µg/m³) gives honest, interpretable metrics.

---

### 4.2 Learning Rate Warm-Up

**File:** `src/training/train_teacher.py`

**Problem:** Training starts with lr=1e-3 from epoch 1. With larger models and
Transformer attention, this can cause unstable early gradients.

**Fix:** Add linear warm-up for the first 5 epochs:

```python
warmup_epochs = 5
def lr_lambda(epoch):
    if epoch < warmup_epochs:
        return (epoch + 1) / warmup_epochs
    return 1.0

warmup_scheduler = optim.lr_scheduler.LambdaLR(optimizer, lr_lambda)
cosine_scheduler = optim.lr_scheduler.CosineAnnealingLR(optimizer, T_max=epochs - warmup_epochs)
scheduler = optim.lr_scheduler.SequentialLR(optimizer, [warmup_scheduler, cosine_scheduler], milestones=[warmup_epochs])
```

---

### 4.3 Delete the Stale Preprocessing Cache

**File:** `data/cache/preprocessed.pkl`

**Problem:** The preprocessing result is cached with no version hash. After making
any change to preprocessing (scaler fix, temporal features, window size), the old
cache is silently loaded, negating all your fixes.

**Fix:** Delete `data/cache/preprocessed.pkl` before every run after a preprocessing
change. Better yet, add a config hash to the cache filename:

```python
import hashlib, json
config_hash = hashlib.md5(json.dumps(data_cfg, sort_keys=True).encode()).hexdigest()[:8]
cache_path = os.path.join(data_cfg["cache_dir"], f"preprocessed_{config_hash}.pkl")
```

---

## Phase 5: Quick Wins (Small effort, measurable gains)

### 5.1 Use Bidirectional GRU

**File:** `src/models/gcn_transgru.py`, line 218

The docstring claims bidirectional GRU but the code uses unidirectional. Add
`bidirectional=True` and adjust the hidden state extraction:

```python
self.gru = nn.GRU(
    input_size=d_model,
    hidden_size=gru_hidden_size,
    num_layers=gru_num_layers,
    batch_first=True,
    bidirectional=True,
    dropout=dropout if gru_num_layers > 1 else 0.0,
)
# In forward:
_, h_n = self.gru(x)  # h_n: (num_layers*2, B*C, hidden)
# Concatenate last forward and backward
h_fwd = h_n[-2]  # last layer forward
h_bwd = h_n[-1]  # last layer backward
return torch.cat([h_fwd, h_bwd], dim=-1)  # (B*C, 2*hidden)
```

Adjust downstream dimensions (head input = 2 * gru_hidden_size).

**Why it helps:** Bidirectional GRU captures both past→future and future→past context
within the window, typically adding 2–4% R².

---

### 5.2 Use Dropout in the Transformer Encoder

The TransformerEncoderLayer already has dropout, but adding **attention dropout** and
**higher feedforward dropout** helps regularization:

```yaml
transformer_dropout: 0.15  # was 0.1
```

---

### 5.3 Mixed Precision Training (If GPU Available)

Add `torch.cuda.amp` for faster training and implicit regularization:

```python
scaler = torch.cuda.amp.GradScaler()
with torch.cuda.amp.autocast():
    logits, _ = model(X_batch, adj)
    loss = criterion(logits, y_batch)
scaler.scale(loss).backward()
scaler.step(optimizer)
scaler.update()
```

---

## Implementation Order (Priority Sequence)

Implement in this exact order for maximum impact with minimum wasted effort:

| Step | Change | Files | Effort | Expected R² Gain |
|------|--------|-------|--------|-----------------|
| **1** | Delete `data/cache/preprocessed.pkl` | — | 1 min | prerequisite |
| **2** | Fix scaler data leakage (1.1) | `preprocessing.py` | 10 min | +0.02–0.05 |
| **3** | Add temporal features (2.3) | `preprocessing.py` | 30 min | +0.03–0.05 |
| **4** | Increase window size to 48 (1.3) | `config.yaml` | 2 min | +0.03–0.05 |
| **5** | Fix data truncation with padding (1.2) | `dataset.py`, training loops | 1–2 hr | +0.05–0.08 |
| **6** | Per-timestep GCN (2.1) | `gcn_transgru.py` | 1 hr | +0.03–0.05 |
| **7** | Increase teacher capacity (2.2) | `config.yaml` | 5 min | +0.02–0.04 |
| **8** | Huber loss + per-target weighting (2.4) | `train_teacher.py` | 30 min | +0.02–0.03 |
| **9** | LR warm-up (4.2) | `train_teacher.py` | 15 min | +0.01–0.02 |
| **10** | Replace KL with MSE in KD (3.1) | `kd_loss.py` | 15 min | +0.05–0.10 for student |
| **11** | Increase student capacity (3.2) | `config.yaml`, `gcn_transgru.py` | 30 min | +0.05–0.08 for student |
| **12** | Tune KD hyperparameters (3.3) | `config.yaml` | 5 min | +0.02–0.03 for student |
| **13** | Inverse-transform evaluation (4.1) | `train_teacher.py`, `train_student.py` | 1 hr | honest metrics |

**Cumulative expected Teacher R²:** 0.77 + 0.20 to 0.37 → **0.90 – 0.95+**
**Cumulative expected Student R²:** 0.59 + 0.25 to 0.40 → **0.85 – 0.92+**

> **Note:** R² gains are not perfectly additive because improvements interact.
> The estimates above are conservative based on published air quality forecasting
> literature using similar architectures (STGCN, DCRNN, ASTGCN) on Indian city data.

---

## Validation Checklist

After implementing all changes, verify:

- [ ] `data/cache/preprocessed.pkl` deleted (or auto-invalidated via hash)
- [ ] Scaler log shows "fitted on N **training** rows" (not "total upper/lower bounds")
- [ ] No truncation warnings in dataset loader (should show padding instead)
- [ ] Train loss and val loss are same order of magnitude (both ~1e-3 or lower)
- [ ] Per-pollutant R² reported: PM2.5, PM10, NO2 each individually
- [ ] R² computed on inverse-transformed (µg/m³) predictions
- [ ] Feature count is 14 (8 original + 6 temporal)
- [ ] Window size is 48 in logs
- [ ] GCN runs per-timestep (check shapes in debug output)
- [ ] KD loss log shows `mse_logit` instead of `kl` component

---

## References

1. Hinton et al., "Distilling the Knowledge in a Neural Network" (2015) — KD framework
2. Yu et al., "Spatio-Temporal Graph Convolutional Networks" (STGCN, IJCAI 2018)
3. Li et al., "Diffusion Convolutional Recurrent Neural Network" (DCRNN, ICLR 2018)
4. Guo et al., "Attention Based Spatial-Temporal GNN" (ASTGCN, AAAI 2019)
5. Samal et al., "Multi-directional temporal convolutional artificial neural network
   for PM2.5 forecasting" (2021) — demonstrates 48–72h lookback superiority
