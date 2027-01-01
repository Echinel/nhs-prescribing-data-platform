#!/usr/bin/env bash
# Usage: bash scripts/run_month.sh 2026-10
# Skips a file that is already loaded, and records every attempt in dw.load_audit
set -euo pipefail
export MSYS_NO_PATHCONV=1
MONTH="$1"
KEY="${MONTH/-/}"
FILE="data/raw/epd_snomed_${KEY}.csv"
SPARK=(docker compose run --rm spark /opt/spark/bin/spark-submit --master "local[8]" --driver-memory 8g)
SQLCMD=(docker compose exec -T sqlserver /opt/mssql-tools18/bin/sqlcmd -S localhost -U sa -C -b)

query() {   # run one statement and return only its value
    "${SQLCMD[@]}" -d nhs_prescribing -h -1 -W -Q "SET NOCOUNT ON; $1" | tr -d '[:space:]'
}

[ -f "$FILE" ] || { echo "File not found: $FILE"; exit 1; }
echo "Calculating checksum..."
SHA=$(sha256sum "$FILE" | cut -d' ' -f1)
BYTES=$(stat -c %s "$FILE")

docker compose up -d --wait sqlserver
"${SQLCMD[@]}" -i /sql/01_create_warehouse.sql
"${SQLCMD[@]}" -i /sql/05_load_audit.sql

# Compare with the most recent successful load of this month
SAME=$(query "SELECT COUNT(*) FROM (SELECT TOP 1 sha256 FROM dw.load_audit
    WHERE date_key = $KEY AND status = 'SUCCESS' ORDER BY load_id DESC) x WHERE sha256 = '$SHA'")
if [ "$SAME" = "1" ]; then
    echo "$MONTH is already loaded from this exact file. Nothing to do."
    exit 0
fi

ID=$(query "INSERT INTO dw.load_audit (date_key, file_name, sha256, file_bytes, status)
    VALUES ($KEY, '$(basename "$FILE")', '$SHA', $BYTES, 'STARTED');
    SELECT CAST(SCOPE_IDENTITY() AS INT)")

STEP="staging"
on_failure() {
    docker compose up -d --wait sqlserver
    query "UPDATE dw.load_audit SET status = 'FAILED', failed_step = '$STEP',
           finished_at = SYSUTCDATETIME() WHERE load_id = $ID"
    echo "Load failed at step: $STEP"
}
trap on_failure ERR

docker compose stop sqlserver          # free memory for Spark
"${SPARK[@]}" /app/src/stage_epd.py "$MONTH"
STEP="curated"
"${SPARK[@]}" /app/src/build_curated.py "$MONTH"
STEP="warehouse"
bash scripts/load_warehouse.sh "$MONTH"

query "UPDATE dw.load_audit SET status = 'SUCCESS', finished_at = SYSUTCDATETIME(),
    source_rows = (SELECT SUM(source_rows) FROM dw.fact_prescribing WHERE date_key = $KEY),
    fact_rows = (SELECT COUNT_BIG(*) FROM dw.fact_prescribing WHERE date_key = $KEY)
    WHERE load_id = $ID"
echo "$MONTH loaded and recorded."