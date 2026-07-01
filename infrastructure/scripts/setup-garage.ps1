# Setup Garage bucket and access keys for Breathe API
# Requires: GARAGE_ADMIN_TOKEN (admin_token from garage.toml)
# Prerequisite: Garage running with cluster layout applied (script auto-applies on single-node Docker).

$GarageAdminUrl = if ($env:GARAGE_ADMIN_URL) { $env:GARAGE_ADMIN_URL } else { "http://localhost:3903" }
$AdminToken = if ($env:GARAGE_ADMIN_TOKEN) { $env:GARAGE_ADMIN_TOKEN } else { "ef44683be13be4b014b665ffb6180499c4e462cf05351883051eec12013b5720" }
$BucketName = if ($env:GARAGE_BUCKET) { $env:GARAGE_BUCKET } else { "breathe" }
$GarageContainer = if ($env:GARAGE_CONTAINER) { $env:GARAGE_CONTAINER } else { "breathe-garage" }

$headers = @{ Authorization = "Bearer $AdminToken"; "Content-Type" = "application/json" }

function Ensure-GarageLayout {
    try {
        Invoke-RestMethod -Uri "$GarageAdminUrl/v2/ListBuckets" -Method GET -Headers @{ Authorization = "Bearer $AdminToken" } | Out-Null
        return
    } catch {
        if ($_.Exception.Message -notmatch 'Layout not ready') { throw }
    }

    Write-Host "Garage layout not ready — applying single-node layout via Docker..." -ForegroundColor Yellow
    $status = docker exec $GarageContainer /garage -c /etc/garage.toml status 2>&1 | Out-String
    if ($status -notmatch 'ID\s+Hostname\s+Address') { throw "Could not read Garage node status from $GarageContainer" }
    $nodeId = ($status -split "`n" | Where-Object { $_ -match '^\S{16}\s' } | Select-Object -First 1) -replace '^(\S{16}).*','$1'
    if (-not $nodeId) { throw "Could not parse Garage node ID" }

    docker exec $GarageContainer /garage -c /etc/garage.toml layout assign -z dc1 -c 1GB $nodeId | Out-Null
    docker exec $GarageContainer /garage -c /etc/garage.toml layout apply --version 1 | Out-Null
    Write-Host "Garage layout applied." -ForegroundColor Green
}

function Find-BucketId($listRes) {
    $buckets = if ($listRes.buckets) { $listRes.buckets } elseif ($listRes -is [array]) { $listRes } else { @($listRes) }
    foreach ($b in $buckets) {
        if ($b.globalAliases -contains $BucketName) { return $b.id }
        foreach ($la in @($b.localAliases)) {
            if ($la.alias -eq $BucketName) { return $b.id }
        }
    }
    return $null
}

Write-Host "Garage Admin URL: $GarageAdminUrl" -ForegroundColor Cyan
Write-Host "Bucket: $BucketName" -ForegroundColor Cyan

Ensure-GarageLayout

Write-Host "`nCreating access key..." -ForegroundColor Yellow
$keyRes = Invoke-RestMethod -Uri "$GarageAdminUrl/v2/CreateKey" -Method POST -Headers $headers -Body '{"name":"breathe-api"}'
$accessKey = $keyRes.accessKeyId
$secretKey = $keyRes.secretAccessKey
Write-Host "Access key created. ID: $accessKey" -ForegroundColor Green

Write-Host "`nCreating bucket '$BucketName'..." -ForegroundColor Yellow
$bucketId = $null
try {
    $bucketBody = (@{ globalAlias = $BucketName } | ConvertTo-Json -Compress)
    $bucketRes = Invoke-RestMethod -Uri "$GarageAdminUrl/v2/CreateBucket" -Method POST -Headers $headers -Body $bucketBody
    $bucketId = $bucketRes.id
    Write-Host "Bucket created. ID: $bucketId" -ForegroundColor Green
} catch {
    Write-Host "Bucket may already exist. Fetching bucket ID..." -ForegroundColor Yellow
    $listRes = Invoke-RestMethod -Uri "$GarageAdminUrl/v2/ListBuckets" -Method GET -Headers @{ Authorization = "Bearer $AdminToken" }
    $bucketId = Find-BucketId $listRes
    if (-not $bucketId) {
        Write-Host "Error: $_" -ForegroundColor Red
        exit 1
    }
}

if ($bucketId) {
    $allowBody = (@{
        accessKeyId = $accessKey
        bucketId = $bucketId
        permissions = @{ read = $true; write = $true; owner = $true }
    } | ConvertTo-Json -Compress)
    Invoke-RestMethod -Uri "$GarageAdminUrl/v2/AllowBucketKey" -Method POST -Headers $headers -Body $allowBody | Out-Null
    Write-Host "Key permissions set on bucket." -ForegroundColor Green
}

Write-Host "`n=== Add these to your .env or docker-compose ===" -ForegroundColor Magenta
Write-Host "GARAGE_ACCESS_KEY=$accessKey"
Write-Host "GARAGE_SECRET_KEY=$secretKey"
Write-Host "`nIMPORTANT: Save the secret key - it will not be shown again!" -ForegroundColor Red
