# Full overnight pipeline: clear data -> data-cities -> verify 29 cities -> train teacher+student
$ErrorActionPreference = "Stop"
$ProjectRoot = Split-Path -Parent (Split-Path -Parent $MyInvocation.MyCommand.Path)
Set-Location $ProjectRoot

$VenvPython = Join-Path $ProjectRoot ".venv\Scripts\python.exe"
$Inv = Join-Path $ProjectRoot ".venv\Scripts\inv.exe"
$LogDir = Join-Path $ProjectRoot "logs"
$SummaryPath = Join-Path $LogDir "training-summary.txt"
$PipelineLog = Join-Path $LogDir "overnight-pipeline.log"

New-Item -ItemType Directory -Path $LogDir -Force | Out-Null

function Log($msg) {
    $line = "[$(Get-Date -Format 'yyyy-MM-dd HH:mm:ss')] $msg"
    Write-Host $line
    Add-Content -Path $PipelineLog -Value $line
}

function Verify-Cities {
    $out = & $VenvPython -c @"
import yaml, os, sys
cfg = yaml.safe_load(open('config.yaml'))
raw = os.path.join('data', 'raw')
expected = [c['name'].lower() for c in cfg['data']['cities']]
found = {f.replace('.csv','') for f in os.listdir(raw) if f.endswith('.csv')}
missing = [c for c in expected if c not in found]
print(f'EXPECTED={len(expected)}')
print(f'FOUND={len(found)}')
print(f'MISSING={len(missing)}')
if missing:
    print('MISSING_LIST=' + ','.join(missing))
    sys.exit(1)
"@
    return $LASTEXITCODE -eq 0
}

Log "=== OVERNIGHT PIPELINE START ==="

# 1. Clear city data and training artifacts
Log "Clearing data/raw, cache, processed, checkpoints, vayu cache ..."
@(
    (Join-Path $ProjectRoot "data\raw"),
    (Join-Path $ProjectRoot "data\cache"),
    (Join-Path $ProjectRoot "data\processed"),
    (Join-Path $ProjectRoot "checkpoints")
) | ForEach-Object {
    if (Test-Path $_) { Remove-Item $_ -Recurse -Force }
    New-Item -ItemType Directory -Path $_ -Force | Out-Null
}
$vayu = Join-Path $ProjectRoot "data\vayu_raw.csv"
if (Test-Path $vayu) { Remove-Item $vayu -Force }
Log "Cleared."

# 2. Verify packages
Log "Verifying packages ..."
& $VenvPython (Join-Path $ProjectRoot "scripts\verify_imports.py")
if ($LASTEXITCODE -ne 0) {
    Log "Package verify failed - running setup.ps1 ..."
    powershell -ExecutionPolicy Bypass -File (Join-Path $ProjectRoot "scripts\setup.ps1")
    if ($LASTEXITCODE -ne 0) { throw "setup.ps1 failed" }
}
Log "Packages OK."

# 3. Download / build 29 cities
Log "Running inv data-cities (fresh download) ..."
& $Inv data-cities 2>&1 | Tee-Object -FilePath (Join-Path $LogDir "data-cities.log") -Append
if ($LASTEXITCODE -ne 0) { throw "data-cities failed (exit $LASTEXITCODE)" }

if (-not (Verify-Cities)) {
    Log "City count check failed - retrying data-cities once ..."
    & $Inv data-cities 2>&1 | Tee-Object -FilePath (Join-Path $LogDir "data-cities-retry.log") -Append
    if (-not (Verify-Cities)) { throw "Expected 29 cities in data/raw but verification failed" }
}
Log "29 cities verified in data/raw."

# 4. Train teacher + student (skip TFLite export; ONNX optional later)
Log "Starting inv train (teacher + student, skip export/viz) ..."
$trainLog = Join-Path $LogDir "train.log"
$prevEap = $ErrorActionPreference
$ErrorActionPreference = 'Continue'
& $Inv train --args="--skip-export --skip-viz" *>&1 | Tee-Object -FilePath $trainLog -Append
$trainExit = $LASTEXITCODE
$ErrorActionPreference = $prevEap
if ($trainExit -ne 0) { throw "inv train failed (exit $trainExit)" }

$teacherCkpt = Join-Path $ProjectRoot "checkpoints\teacher_best.pt"
$studentCkpt = Join-Path $ProjectRoot "checkpoints\student_best.pt"
if (-not (Test-Path $teacherCkpt)) { throw "teacher_best.pt not found after training" }
if (-not (Test-Path $studentCkpt)) { throw "student_best.pt not found after training" }

Log "Checkpoints: teacher=$([math]::Round((Get-Item $teacherCkpt).Length/1MB,2)) MB, student=$([math]::Round((Get-Item $studentCkpt).Length/1MB,2)) MB"

# 5. Write summary from train log
$summary = @(
    "BREATHE ML TRAINING SUMMARY",
    "Generated: $(Get-Date -Format 'yyyy-MM-dd HH:mm:ss')",
    "",
    "Data: 29 cities in data/raw (fresh download)",
    "Teacher checkpoint: checkpoints/teacher_best.pt",
    "Student checkpoint: checkpoints/student_best.pt",
    "",
    "--- Metrics (from train.log) ---"
)
if (Test-Path $trainLog) {
    $lines = Get-Content $trainLog
    $inBlock = $false
    foreach ($line in $lines) {
        if ($line -match "MODEL COMPARISON SUMMARY") { $inBlock = $true }
        if ($inBlock) { $summary += $line }
        if ($inBlock -and $line -match "^=+$" -and ($summary.Count -gt 10)) { break }
    }
    $summary += ""
    $summary += "--- Last 30 log lines ---"
    $summary += ($lines | Select-Object -Last 30)
}
$summary | Set-Content -Path $SummaryPath -Encoding UTF8
Log "Summary written to $SummaryPath"
Log "=== OVERNIGHT PIPELINE COMPLETE ==="
