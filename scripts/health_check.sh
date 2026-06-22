#!/usr/bin/env bash
# =============================================================================
# health_check.sh — probe the app; auto-heal the stack if it's down.
# Runs every 5 min via cron (see crontab.example). Logs to /var/log/steeltech-health.log
#   sudo bash /opt/steeltech/scripts/health_check.sh
# =============================================================================
set -uo pipefail

APP_DIR="/opt/steeltech"
HEALTH_URL="http://localhost/healthz"
LOG="/var/log/steeltech-health.log"
log() { echo "$(date '+%F %T') $*" >> "$LOG"; }

code=$(curl -s -o /dev/null -w '%{http_code}' --max-time 5 "$HEALTH_URL" || echo "000")

if [[ "$code" == "200" ]]; then
  log "OK ($code)"
  exit 0
fi

log "UNHEALTHY ($code) — attempting restart"
if systemctl list-unit-files | grep -q '^steeltech.service'; then
  systemctl restart steeltech
else
  docker compose -f "$APP_DIR/docker-compose.yml" restart
fi

sleep 8
code2=$(curl -s -o /dev/null -w '%{http_code}' --max-time 5 "$HEALTH_URL" || echo "000")
if [[ "$code2" == "200" ]]; then
  log "RECOVERED after restart ($code2)"
else
  log "STILL DOWN after restart ($code2) — manual intervention needed"
fi
