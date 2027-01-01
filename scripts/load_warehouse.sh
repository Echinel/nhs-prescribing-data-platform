#!/usr/bin/env bash
# Usage: bash scripts/load_warehouse.sh 2026-09
set -euo pipefail
export MSYS_NO_PATHCONV=1
MONTH="$1"
SQLCMD=(docker compose exec -T sqlserver /opt/mssql-tools18/bin/sqlcmd -S localhost -U sa -C -b)

docker compose up -d --wait sqlserver
"${SQLCMD[@]}" -i /sql/01_create_warehouse.sql

docker compose run --rm spark /opt/spark/bin/spark-submit \
  --master "local[4]" --driver-memory 6g \
  --conf spark.jars.ivy=/tmp/.ivy2 \
  --packages com.microsoft.sqlserver:mssql-jdbc:12.8.1.jre11 \
  /app/src/load_warehouse.py "$MONTH"

"${SQLCMD[@]}" -i /sql/03_merge_dimensions.sql -v month_key="${MONTH/-/}"
"${SQLCMD[@]}" -i /sql/02_publish_month.sql -v month_key="${MONTH/-/}"