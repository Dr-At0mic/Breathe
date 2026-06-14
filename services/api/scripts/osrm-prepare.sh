#!/usr/bin/env bash
# Build OSRM graph files from an OSM extract, then start: docker compose --profile osrm up -d osrm
# Usage: bash scripts/osrm-prepare.sh /path/to/region.osm.pbf
# Downloads: https://download.geofabrik.eu/ (or country extracts)
set -euo pipefail
SCRIPT_DIR="$(cd "$(dirname "$0")" && pwd)"
DATA_DIR="$SCRIPT_DIR/../docker/osrm-data"
IMG="${OSRM_IMAGE:-osrm/osrm-backend:v5.24.0}"
PBF="${1:-}"

if [[ -z "$PBF" || ! -f "$PBF" ]]; then
  echo "Usage: $0 /path/to/region.osm.pbf"
  echo "Example: $0 ~/Downloads/iceland-latest.osm.pbf"
  exit 1
fi

mkdir -p "$DATA_DIR"
cp "$PBF" "$DATA_DIR/map.osm.pbf"

echo "OSRM extract..."
docker run --rm -t -v "$DATA_DIR:/data" "$IMG" osrm-extract -p /opt/car.lua /data/map.osm.pbf

echo "OSRM partition..."
docker run --rm -t -v "$DATA_DIR:/data" "$IMG" osrm-partition /data/map.osrm

echo "OSRM customize..."
docker run --rm -t -v "$DATA_DIR:/data" "$IMG" osrm-customize /data/map.osrm

BACKEND_ROOT="$(cd "$SCRIPT_DIR/.." && pwd)"
echo "Done. Files in $DATA_DIR"
echo "Start everything (recommended): cd $BACKEND_ROOT && npm run docker:up"
echo "Or OSRM only: cd $BACKEND_ROOT && docker compose --profile osrm up -d osrm"
