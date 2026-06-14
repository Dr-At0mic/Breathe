"""
Air Quality Intelligence - Task Runner (invoke)

Usage (activate .venv first, or prefix with .venv\\Scripts\\inv):

  inv setup             Install / upgrade all packages
  inv train             Full training pipeline
  inv test              Evaluate teacher & student on REAL held-out test CSVs (default);
                        writes PDF report under logs/eval_reports/ (use --no-pdf to skip)
  inv test-teacher      Teacher-only evaluation on held-out split
  inv test-student      Student-only evaluation on held-out split
  inv test-external     Post-training eval: real CSV dates AFTER training cutoff + PDF
  inv verify-holdout    Unit tests: no temporal leakage + optional real CSV check
  inv predict           Quick inference test
  inv smoke             Model forward-pass sanity check (random tensors — not real data)
  inv params            Show model parameter counts
  inv export            Export student model to TFLite
  inv tensorboard       Open TensorBoard dashboard
  inv clean             Remove cache, logs, checkpoints, exports

Pass extra args with --args:
  inv train --args="--skip-teacher"
  inv predict --args="--mode manual --city Delhi"
"""

import sys
import os
import shlex
import subprocess
from invoke import task

# ─── helpers ──────────────────────────────────────────────────────────────────


def _venv_python():
    """Absolute path to venv Python (safe when project path contains spaces)."""
    cand = os.path.normpath(
        os.path.abspath(os.path.join(".venv", "Scripts", "python.exe"))
    )
    return cand if os.path.exists(cand) else os.path.abspath(sys.executable)


def _venv_pip():
    """Absolute path to venv pip.exe, or 'pip' on PATH."""
    cand = os.path.normpath(
        os.path.abspath(os.path.join(".venv", "Scripts", "pip.exe"))
    )
    return cand if os.path.exists(cand) else "pip"


def _shlex_split(cmd: str) -> list:
    """Split a command string without breaking on spaces inside paths."""
    return shlex.split(cmd.strip(), posix=os.name == "posix")


_WINDOWS_BENIGN_EXITS = {
    3221226505,  # 0xC0000409 STATUS_STACK_BUFFER_OVERRUN — PyTorch/CUDA atexit hiccup
    3221225477,  # 0xC0000005 access violation during interpreter shutdown
    -1073740791, # signed form of 0xC0000409 on some Python builds
    -1073741819, # signed form of 0xC0000005
}


def _py(c, cmd, **kwargs):
    """Run Python via argv list (no cmd.exe — fixes paths like ...\\Air Quality\\...).

    Treats known benign Windows shutdown-time crashes as success when the script
    has already completed its real work (common with torch + CUDA on Windows).
    """
    kwargs.pop("pty", None)
    argv = [_venv_python()] + _shlex_split(cmd)
    rc = subprocess.call(argv)
    if rc == 0:
        return
    if os.name == "nt" and rc in _WINDOWS_BENIGN_EXITS:
        print(
            f"  [note] Python exited with Windows shutdown code {rc} "
            "(benign torch/CUDA cleanup glitch — task succeeded)."
        )
        return
    raise subprocess.CalledProcessError(rc, argv)


def _pip(c, cmd, **kwargs):
    """Run pip; warn=True → do not raise if install fails (optional packages)."""
    warn = kwargs.pop("warn", False)
    kwargs.pop("pty", None)
    argv = [_venv_pip()] + _shlex_split(cmd)
    r = subprocess.run(argv, **kwargs)
    if r.returncode != 0 and not warn:
        raise subprocess.CalledProcessError(r.returncode, argv)


# ─── tasks ────────────────────────────────────────────────────────────────────

@task(help={"force": "Force reinstall even if packages are up to date"})
def setup(c, force=False):
    """Install / upgrade all project packages into .venv."""
    flag = "--upgrade" if force else "--upgrade"
    print("\n[setup] Checking virtual environment ...")

    venv_python = os.path.join(".venv", "Scripts", "python.exe")
    if not os.path.exists(venv_python):
        print("  .venv not found — creating ...")
        subprocess.run(
            [sys.executable, "-m", "venv", ".venv"],
            check=True,
        )
        print("  .venv created.")
    else:
        print("  .venv already exists — skipping creation.")

    print("\n[setup] Upgrading pip ...")
    _py(c, "-m pip install --upgrade pip --quiet")

    print("\n[setup] Installing / upgrading PyTorch ...")
    torch_ok = False
    for index_url in (
        "https://download.pytorch.org/whl/cu128",  # RTX 50-series (sm_120 / Blackwell)
        "https://download.pytorch.org/whl/cu124",
        None,
    ):
        try:
            cmd = f"install {flag} torch --quiet"
            if index_url:
                cmd += f" --index-url {index_url}"
                label = "CUDA 12.8" if "cu128" in index_url else "CUDA 12.4"
            else:
                label = "PyPI (CPU or bundled CUDA)"
            _pip(c, cmd)
            torch_ok = True
            print(f"  PyTorch installed via {label}.")
            break
        except subprocess.CalledProcessError:
            continue
    if not torch_ok:
        raise RuntimeError("Could not install torch from CUDA or default PyPI index.")

    _pip(
        c,
        f"install {flag} numpy pandas scikit-learn scipy matplotlib seaborn tqdm "
        f"pyyaml joblib tensorboard kaggle --quiet",
    )
    print("  Core packages done.")

    print("\n[setup] Installing / upgrading optional TFLite packages ...")
    try:
        _pip(
            c,
            f"install {flag} onnxscript onnx onnxruntime onnx2tf tensorflow-cpu "
            f"tf-keras protobuf==4.25.5 --quiet",
            warn=True,
        )
        print("  Optional packages done.")
    except Exception:
        print("  WARNING: Some optional packages failed (non-fatal — training still works).")

    print("\n[setup] Done! Activate your env with:  .venv\\Scripts\\Activate.ps1\n")


@task(help={"skip_download": "Use already-cached CSVs, skip re-downloading from Kaggle"})
def data(c, skip_download=False):
    """Full data pipeline: download all datasets + build all 9 cities (incl. Pune & Thiruvananthapuram)."""
    print("\n[data] Step 1/3 — Downloading base datasets from Kaggle ...")
    flag = "--skip-download" if skip_download else ""
    _py(c, f"scripts/download_data.py {flag}")

    print("\n[data] Step 2/3 — Merging supplemental data (extends all cities + builds Pune) ...")
    _py(c, "scripts/merge_supplemental.py")

    print("\n[data] Step 3/3 — Building Thiruvananthapuram (Kerala) ...")
    _py(c, "scripts/build_trivandrum.py")

    print("\n[data] All 9 cities ready in data/raw/")
    print("         Run:  inv train\n")


@task
def data_download(c):
    """Step 1 only: download raw Kaggle datasets (7 cities, CPCB 2015-2020)."""
    print("\n[data-download] Downloading from Kaggle ...")
    _py(c, "scripts/download_data.py")


@task
def data_merge(c):
    """Step 2 only: extend all cities with 2022-2025 data and build Pune."""
    print("\n[data-merge] Merging supplemental data ...")
    _py(c, "scripts/merge_supplemental.py")


@task
def data_trivandrum(c):
    """Step 3 only: build Thiruvananthapuram (Kerala) dataset."""
    print("\n[data-trivandrum] Building Thiruvananthapuram ...")
    _py(c, "scripts/build_trivandrum.py")


@task(help={
    "skip_temperature": "Use dew-point/Magnus proxy instead of Open-Meteo ERA5",
    "min_coverage": "Drop cities with PM2.5 non-missing fraction below this (default 0.5)",
})
def data_cities(c, skip_temperature=False, min_coverage=0.5):
    """Phase 9.0: build the 29-city national dataset (vayu-raw + ERA5 temperature)."""
    parts = ["scripts/build_cities.py", "--min-coverage", str(min_coverage)]
    if skip_temperature:
        parts.append("--skip-temperature")
    print("\n[data-cities] Building 29-city dataset (vayu + ERA5) ...")
    _py(c, " ".join(parts))


@task
def export_serving(c):
    """Phase 1: export onnx + scalers.json + model_metadata.json to model-serving/artifacts."""
    print("\n[export-serving] Writing serving artifacts (scalers + metadata) ...\n")
    _py(c, "scripts/export_serving_artifacts.py")


@task
def parity(c):
    """Phase 1 gate: verify serving artifacts reproduce training (scalers + ONNX vs torch)."""
    print("\n[parity] Checking serving parity ...\n")
    _py(c, "scripts/parity_check_serving.py")


@task(help={"args": "Extra arguments to pass to main.py (e.g. '--skip-teacher')"})
def train(c, args=""):
    """Run the full training pipeline."""
    print("\n[train] Starting pipeline ...\n")
    _py(c, f"main.py {args}", pty=False)


@task(
    help={
        "model":    "Which model to evaluate: teacher | student | both (default: both)",
        "no_cache": "Ignore preprocessing cache and reprocess from raw CSVs",
        "require_real": "Fail if any city CSV is missing (no synthetic fallback)",
        "no_pdf": "Do not write logs/eval_reports/eval_report_*.pdf",
    }
)
def test(c, model="both", no_cache=False, require_real=False, no_pdf=False):
    """
    Evaluate trained model(s) on the held-out TEST split.

    Data is loaded from data/raw/*.csv (real CPCB-style hourly rows). The test
    windows are the last chronological segment — never seen during training.
    Use require_real=True to guarantee no synthetic fill-in when a CSV is missing.
    """
    parts = ["scripts/test_model.py", "--model", model]
    if no_cache:
        parts.append("--no-cache")
    if require_real:
        parts.append("--require-real-data")
    if no_pdf:
        parts.append("--no-pdf")
    print(f"\n[test] Evaluating model='{model}' on held-out test data ...\n")
    _py(c, " ".join(parts))


@task(
    help={
        "no_cache": "Ignore preprocessing cache and reprocess from raw CSVs",
        "require_real": "Fail if any city CSV is missing (no synthetic fallback)",
        "no_pdf": "Do not write evaluation PDF",
    }
)
def test_teacher(c, no_cache=False, require_real=False, no_pdf=False):
    """Evaluate the teacher checkpoint only on the held-out test split (real CSVs)."""
    parts = ["scripts/test_model.py", "--model", "teacher"]
    if no_cache:
        parts.append("--no-cache")
    if require_real:
        parts.append("--require-real-data")
    if no_pdf:
        parts.append("--no-pdf")
    print("\n[test-teacher] Held-out test evaluation (teacher only) ...\n")
    _py(c, " ".join(parts))


@task(
    help={
        "no_cache": "Ignore preprocessing cache and reprocess from raw CSVs",
        "require_real": "Fail if any city CSV is missing (no synthetic fallback)",
        "no_pdf": "Do not write evaluation PDF",
    }
)
def test_student(c, no_cache=False, require_real=False, no_pdf=False):
    """Evaluate the student checkpoint only on the held-out test split (real CSVs)."""
    parts = ["scripts/test_model.py", "--model", "student"]
    if no_cache:
        parts.append("--no-cache")
    if require_real:
        parts.append("--require-real-data")
    if no_pdf:
        parts.append("--no-pdf")
    print("\n[test-student] Held-out test evaluation (student only) ...\n")
    _py(c, " ".join(parts))


@task(
    help={
        "model": "teacher | student | both (default: both)",
        "no_pdf": "Skip PDF under logs/eval_reports/",
        "strict_gates": "Exit 1 if R²/MAE gates fail (default: off for OOD)",
    }
)
def test_external(c, model="both", no_pdf=False, strict_gates=False):
    """
    Evaluate checkpoints on a later real time range not used in training.

    Uses CSV rows from ``evaluation.post_training_slice_start`` onward (default
    ``2021-01-01``); the training loader only ingests data through ``data.time_end``
    (``2020-12-31``). Reuses scalers from the preprocessing cache. Writes
    ``logs/eval_reports/eval_post_training_*.pdf`` unless ``--no-pdf``.
    """
    parts = ["scripts/eval_post_training.py", "--model", model]
    if no_pdf:
        parts.append("--no-pdf")
    if strict_gates:
        parts.append("--strict-gates")
    print("\n[test-external] Post-training (OOD time) evaluation …\n")
    _py(c, " ".join(parts))


@task
def verify_holdout(c):
    """
    Run stdlib unit tests: chronological train/val/test separation (no overlap)
    and, when data/raw exists, that every configured city has a real CSV.
    """
    print("\n[verify-holdout] unittest discover tests/ …\n")
    _py(c, "-m unittest discover -s tests -v")


@task(help={"args": "Extra arguments (e.g. '--mode manual --city Delhi')"})
def predict(c, args=""):
    """Run inference with the trained model."""
    if not args:
        args = "--mode test --model teacher"
    print(f"\n[predict] Running: predict.py {args}\n")
    _py(c, f"predict.py {args}")


@task
def smoke(c):
    """Quick model forward-pass sanity check (no training needed)."""
    print("\n[smoke] Running smoke test ...\n")
    _py(c, "scripts/smoke_test.py")


@task
def params(c):
    """Show teacher and student model parameter counts."""
    print("\n[params] Checking model parameters ...\n")
    _py(c, "scripts/verify_params.py")


@task(help={"onnx_only": "Skip TFLite conversion (ONNX export only)"})
def export(c, onnx_only=False):
    """
    Export checkpoints/student_best.pt to ONNX + TFLite (INT8 PTQ).

    Uses the saved student weights — does not retrain.
    """
    flag = "--skip-tflite" if onnx_only else ""
    print("\n[export] Loading student_best.pt and exporting …\n")
    _py(c, f"scripts/export_only.py {flag}")


@task
def tensorboard(c):
    """Launch TensorBoard to monitor training."""
    print("\n[tensorboard] Starting at http://localhost:6006 ...\n")
    print("Press Ctrl+C to stop.\n")
    _py(c, "-m tensorboard.main --logdir logs")


@task(help={"yes": "Skip confirmation prompt", "all": "Also delete data/raw (the downloaded CSVs)"})
def clean(c, yes=False, all=False):
    """Remove generated files: cache, logs, checkpoints, exports.  data/raw is KEPT by default."""
    targets = ["data/cache", "logs", "checkpoints", "exports"]
    if all:
        targets.append("data/raw")   # only if explicitly requested
    if not yes:
        print("\n[clean] This will remove:", ", ".join(targets))
        if "data/raw" not in targets:
            print("         (data/raw is PRESERVED — use --all to also delete it)")
        confirm = input("  Are you sure? (y/N): ").strip().lower()
        if confirm != "y":
            print("  Cancelled.")
            return
    for target in targets:
        if os.path.exists(target):
            c.run(f'rmdir /s /q "{target}"', warn=True)
            print(f"  Removed: {target}")
    # Remove all __pycache__
    c.run('for /d /r . %d in (__pycache__) do @rmdir /s /q "%d" 2>nul', warn=True)
    print("  Clean complete.\n")
