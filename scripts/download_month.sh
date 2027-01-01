#!/usr/bin/env bash
# Usage: bash scripts/download_month.sh 2026-10 "<CSV download link>"
# Keeps the earlier file if NHSBSA has changed it
set -euo pipefail
FILE="data/raw/epd_snomed_${1/-/}.csv"
curl -L --fail -o "$FILE.part" "$2"

if [ -f "$FILE" ]; then
    OLD=$(sha256sum "$FILE" | cut -d' ' -f1)
    NEW=$(sha256sum "$FILE.part" | cut -d' ' -f1)
    if [ "$OLD" = "$NEW" ]; then
        rm "$FILE.part"
        echo "Source file is unchanged."
        exit 0
    fi
    mv "$FILE" "${FILE%.csv}.${OLD:0:8}.csv"
    echo "Source file changed. The previous version was kept."
fi
mv "$FILE.part" "$FILE"