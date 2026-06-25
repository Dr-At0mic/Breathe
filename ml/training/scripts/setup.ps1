# =============================================================
#  Air Quality Intelligence - Smart Environment Setup
#
#  Installs every package required for: data prep, training,
#  evaluation, ONNX export, and serving parity checks.
#
#  Run from ml/training:
#    powershell -ExecutionPolicy Bypass -File scripts\setup.ps1
# =============================================================

$ErrorActionPreference = "Stop"

$ProjectRoot = Split-Path -Parent (Split-Path -Parent $MyInvocation.MyCommand.Path)
Set-Location $ProjectRoot

Write-Host ""
Write-Host "======================================================" -ForegroundColor Cyan
Write-Host "  BREATHE ML TRAINING - Environment Setup" -ForegroundColor Cyan
Write-Host "======================================================" -ForegroundColor Cyan
Write-Host ""

$VenvPython = Join-Path $ProjectRoot ".venv\Scripts\python.exe"
$VenvPip    = Join-Path $ProjectRoot ".venv\Scripts\pip.exe"
$ReqFile    = Join-Path $ProjectRoot "requirements.txt"

function Resolve-PythonLauncher {
    # Prefer 3.12 / 3.11 for PyTorch wheel compatibility.
    foreach ($ver in @("3.12", "3.11", "3.13")) {
        $out = & py -$ver -c "import sys; print(sys.version)" 2>$null
        if ($LASTEXITCODE -eq 0) {
            return @{ Flag = "-$ver"; Version = ($out -split "`n")[0] }
        }
    }
    return $null
}

function Test-TorchImport {
    param([string]$PythonExe)
    $prev = $ErrorActionPreference
    $ErrorActionPreference = 'SilentlyContinue'
    $out = & $PythonExe -c "import torch; print(torch.__version__)" 2>$null
    $ok = ($LASTEXITCODE -eq 0) -and ($out -match '\d')
    $ErrorActionPreference = $prev
    return $ok
}

function Invoke-Pip {
    param(
        [string[]]$PipArgs,
        [string]$Label = "pip"
    )
    Write-Host "  > python -m pip $($PipArgs -join ' ')" -ForegroundColor DarkGray
    & $VenvPython -m pip @PipArgs
    if ($LASTEXITCODE -ne 0) {
        throw "$Label failed (exit $LASTEXITCODE)"
    }
}

# ── Step 1: Virtual Environment ───────────────────────────────
Write-Host "[1/6] Virtual environment ..." -ForegroundColor Yellow

$recreateVenv = $false
if (Test-Path $VenvPython) {
    $pyVer = & $VenvPython -c "import sys; print(f'{sys.version_info.major}.{sys.version_info.minor}')" 2>$null
  Write-Host "      .venv exists (Python $pyVer)" -ForegroundColor Green
    if ($pyVer -eq "3.14" -and -not (Test-TorchImport $VenvPython)) {
        Write-Host '      Python 3.14 without torch - will recreate venv with 3.12/3.11.' -ForegroundColor Yellow
        $recreateVenv = $true
    }
} else {
    $recreateVenv = $true
}

if ($recreateVenv) {
    if (Test-Path (Join-Path $ProjectRoot ".venv")) {
        Remove-Item -Recurse -Force (Join-Path $ProjectRoot ".venv")
    }
    $launcher = Resolve-PythonLauncher
    if ($launcher) {
        Write-Host "      Creating .venv with py $($launcher.Flag) ($($launcher.Version)) ..." -ForegroundColor Yellow
        & py $launcher.Flag -m venv .venv
    } else {
        Write-Host "      Creating .venv with default python ..." -ForegroundColor Yellow
        python -m venv .venv
    }
    if (-not (Test-Path $VenvPython)) {
        Write-Host "      ERROR: Failed to create .venv." -ForegroundColor Red
        exit 1
    }
    Write-Host "      .venv created." -ForegroundColor Green
}

# ── Step 2: Kaggle credentials ────────────────────────────────
Write-Host ""
Write-Host '[2/6] Kaggle credentials (optional, for inv data) ...' -ForegroundColor Yellow

$KaggleDir  = Join-Path $env:USERPROFILE ".kaggle"
$KaggleJson = Join-Path $KaggleDir "kaggle.json"
$envUser    = $env:KAGGLE_USERNAME
$envKey     = if ($env:KAGGLE_KEY) { $env:KAGGLE_KEY } else { $env:KAGGLE_API_TOKEN }

if ($envUser -and $envKey) {
    if (-not (Test-Path $KaggleDir)) {
        New-Item -ItemType Directory -Path $KaggleDir -Force | Out-Null
    }
    $tokenContent = (@{ username = $envUser; key = $envKey } | ConvertTo-Json -Compress)
    Set-Content -Path $KaggleJson -Value $tokenContent -Encoding UTF8
    icacls $KaggleJson /inheritance:r /grant:r "${env:USERNAME}:F" 2>&1 | Out-Null
    Write-Host "      Credentials written from environment variables." -ForegroundColor Green
} elseif (Test-Path $KaggleJson) {
    Write-Host "      kaggle.json found." -ForegroundColor Green
} else {
    Write-Host '      Not configured (OK for inv data-cities; needed for inv data).' -ForegroundColor Yellow
}

# ── Step 3: Upgrade pip ───────────────────────────────────────
Write-Host ""
Write-Host "[3/6] Upgrading pip ..." -ForegroundColor Yellow
Invoke-Pip -PipArgs @("install", "--upgrade", "pip", "wheel", "setuptools>=70,<82") -Label "pip bootstrap"

# ── Step 4: PyTorch (CUDA then CPU fallback) ──────────────────
Write-Host ""
Write-Host "[4/6] PyTorch ..." -ForegroundColor Yellow

if (Test-TorchImport $VenvPython) {
    $tv = & $VenvPython -c "import torch; print(torch.__version__)"
    Write-Host "      torch $tv already installed." -ForegroundColor Green
} else {
    $torchInstalled = $false
    foreach ($spec in @(
        @{ Label = "CUDA 12.8"; Args = @("install", "torch", "torchvision", "torchaudio", "--index-url", "https://download.pytorch.org/whl/cu128") },
        @{ Label = "CPU";      Args = @("install", "torch", "torchvision", "torchaudio", "--index-url", "https://download.pytorch.org/whl/cpu") },
        @{ Label = "PyPI";     Args = @("install", "torch", "torchvision", "torchaudio") }
    )) {
        Write-Host "      Trying torch ($($spec.Label)) ..." -ForegroundColor White
        try {
            Invoke-Pip -PipArgs $spec.Args -Label "torch $($spec.Label)"
            if (Test-TorchImport $VenvPython) {
                $torchInstalled = $true
                break
            }
        } catch {
            Write-Host "      $($spec.Label) install failed: $_" -ForegroundColor Yellow
        }
    }
    if (-not $torchInstalled) {
        Write-Host "      ERROR: Could not install PyTorch. Install Python 3.11 or 3.12 and re-run." -ForegroundColor Red
        exit 1
    }
    $tv = & $VenvPython -c "import torch; print(torch.__version__)"
    Write-Host "      torch $tv installed." -ForegroundColor Green
}

# ── Step 5: requirements.txt (all other training deps) ────────
Write-Host ""
Write-Host "[5/6] requirements.txt (scientific stack, invoke, onnx, data tools) ..." -ForegroundColor Yellow
if (-not (Test-Path $ReqFile)) {
    throw "Missing $ReqFile"
}
Invoke-Pip -PipArgs @("install", "-r", $ReqFile) -Label "requirements.txt"

# ── Step 6: Optional TFLite export (off by default — conflicts with training stack) ─
if ($env:INSTALL_TFLITE -eq "1") {
    Write-Host ""
    Write-Host '[6/6] Optional TFLite export packages (INSTALL_TFLITE=1) ...' -ForegroundColor Yellow
    foreach ($pkg in @("tensorflow-cpu", "onnx2tf")) {
        try {
            Invoke-Pip -PipArgs @("install", $pkg) -Label $pkg
            Write-Host "      $pkg installed." -ForegroundColor Green
        } catch {
            Write-Host "      $pkg skipped: $_" -ForegroundColor Yellow
        }
    }
} else {
    Write-Host ""
    Write-Host '[6/6] Skipping TFLite stack (set INSTALL_TFLITE=1 to enable).' -ForegroundColor Gray
}

# ── VS Code settings ──────────────────────────────────────────
$VscodeDir    = Join-Path $ProjectRoot ".vscode"
$SettingsPath = Join-Path $VscodeDir "settings.json"
if (-not (Test-Path $SettingsPath)) {
    New-Item -ItemType Directory -Path $VscodeDir -Force | Out-Null
    @'
{
    "python.defaultInterpreterPath": "${workspaceFolder}/.venv/Scripts/python.exe",
    "python.terminal.activateEnvironment": true,
    "python.terminal.activateEnvInCurrentTerminal": true
}
'@ | Set-Content -Path $SettingsPath -Encoding UTF8
}

# ── Verify all critical imports ───────────────────────────────
Write-Host ""
Write-Host "------------------------------------------------------" -ForegroundColor Gray
Write-Host " Verifying imports ..." -ForegroundColor Cyan
Write-Host "------------------------------------------------------" -ForegroundColor Gray

$VerifyScript = Join-Path $ProjectRoot "scripts\verify_imports.py"
& $VenvPython $VerifyScript
if ($LASTEXITCODE -ne 0) {
    Write-Host ""
    Write-Host 'Setup incomplete - fix errors above and re-run setup.ps1' -ForegroundColor Red
    exit 1
}

Write-Host ""
Write-Host "======================================================" -ForegroundColor Cyan
Write-Host "  SETUP COMPLETE" -ForegroundColor Cyan
Write-Host "======================================================" -ForegroundColor Cyan
Write-Host ""
Write-Host '  Activate : .\.venv\Scripts\Activate.ps1' -ForegroundColor Gray
Write-Host '  Data     : inv data-cities' -ForegroundColor Gray
Write-Host '  Train    : inv train' -ForegroundColor Gray
Write-Host ""
