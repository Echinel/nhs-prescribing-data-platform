#!/usr/bin/env bash
# Usage: bash scripts/run_month.sh 2026-10
set -euo pipefail
export MSYS_NO_PATHCONV=1
MONTH="$1"
SPARK=(docker compose run --rm spark /opt/spark/bin/spark-submit --master "local[8]" --driver-memory 8g)

docker compose stop sqlserver          # free memory for Spark
"${SPARK[@]}" /app/src/stage_epd.py "$MONTH"
"${SPARK[@]}" /app/src/build_curated.py "$MONTH"
bash scripts/load_warehouse.sh "$MONTH"