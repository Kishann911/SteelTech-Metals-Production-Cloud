#!/usr/bin/env bash
# =============================================================================
# backup.sh — logical MySQL backup -> gzip -> S3, with local retention.
# Reads DB/S3 settings from /opt/steeltech/app/.env. Uses the EC2 instance role
# for S3 (no keys needed). Intended to run nightly via cron (see crontab.example).
#   sudo bash /opt/steeltech/scripts/backup.sh
# =============================================================================
set -euo pipefail

APP_DIR="/opt/steeltech"
BACKUP_DIR="$APP_DIR/backups"
LOG="/var/log/steeltech-backup.log"
RETENTION_DAYS=7

log() { echo "$(date '+%F %T') $*" | tee -a "$LOG"; }

# --- Load env --------------------------------------------------------------
if [[ -f "$APP_DIR/app/.env" ]]; then
  set -a; . "$APP_DIR/app/.env"; set +a
fi
: "${DB_HOST:?DB_HOST not set}" "${DB_USER:?}" "${DB_PASSWORD:?}" "${DB_NAME:?}"
AWS_REGION="${AWS_REGION:-ap-southeast-2}"

mkdir -p "$BACKUP_DIR"
STAMP=$(date '+%Y%m%d-%H%M%S')
DEST="$BACKUP_DIR/steeltech-${STAMP}.sql.gz"

# --- Dump (password via temp defaults file, never on the command line) ------
CNF=$(mktemp); chmod 600 "$CNF"
printf '[client]\nhost=%s\nuser=%s\npassword=%s\n' "$DB_HOST" "$DB_USER" "$DB_PASSWORD" > "$CNF"
trap 'rm -f "$CNF"' EXIT

log "Dumping $DB_NAME from $DB_HOST ..."
mysqldump --defaults-extra-file="$CNF" --single-transaction --routines \
  --databases "$DB_NAME" | gzip > "$DEST"
log "Wrote $DEST ($(du -h "$DEST" | cut -f1))"

# --- Upload to S3 (instance role provides creds) ---------------------------
if [[ -n "${S3_BUCKET:-}" ]]; then
  if aws s3 cp "$DEST" "s3://${S3_BUCKET}/backups/" --region "$AWS_REGION"; then
    log "Uploaded to s3://${S3_BUCKET}/backups/$(basename "$DEST")"
  else
    log "WARN: S3 upload failed — kept local copy only."
  fi
else
  log "S3_BUCKET unset — local backup only."
fi

# --- Prune old local backups -----------------------------------------------
find "$BACKUP_DIR" -name 'steeltech-*.sql.gz' -mtime +$RETENTION_DAYS -delete
log "Backup complete. Local retention: ${RETENTION_DAYS}d."
