#!/usr/bin/env bash
set -euo pipefail

DOCKET="MVV-06-CS-FY2026-001"
SEQUENCE="MDS-MOD-2026-CCSA"
CORRIDOR_WINDOW="2026-12-03..2026-12-09"
LGR_ANCHOR_USD="12949931085921.52"
MASTER_SEU_REGISTER="323748277148038"
MIN_BESS_BUFFER_PCT="15.0"
TARGET_SOVEREIGN_DRIFT_PCT="0.0000"

echo "=== Docket: ${DOCKET} | Sequence: ${SEQUENCE} | Window: ${CORRIDOR_WINDOW} ==="
TZ=UTC date -u +"UTC: %Y-%m-%d %H:%M:%S %Z"
TZ=America/New_York date +"EST/EDT: %Y-%m-%d %H:%M:%S %Z (%z)"
TZ=America/Los_Angeles date +"LA: %Y-%m-%d %H:%M:%S %Z (%z)"

if command -v promtool >/dev/null 2>&1; then
  promtool check rules alerts_mvv_06_cs_fy2026_001.yml
else
  echo "[SKIP] promtool not installed"
fi

if command -v amtool >/dev/null 2>&1; then
  amtool check-config alertmanager_mvv_06_cs_fy2026_001.yml
else
  echo "[SKIP] amtool not installed"
fi

echo "Anchors: LGR=${LGR_ANCHOR_USD} USD | Register=${MASTER_SEU_REGISTER} SEU | BESS>=${MIN_BESS_BUFFER_PCT}% | SovereignDrift=${TARGET_SOVEREIGN_DRIFT_PCT}%"
echo "TODO: Connect PROD_WORM_DSN, INGEST_URL, and Prometheus endpoints for live corroborated checks."
