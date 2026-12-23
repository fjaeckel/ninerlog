#!/bin/sh
# Usage: db-backup.sh [once]
#   (no argument)  back up every BACKUP_INTERVAL seconds
#   once           take one backup and exit, non-zero on failure
set -euo pipefail
umask 077

# Configuration (via environment variables)
BACKUP_DIR="${BACKUP_DIR:-/backups}"
BACKUP_INTERVAL="${BACKUP_INTERVAL:-21600}"   # seconds between backups (default: 6h)
BACKUP_RETENTION="${BACKUP_RETENTION:-30}"     # number of backups to keep
BACKUP_AGE_RECIPIENT="${BACKUP_AGE_RECIPIENT:-}" # age public key; empty = unencrypted
BACKUP_FAILED_MARKER="${BACKUP_FAILED_MARKER:-/tmp/backup-failed}" # present while the last backup failed
PGHOST="${PGHOST:-postgres}"
PGPORT="${PGPORT:-5432}"
PGUSER="${PGUSER:-ninerlog}"
PGDATABASE="${PGDATABASE:-ninerlog}"

mkdir -p "${BACKUP_DIR}"

log() {
  echo "[$(date -u '+%Y-%m-%dT%H:%M:%SZ')] $*"
}

dump() {
  pg_dump -h "${PGHOST}" -p "${PGPORT}" -U "${PGUSER}" -d "${PGDATABASE}" \
    --no-password --clean --if-exists --format=plain | gzip -9
}

# Encrypts stdin to BACKUP_AGE_RECIPIENT, or passes it through when unset.
seal() {
  if [ -n "${BACKUP_AGE_RECIPIENT}" ]; then
    age --encrypt --recipient "${BACKUP_AGE_RECIPIENT}"
  else
    cat
  fi
}

do_backup() {
  timestamp="$(date -u '+%Y%m%d_%H%M%SZ')"
  filename="ninerlog_${timestamp}.sql.gz"
  if [ -n "${BACKUP_AGE_RECIPIENT}" ]; then
    filename="${filename}.age"
  else
    log "WARNING: BACKUP_AGE_RECIPIENT is not set, this backup is not encrypted"
  fi
  filepath="${BACKUP_DIR}/${filename}"
  partial="${BACKUP_DIR}/.${filename}.partial"

  log "Starting backup → ${filename}"

  if dump | seal > "${partial}" && mv "${partial}" "${filepath}"; then
    rm -f "${BACKUP_FAILED_MARKER}"
    size="$(du -h "${filepath}" | cut -f1)"
    log "Backup complete: ${filename} (${size})"
  else
    touch "${BACKUP_FAILED_MARKER}"
    rm -f "${partial}"
    log "ERROR: Backup failed, existing backups are kept"
    return 1
  fi
}

list_backups() {
  find "${BACKUP_DIR}" -maxdepth 1 -type f \
    \( -name 'ninerlog_*.sql.gz' -o -name 'ninerlog_*.sql.gz.age' \)
}

# File names carry the UTC timestamp, so name order is age order.
prune_old() {
  count="$(list_backups | wc -l)"
  if [ "${count}" -gt "${BACKUP_RETENTION}" ]; then
    excess=$((count - BACKUP_RETENTION))
    log "Pruning ${excess} old backup(s) (keeping ${BACKUP_RETENTION})"
    list_backups | sort | head -n "${excess}" | while IFS= read -r old; do
      rm -f "${old}"
    done
  fi
}

if [ "${1:-}" = "once" ]; then
  do_backup
  exit
fi

# --- Main loop ---
log "Backup scheduler started (interval=${BACKUP_INTERVAL}s, retention=${BACKUP_RETENTION})"
find "${BACKUP_DIR}" -maxdepth 1 -type f -name '.ninerlog_*.partial' -exec rm -f {} +

while true; do
  if do_backup; then
    prune_old || log "ERROR: Pruning old backups failed"
  fi
  log "Next backup in ${BACKUP_INTERVAL}s"
  sleep "${BACKUP_INTERVAL}"
done
