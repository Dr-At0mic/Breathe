#!/bin/bash
# Setup Garage bucket and access keys for Breathe API
# Requires: curl, jq (optional)
# Usage: GARAGE_ADMIN_TOKEN=xxx ./setup-garage.sh

set -e

GARAGE_ADMIN_URL="${GARAGE_ADMIN_URL:-http://localhost:3903}"
GARAGE_ADMIN_TOKEN="${GARAGE_ADMIN_TOKEN:-ef44683be13be4b014b665ffb6180499c4e462cf05351883051eec12013b5720}"
BUCKET_NAME="${GARAGE_BUCKET:-breathe}"

echo "Garage Admin URL: $GARAGE_ADMIN_URL"
echo "Bucket: $BUCKET_NAME"

# Create bucket
echo -e "\nCreating bucket '$BUCKET_NAME'..."
if curl -sf -X POST "$GARAGE_ADMIN_URL/v2/CreateBucket" \
  -H "Authorization: Bearer $GARAGE_ADMIN_TOKEN" \
  -H "Content-Type: application/json" \
  -d "{\"localAlias\":\"$BUCKET_NAME\"}" > /dev/null 2>&1; then
  echo "Bucket created."
else
  echo "Bucket may already exist (or error). Continuing..."
fi

# Create access key
echo -e "\nCreating access key..."
KEY_RESP=$(curl -sf -X POST "$GARAGE_ADMIN_URL/v2/CreateKey" \
  -H "Authorization: Bearer $GARAGE_ADMIN_TOKEN" \
  -H "Content-Type: application/json" \
  -d '{"name":"breathe-api"}')

ACCESS_KEY=$(echo "$KEY_RESP" | grep -o '"accessKeyId":"[^"]*"' | cut -d'"' -f4)
SECRET_KEY=$(echo "$KEY_RESP" | grep -o '"secretAccessKey":"[^"]*"' | cut -d'"' -f4)

if [ -z "$ACCESS_KEY" ] || [ -z "$SECRET_KEY" ]; then
  echo "Failed to parse key response. Install jq for better parsing:"
  echo "$KEY_RESP" | head -5
  exit 1
fi

# Get bucket ID and allow key
BUCKET_ID=$(curl -sf "$GARAGE_ADMIN_URL/v2/ListBuckets" \
  -H "Authorization: Bearer $GARAGE_ADMIN_TOKEN" | grep -o "\"id\":\"[^\"]*\"\"localAlias\":\"$BUCKET_NAME\"" | head -1 | cut -d'"' -f4 || true)
if [ -n "$BUCKET_ID" ]; then
  curl -sf -X POST "$GARAGE_ADMIN_URL/v2/AllowBucketKey" \
    -H "Authorization: Bearer $GARAGE_ADMIN_TOKEN" \
    -H "Content-Type: application/json" \
    -d "{\"key\":\"$ACCESS_KEY\",\"bucket\":\"$BUCKET_ID\",\"read\":true,\"write\":true}" > /dev/null
  echo "Key permissions set on bucket."
fi

echo -e "\n=== Add these to your .env or docker-compose ==="
echo "GARAGE_ACCESS_KEY=$ACCESS_KEY"
echo "GARAGE_SECRET_KEY=$SECRET_KEY"
echo -e "\nIMPORTANT: Save the secret key - it won't be shown again!"
