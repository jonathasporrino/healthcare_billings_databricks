#!/usr/bin/env bash
# Daily on-prem run: simulate the hospital up to today, then push the extract to Databricks.
# Full extract on Sundays (catches changes that skipped dt_atualizacao, defect 15).
set -euo pipefail
cd "$(dirname "$0")/.."
set -a; source onprem/.env; set +a

docker compose -f onprem/docker-compose.yml exec -T oracle \
  sqlplus -s "healthcare/${APP_USER_PASSWORD}@FREEPDB1" <<'SQL'
WHENEVER SQLERROR EXIT FAILURE
EXEC prc_simular_ate(TRUNC(SYSDATE))
EXIT
SQL

full=""
if [ "$(date +%u)" = 7 ]; then full="--full"; fi
uv run python extract/extract_to_volume.py ${full:+"$full"}   # macOS bash 3.2-safe
