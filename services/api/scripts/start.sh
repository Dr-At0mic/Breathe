#!/bin/bash
# Start Breathe stack: PostgreSQL, Garage, API
# Run from backend directory

set -e

echo "Starting Breathe stack..."

# Start infra first
echo -e "\nStarting PostgreSQL and Garage..."
docker compose up -d postgres garage

# Wait for Garage to be healthy
echo "Waiting for Garage to be ready..."
for i in $(seq 1 30); do
  if curl -sf http://localhost:3903/health > /dev/null 2>&1; then
    echo "Garage is ready."
    break
  fi
  sleep 2
  if [ $i -eq 30 ]; then
    echo "Garage did not become ready in time."
    exit 1
  fi
done

# Check Garage credentials
if [ -z "$GARAGE_ACCESS_KEY" ] || [ -z "$GARAGE_SECRET_KEY" ]; then
  echo -e "\nGARAGE_ACCESS_KEY and GARAGE_SECRET_KEY not set."
  echo "Run: ./scripts/setup-garage.sh"
  echo "Then add the output to .env and: export \$(cat .env | xargs)"
  echo -e "\nStarting API without Garage storage (avatars/reports will use fallback)..."
fi

# Start garage-webui (optional)
docker compose up -d garage-webui 2>/dev/null || true

# Start API
echo -e "\nStarting API..."
docker compose up -d api

echo -e "\n=== Breathe stack is running ==="
echo "API:         http://localhost:3000/v1"
echo "Garage WebUI: http://localhost:3909"
echo "PostgreSQL:  localhost:5432 (breathe/breathe)"
echo -e "\nLogs: docker compose logs -f api"
