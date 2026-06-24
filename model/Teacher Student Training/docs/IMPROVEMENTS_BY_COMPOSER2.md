# Air Quality Model — Feasible Improvements (from pipeline.log analysis)

## 1. Fix scaling and metric consistency (highest priority)

**Symptom in logs:** Training loss ~0.01 while validation loss ~361, with negative test R². After a preprocessing change, train/val loss were both ~1e−3 scale and R² became strongly positive.

**Actions:**
- Ensure **the same transform** is applied to targets during training loss and during validation loss (both normalized, or both raw — pick one pipeline and stick to it).
- When reporting R² / MAE / RMSE in **physical units**, **inverse-transform predictions and targets once**, with the **same** scalers used at training time.
- Fit scalers **only on the training split** (standard practice). If you use full-series bounds for MinMax/Robust, document that it leaks future information into scaling and is not a fair benchmark.

**Expected impact:** Can move R² from “worse than mean” to a sensible range without any architecture change (as your log already demonstrates).

---

## 2. Stop truncating all cities to Kolkata’s length

**Symptom:** Warning that sample counts differ; all cities truncated to 16,728 train / 3,584 val — you discard most hours for 8 cities.

**Actions:**
- **Option A:** Restrict the common calendar to the **intersection of dates** where **all** cities have data, then split (no silent truncation in the loader).
- **Option B:** Use **padding + mask** (or per-city batches) so each city keeps its full train windows.
- **Option C:** Train with **weighted sampling** so shorter cities are oversampled instead of shrinking everyone.

**Expected impact:** More training signal → usually better generalization and more stable multi-city graph learning.

---

## 3. Multi-target loss weighting

**Context:** Targets are PM2.5, PM10, NO2 with very different scales and variance. A single MSE can be dominated by one pollutant; combined R² can hide per-target behavior.

**Actions:**
- Use **per-target MSE** with weights ∝ 1 / variance (computed on train), or **Huber** loss per target.
- Track **per-city and per-target** R² on the test set, not only a global aggregate.

**Expected impact:** Better balance across pollutants; clearer diagnosis when one target is failing.

---

## 4. Knowledge distillation (student vs teacher gap)

**Symptom in good run:** Teacher R² ~0.78, student ~0.59 with a very small KD schedule in one segment of the log.

**Actions:**
- Grid-search **temperature T** and **α / β** (hard vs soft loss).
- Allow **more student capacity** or **more KD epochs** if validation loss still improves.
- Consider **higher α on hard labels** if the teacher is already strong.

**Expected impact:** Student closer to teacher without large parameter count.

---

## 5. Replace or fix MAPE

**Symptom:** MAPE in the hundreds of thousands — typical when **true values are zero or near zero**.

**Actions:**
- Use **sMAPE**, **MAPE with ε denominator**, or report **MAE/RMSE/R²** only for pollutants with strict positivity checks.

**Expected impact:** Meaningful error reporting (does not by itself fix R², but avoids misleading “accuracy” claims).

---

## 6. Splits and leakage

**Actions:**
- Prefer **time-ordered split** (train on past, validate/test on future) per city or globally aligned time — more realistic for air quality forecasting.
- Confirm **no overlap** between windows across splits.

**Expected impact:** Slightly lower but **honest** scores; often better real-world behavior.

---

## 7. Engineering (iteration speed and export)

- **GPU:** Log shows CPU-only; GPU speeds experiments so you can tune scaling and KD properly.
- **TFLite:** Log shows `Erf` not in native TFLite — enable **Select TF ops** or replace GELU/erf-heavy paths with **ReLU** variants for edge deployment.

---

## Quick verification checklist before trusting R²

1. Train loss and val loss are **same units** and **same scale** (no 0.01 vs 300+ gap).
2. Test metrics computed after **inverse transform** match how you interpret µg/m³.
3. Per-target R² printed for PM2.5, PM10, NO2 separately.
4. Loader warnings: confirm whether you accept **truncation** or implement padding/masking.

---

## Disclaimer

Machine learning improvements are not guaranteed. The items above are ordered by **evidence in your logs** and **typical forecasting practice**.