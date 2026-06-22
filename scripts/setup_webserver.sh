#!/usr/bin/env bash
# =============================================================================
# setup_webserver.sh — provision a fresh Amazon Linux 2023 host for SteelTech.
# Installs Docker + Compose + Git, lays out /opt/steeltech, installs the systemd
# unit, and brings the containerized stack up. Idempotent — safe to re-run.
#
# Usage (on the EC2 box):
#   sudo REPO_URL=https://github.com/<you>/steeltech.git bash scripts/setup_webserver.sh
# If the repo is already at /opt/steeltech, REPO_URL is optional.
# =============================================================================
set -euo pipefail

APP_DIR="/opt/steeltech"
REPO_URL="${REPO_URL:-}"
log() { echo -e "\033[1;33m[setup]\033[0m $*"; }

if [[ $EUID -ne 0 ]]; then
  echo "Run with sudo: sudo bash scripts/setup_webserver.sh" >&2
  exit 1
fi

# --- 1. Packages ------------------------------------------------------------
log "Installing docker, git..."
dnf install -y docker git

# --- 2. Docker Compose v2 plugin -------------------------------------------
if ! docker compose version >/dev/null 2>&1; then
  log "Installing docker compose plugin..."
  mkdir -p /usr/local/lib/docker/cli-plugins
  curl -fSL https://github.com/docker/compose/releases/latest/download/docker-compose-linux-x86_64 \
    -o /usr/local/lib/docker/cli-plugins/docker-compose
  chmod +x /usr/local/lib/docker/cli-plugins/docker-compose
fi

# --- 3. Enable Docker via systemctl ----------------------------------------
log "Enabling docker service..."
systemctl enable --now docker
usermod -aG docker ec2-user || true

# --- 4. Free port 80: containerized nginx owns it, so disable host nginx ----
if systemctl is-enabled nginx >/dev/null 2>&1; then
  log "Disabling host nginx (port 80 is served by the nginx container)..."
  systemctl disable --now nginx || true
fi

# --- 5. Code into /opt/steeltech -------------------------------------------
if [[ -d "$APP_DIR/.git" ]]; then
  log "Repo present — pulling latest..."
  git -C "$APP_DIR" pull --ff-only
elif [[ -n "$REPO_URL" ]]; then
  log "Cloning $REPO_URL -> $APP_DIR ..."
  git clone "$REPO_URL" "$APP_DIR"
else
  log "No repo at $APP_DIR and no REPO_URL given — assuming code is already here."
  mkdir -p "$APP_DIR"
fi

# --- 6. .env --------------------------------------------------------------
if [[ ! -f "$APP_DIR/app/.env" ]]; then
  log "Creating app/.env from example — EDIT IT (set DB_HOST=<rds-endpoint>, S3_BUCKET)."
  cp "$APP_DIR/app/.env.example" "$APP_DIR/app/.env"
fi

# --- 7. systemd unit for the stack -----------------------------------------
log "Installing steeltech.service..."
cp "$APP_DIR/scripts/steeltech.service" /etc/systemd/system/steeltech.service
systemctl daemon-reload
systemctl enable steeltech

log "Done. Next: edit $APP_DIR/app/.env, then 'sudo systemctl start steeltech'"
log "Check with: systemctl status steeltech ; docker compose -f $APP_DIR/docker-compose.yml ps"
