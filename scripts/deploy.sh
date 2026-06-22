#!/usr/bin/env bash
# =============================================================================
# deploy.sh — pull latest code, rebuild images, restart the stack, verify health.
# Run on the EC2 box:  sudo bash /opt/steeltech/scripts/deploy.sh
# =============================================================================
set -euo pipefail

APP_DIR="/opt/steeltech"
HEALTH_URL="http://localhost/healthz"
log() { echo -e "\033[1;36m[deploy]\033[0m $*"; }

cd "$APP_DIR"

# 1. Latest code (skip if not a git checkout)
if [[ -d .git ]]; then
  log "Pulling latest code..."
  git pull --ff-only
fi

# 2. Build + (re)start via systemd if present, else compose directly
log "Building images..."
docker compose build

if systemctl list-unit-files | grep -q '^steeltech.service'; then
  log "Restarting via systemctl..."
  systemctl restart steeltech
else
  log "Starting via docker compose..."
  docker compose up -d
fi

# 3. Health check (retry for ~30s while containers warm up)
log "Waiting for health..."
for i in $(seq 1 15); do
  code=$(curl -s -o /dev/null -w '%{http_code}' "$HEALTH_URL" || true)
  if [[ "$code" == "200" ]]; then
    log "Healthy ✓ ($HEALTH_URL -> 200)"
    docker compose ps
    exit 0
  fi
  sleep 2
done

log "DEPLOY UNHEALTHY — last status: ${code:-none}. Recent logs:"
docker compose logs --tail 30
exit 1
