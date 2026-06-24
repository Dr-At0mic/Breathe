# Start Breathe stack: PostgreSQL, Garage, API
# Run from backend directory

$ErrorActionPreference = "Stop"

Write-Host "Starting Breathe stack..." -ForegroundColor Cyan

# Start infra (postgres + garage) first
Write-Host "`nStarting PostgreSQL and Garage..." -ForegroundColor Yellow
docker compose up -d postgres garage

# Wait for Garage to be healthy
Write-Host "Waiting for Garage to be ready..." -ForegroundColor Yellow
$maxAttempts = 30
$attempt = 0
do {
    Start-Sleep -Seconds 2
    try {
        $health = Invoke-RestMethod -Uri "http://localhost:3903/health" -TimeoutSec 5 -ErrorAction SilentlyContinue
        if ($health) { break }
    } catch {}
    $attempt++
    if ($attempt -ge $maxAttempts) {
        Write-Host "Garage did not become ready in time." -ForegroundColor Red
        exit 1
    }
} while ($true)
Write-Host "Garage is ready." -ForegroundColor Green

# Check if Garage credentials are set
if (-not $env:GARAGE_ACCESS_KEY -or -not $env:GARAGE_SECRET_KEY) {
    Write-Host "`nGARAGE_ACCESS_KEY and GARAGE_SECRET_KEY not set." -ForegroundColor Yellow
    Write-Host "Run: .\scripts\setup-garage.ps1" -ForegroundColor Yellow
    Write-Host "Then add the output to .env and run this script again." -ForegroundColor Yellow
    Write-Host "`nStarting API without Garage storage (avatars/reports will use fallback)..." -ForegroundColor Yellow
}

# Start garage-webui (optional)
docker compose up -d garage-webui 2>$null

# Start API
Write-Host "`nStarting API..." -ForegroundColor Yellow
docker compose up -d api

Write-Host "`n=== Breathe stack is running ===" -ForegroundColor Green
Write-Host "API:         http://localhost:3000/v1" -ForegroundColor White
Write-Host "Garage WebUI: http://localhost:3909" -ForegroundColor White
Write-Host "PostgreSQL:  localhost:5432 (breathe/breathe)" -ForegroundColor White
Write-Host "`nLogs: docker compose logs -f api" -ForegroundColor Gray
