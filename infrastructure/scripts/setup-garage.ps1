# Setup Garage bucket and access keys for Breathe API
# Requires: GARAGE_ADMIN_TOKEN (admin_token from garage.toml)
# Default: uses token from docker/garage.toml

$GarageAdminUrl = $env:GARAGE_ADMIN_URL ?? "http://localhost:3903"
$AdminToken = $env:GARAGE_ADMIN_TOKEN ?? "ef44683be13be4b014b665ffb6180499c4e462cf05351883051eec12013b5720"
$BucketName = $env:GARAGE_BUCKET ?? "breathe"

Write-Host "Garage Admin URL: $GarageAdminUrl" -ForegroundColor Cyan
Write-Host "Bucket: $BucketName" -ForegroundColor Cyan

# Create bucket
Write-Host "`nCreating bucket '$BucketName'..." -ForegroundColor Yellow
$bucketId = $null
try {
    $bucketRes = Invoke-RestMethod -Uri "$GarageAdminUrl/v2/CreateBucket" -Method "POST" `
        -Headers @{ "Authorization" = "Bearer $AdminToken"; "Content-Type" = "application/json" } `
        -Body ('{"localAlias":"' + $BucketName + '"}')
    $bucketId = $bucketRes.id
    Write-Host "Bucket created. ID: $bucketId" -ForegroundColor Green
} catch {
    Write-Host "Bucket may already exist. Fetching bucket ID..." -ForegroundColor Yellow
    try {
        $listRes = Invoke-RestMethod -Uri "$GarageAdminUrl/v2/ListBuckets" -Method "GET" -Headers @{ "Authorization" = "Bearer $AdminToken" }
        $buckets = if ($listRes.buckets) { $listRes.buckets } elseif ($listRes -is [array]) { $listRes } else { @($listRes) }
        $b = $buckets | Where-Object { $_.localAlias -eq $BucketName } | Select-Object -First 1
        if ($b) { $bucketId = $b.id }
    } catch {}
    if (-not $bucketId) {
        Write-Host "Error: $_" -ForegroundColor Red
        exit 1
    }
}

# Create access key
Write-Host "`nCreating access key..." -ForegroundColor Yellow
$keyRes = Invoke-RestMethod -Uri "$GarageAdminUrl/v2/CreateKey" -Method "POST" `
    -Headers @{ "Authorization" = "Bearer $AdminToken"; "Content-Type" = "application/json" } `
    -Body '{"name":"breathe-api"}'
$accessKey = $keyRes.accessKeyId
$secretKey = $keyRes.secretAccessKey
Write-Host "Access key created. ID: $accessKey" -ForegroundColor Green

# Allow key on bucket
if ($bucketId) {
    $allowBody = '{"accessKeyId":"' + $accessKey + '","bucketId":"' + $bucketId + '","permissions":{"read":true,"write":true,"owner":true}}'
    Invoke-RestMethod -Uri "$GarageAdminUrl/v2/AllowBucketKey" -Method "POST" -Headers @{ "Authorization" = "Bearer $AdminToken"; "Content-Type" = "application/json" } -Body $allowBody | Out-Null
    Write-Host "Key permissions set on bucket." -ForegroundColor Green
}

Write-Host "`n=== Add these to your .env or docker-compose ===" -ForegroundColor Magenta
Write-Host "GARAGE_ACCESS_KEY=$accessKey"
Write-Host "GARAGE_SECRET_KEY=$secretKey"
Write-Host "`nIMPORTANT: Save the secret key - it won't be shown again!" -ForegroundColor Red
