# =============================================================
#  Air Quality Intelligence - Smart Environment Setup
#
#  Behaviours:
#   - .venv already exists      -> skip creation, reuse it
#   - Package already at latest -> skip
#   - Package outdated          -> upgrade
#   - Package not installed     -> install
#
#  Run from project root:
#    powershell -ExecutionPolicy Bypass -File scripts\setup.ps1
# =============================================================

$ErrorActionPreference = "SilentlyContinue"

# Resolve project root as parent of scripts\ folder
$ProjectRoot = Split-Path -Parent (Split-Path -Parent $MyInvocation.MyCommand.Path)
Set-Location $ProjectRoot

Write-Host ""
Write-Host "======================================================" -ForegroundColor Cyan
Write-Host "  AIR QUALITY INTELLIGENCE - Smart Environment Setup" -ForegroundColor Cyan
Write-Host "======================================================" -ForegroundColor Cyan
Write-Host ""

$VenvPython = Join-Path $ProjectRoot ".venv\Scripts\python.exe"
$VenvPip    = Join-Path $ProjectRoot ".venv\Scripts\pip.exe"

# ── Step 1: Virtual Environment ───────────────────────────────
Write-Host "[1/5] Checking virtual environment ..." -ForegroundColor Yellow

if (Test-Path $VenvPython) {
    Write-Host "      .venv already exists - skipping creation." -ForegroundColor Green
} else {
    Write-Host "      .venv not found - creating ..." -ForegroundColor Yellow
    python -m venv .venv
    if (-not (Test-Path $VenvPython)) {
        Write-Host "      ERROR: Failed to create .venv." -ForegroundColor Red
        Write-Host "             Make sure Python is installed and on your PATH." -ForegroundColor Red
        exit 1
    }
    Write-Host "      .venv created." -ForegroundColor Green
}

# ── Step 2: Kaggle credentials (env vars or existing kaggle.json) ─
Write-Host ""
Write-Host "[2/5] Checking Kaggle credentials ..." -ForegroundColor Yellow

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
    Write-Host "      Kaggle credentials written from environment variables." -ForegroundColor Green
} elseif (Test-Path $KaggleJson) {
    Write-Host "      kaggle.json found at: $KaggleJson" -ForegroundColor Green
} else {
    Write-Host "      WARNING: No Kaggle credentials configured." -ForegroundColor Yellow
    Write-Host "      Set KAGGLE_USERNAME + KAGGLE_KEY, or place kaggle.json in:" -ForegroundColor Yellow
    Write-Host "        $KaggleJson" -ForegroundColor Yellow
    Write-Host "      Then run:  inv data" -ForegroundColor Yellow
}

# ── Step 3: Upgrade pip itself ────────────────────────────────
Write-Host ""
Write-Host "[3/5] Ensuring pip is up to date ..." -ForegroundColor Yellow
$pipBefore = (& $VenvPip --version 2>&1) -replace "pip ", "" -replace " from.*", ""
& $VenvPython -m pip install --upgrade pip --quiet 2>&1 | Out-Null
$pipAfter  = (& $VenvPip --version 2>&1) -replace "pip ", "" -replace " from.*", ""
if ($pipBefore -eq $pipAfter) {
    Write-Host "      pip $pipAfter - already latest, skipped." -ForegroundColor Green
} else {
    Write-Host "      pip upgraded: $pipBefore -> $pipAfter" -ForegroundColor Green
}

# ── Step 3: Core packages ─────────────────────────────────────
Write-Host ""
Write-Host "[4/5] Checking core packages ..." -ForegroundColor Yellow
Write-Host ""

$corePackages = @(
    @{ PipName = "torch";        IndexUrl = "https://download.pytorch.org/whl/cu128" },
    @{ PipName = "numpy" },
    @{ PipName = "pandas" },
    @{ PipName = "scikit-learn" },
    @{ PipName = "scipy" },
    @{ PipName = "matplotlib" },
    @{ PipName = "seaborn" },
    @{ PipName = "tqdm" },
    @{ PipName = "pyyaml" },
    @{ PipName = "joblib" },
    @{ PipName = "tensorboard" },
    @{ PipName = "invoke" }
)

function Install-Or-Upgrade {
    param(
        [string]$PipName,
        [string]$IndexUrl = ""
    )

    $showOutput  = & $VenvPip show $PipName 2>&1
    $isInstalled = ($LASTEXITCODE -eq 0)

    if ($isInstalled) {
        $currentVer = ($showOutput | Where-Object { $_ -match "^Version:" }) -replace "Version:\s*", ""

        if ($IndexUrl -ne "") {
            $latestInfo = & $VenvPip index versions $PipName --index-url $IndexUrl 2>&1 | Select-Object -First 1
        } else {
            $latestInfo = & $VenvPip index versions $PipName 2>&1 | Select-Object -First 1
        }

        $latestVer = ""
        if ($latestInfo -match "\((.+?)\)") {
            $allVersions = $Matches[1] -split ",\s*"
            $latestVer   = $allVersions[0].Trim()
        }

        if ($latestVer -ne "" -and $latestVer -ne $currentVer) {
            Write-Host ("  UPGRADING  {0,-20} {1} -> {2}" -f $PipName, $currentVer, $latestVer) -ForegroundColor White
            if ($IndexUrl -ne "") {
                & $VenvPip install --upgrade $PipName --index-url $IndexUrl --quiet 2>&1 | Out-Null
            } else {
                & $VenvPip install --upgrade $PipName --quiet 2>&1 | Out-Null
            }
            Write-Host ("  [OK] Upgraded {0} to v{1}" -f $PipName, $latestVer) -ForegroundColor Green
        } else {
            Write-Host ("  SKIP       {0,-20} already at latest v{1}" -f $PipName, $currentVer) -ForegroundColor Gray
        }
    } else {
        Write-Host ("  INSTALLING {0,-20} not found" -f $PipName) -ForegroundColor White
        if ($IndexUrl -ne "") {
            & $VenvPip install $PipName --index-url $IndexUrl --quiet 2>&1 | Out-Null
        } else {
            & $VenvPip install $PipName --quiet 2>&1 | Out-Null
        }
        $ver = (& $VenvPip show $PipName 2>&1 | Where-Object { $_ -match "^Version:" }) -replace "Version:\s*", ""
        Write-Host ("  [OK] Installed {0} v{1}" -f $PipName, $ver) -ForegroundColor Green
    }
}

foreach ($pkg in $corePackages) {
    $idx = if ($pkg.IndexUrl) { $pkg.IndexUrl } else { "" }
    Install-Or-Upgrade -PipName $pkg.PipName -IndexUrl $idx
}

# ── Step 4: Optional TFLite packages ─────────────────────────
Write-Host ""
Write-Host "[5/5] Checking optional TFLite export packages ..." -ForegroundColor Yellow
Write-Host ""

$optionalPackages = @(
    @{ PipName = "onnxscript" },
    @{ PipName = "onnx" },
    @{ PipName = "onnxruntime" },
    @{ PipName = "tensorflow-cpu" },
    @{ PipName = "onnx2tf" }
)

foreach ($pkg in $optionalPackages) {
    try {
        Install-Or-Upgrade -PipName $pkg.PipName
    } catch {
        Write-Host ("  [WARN] {0} skipped (non-fatal)" -f $pkg.PipName) -ForegroundColor Yellow
    }
}

# ── Write VS Code settings ────────────────────────────────────
$VscodeDir    = Join-Path $ProjectRoot ".vscode"
$SettingsPath = Join-Path $VscodeDir "settings.json"
if (-not (Test-Path $SettingsPath)) {
    New-Item -ItemType Directory -Path $VscodeDir -Force | Out-Null
    $l1 = '{'
    $l2 = '    "python.defaultInterpreterPath": "${workspaceFolder}/.venv/Scripts/python.exe",'
    $l3 = '    "python.terminal.activateEnvironment": true,'
    $l4 = '    "python.terminal.activateEnvInCurrentTerminal": true'
    $l5 = '}'
    ($l1, $l2, $l3, $l4, $l5) | Set-Content -Path $SettingsPath -Encoding UTF8
    Write-Host ""
    Write-Host "  VS Code settings written to .vscode\settings.json" -ForegroundColor Green
}

# ── Verify imports ────────────────────────────────────────────
Write-Host ""
Write-Host "------------------------------------------------------" -ForegroundColor Gray
Write-Host " Verifying critical imports ..." -ForegroundColor Cyan
Write-Host "------------------------------------------------------" -ForegroundColor Gray
Write-Host ""

$verifyScript = @"
checks = [
    ('torch',       'torch'),
    ('numpy',       'numpy'),
    ('pandas',      'pandas'),
    ('sklearn',     'sklearn'),
    ('scipy',       'scipy'),
    ('matplotlib',  'matplotlib'),
    ('tensorboard', 'tensorboard'),
    ('invoke',      'invoke'),
]
all_ok = True
for label, mod in checks:
    try:
        m = __import__(mod)
        ver = getattr(m, '__version__', 'ok')
        print(f'  OK   {label:<15} v{ver}')
    except ImportError as e:
        print(f'  FAIL {label:<15} {e}')
        all_ok = False
print()
print('All core packages OK' if all_ok else 'Some packages FAILED - re-run the script')
"@

& $VenvPython -c $verifyScript 2>&1 | ForEach-Object { Write-Host $_ }

# ── Done ──────────────────────────────────────────────────────
Write-Host ""
Write-Host "======================================================" -ForegroundColor Cyan
Write-Host "  SETUP COMPLETE" -ForegroundColor Cyan
Write-Host "======================================================" -ForegroundColor Cyan
Write-Host ""
Write-Host "  Activate env : .\.venv\Scripts\Activate.ps1" -ForegroundColor Gray
Write-Host "  Then use inv : inv smoke | inv train | inv predict" -ForegroundColor Gray
Write-Host ""

& "$ProjectRoot\.venv\Scripts\Activate.ps1"
Write-Host ".venv is now active. Use 'inv' to run tasks." -ForegroundColor Green
Write-Host ""
