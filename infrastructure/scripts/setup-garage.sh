#!/bin/bash
# Setup Garage bucket and access keys for Breathe API
# Requires: curl
# Usage: GARAGE_ADMIN_TOKEN=xxx ./setup-garage.sh

set -e

GARAGE_ADMIN_URL="${GARAGE_ADMIN_URL:-http://localhost:3903}"
GARAGE_ADMIN_TOKEN="${GARAGE_ADMIN_TOKEN:-ef44683be13be4b014b665ffb6180499c4e462cf05351883051eec12013b5720}"
BUCKET_NAME="${GARAGE_BUCKET:-breathe}"
GARAGE_CONTAINER="${GARAGE_CONTAINER:-breathe-garage}"

echo "Garage Admin URL: $GARAGE_ADMIN_URL"
echo "Bucket: $BUCKET_NAME"

ensure_layout() {
  if curl -sf "$GARAGE_ADMIN_URL/v2/ListBuckets" \
    -H "Authorization: Bearer $GARAGE_ADMIN_TOKEN" > /dev/null 2>&1; then
    return 0
  fi
  echo "Garage layout not ready — applying single-node layout via Docker..."
  NODE_ID=$(docker exec "$GARAGE_CONTAINER" /garage -c /etc/garage.toml status 2>/dev/null \
    | awk '/^[0-9a-f]{16}[[:space:]]/ { print $1; exit }')
  if [ -z "$NODE_ID" ]; then
    echo "Could not read Garage node ID from $GARAGE_CONTAINER" >&2
    exit 1
  fi
  docker exec "$GARAGE_CONTAINER" /garage -c /etc/garage.toml layout assign -z dc1 -c 1GB "$NODE_ID" > /dev/null
  docker exec "$GARAGE_CONTAINER" /garage -c /etc/garage.toml layout apply --version 1 > /dev/null
  echo "Garage layout applied."
}

ensure_layout

echo -e "\nCreating access key..."
KEY_RESP=$(curl -sf -X POST "$GARAGE_ADMIN_URL/v2/CreateKey" \
  -H "Authorization: Bearer $GARAGE_ADMIN_TOKEN" \
  -H "Content-Type: application/json" \
  -d '{"name":"breathe-api"}')

ACCESS_KEY=$(echo "$KEY_RESP" | grep -o '"accessKeyId":"[^"]*"' | cut -d'"' -f4)
SECRET_KEY=$(echo "$KEY_RESP" | grep -o '"secretAccessKey":"[^"]*"' | cut -d'"' -f4)

if [ -z "$ACCESS_KEY" ] || [ -z "$SECRET_KEY" ]; then
  echo "Failed to parse key response:" >&2
  echo "$KEY_RESP" | head -5 >&2
  exit 1
fi

echo "Access key created. ID: $ACCESS_KEY"

echo -e "\nCreating bucket '$BUCKET_NAME'..."
if ! curl -sf -X POST "$GARAGE_ADMIN_URL/v2/CreateBucket" \
  -H "Authorization: Bearer $GARAGE_ADMIN_TOKEN" \
  -H "Content-Type: application/json" \
  -d "{\"globalAlias\":\"$BUCKET_NAME\"}" > /dev/null 2>&1; then
  echo "Bucket may already exist (or error). Continuing..."
fi

BUCKET_ID=$(curl -sf "$GARAGE_ADMIN_URL/v2/ListBuckets" \
  -H "Authorization: Bearer $GARAGE_ADMIN_TOKEN" \
  | grep -o "\"id\":\"[^\"]*\"" | head -1 | cut -d'"' -f4 || true)

if [ -n "$BUCKET_ID" ]; then
  curl -sf -X POST "$GARAGE_ADMIN_URL/v2/AllowBucketKey" \
    -H "Authorization: Bearer $GARAGE_ADMIN_TOKEN" \
    -H "Content-Type: application/json" \
    -d "{\"accessKeyId\":\"$ACCESS_KEY\",\"bucketId\":\"$BUCKET_ID\",\"permissions\":{\"read\":true,\"write\":true,\"owner\":true}}" > /dev/null
  echo "Key permissions set on bucket."
fi

echo -e "\n=== Add these to your .env or docker-compose ==="
echo "GARAGE_ACCESS_KEY=$ACCESS_KEY"
echo "GARAGE_SECRET_KEY=$SECRET_KEY"
echo -e "\nIMPORTANT: Save the secret key - it won't be shown again!"
