#!/usr/bin/env bash
set -euo pipefail

# ====== CONFIG ======
PROJECT_DIR="$(cd "$(dirname "$0")" && pwd)"
SERVICE="db"                      # MySQL service name in docker-compose.yml
CHECK_EVERY_SEC=10                # poll interval
RESTART_THRESHOLD=5               # restarts within window to trigger replacement
WINDOW_SECONDS=120                # window size in seconds
LOG_FILE="$PROJECT_DIR/mysql_watchdog.log"

# ====== HELPERS ======
log() { printf '%s %s\n' "$(date -Is)" "$*" | tee -a "$LOG_FILE"; }

cd "$PROJECT_DIR"

if docker compose version >/dev/null 2>&1; then
  COMPOSE="docker compose"
elif command -v docker-compose >/dev/null 2>&1; then
  COMPOSE="docker-compose"
else
  log "ERROR: Docker Compose not found."; exit 1
fi

base_count=0
window_start=0

get_container_id()  { $COMPOSE ps -q "$SERVICE"; }
get_restart_count() { docker inspect -f '{{.RestartCount}}' "$1" 2>/dev/null || echo 0; }
get_health()        { docker inspect -f '{{if .State.Health}}{{.State.Health.Status}}{{else}}unknown{{end}}' "$1" 2>/dev/null || echo "unknown"; }

recreate_service() {
  log "Replacing $SERVICE container (force recreate)…"
  $COMPOSE up -d --force-recreate --no-deps "$SERVICE" || log "ERROR: recreate failed"
  base_count=0
  window_start=0
}

log "MySQL watchdog started. Threshold=${RESTART_THRESHOLD} in ${WINDOW_SECONDS}s, interval=${CHECK_EVERY_SEC}s"

while true; do
  cid="$(get_container_id)"
  if [[ -z "$cid" ]]; then
    log "No container for '$SERVICE' yet. Waiting…"
    sleep "$CHECK_EVERY_SEC"; continue
  fi

  rc="$(get_restart_count "$cid")"
  health="$(get_health "$cid")"
  now="$(date +%s)"

  if (( base_count == 0 && rc > 0 )); then
    base_count="$rc"
    window_start="$now"
    log "Restart window started: restart_count=$rc health=$health cid=$cid"
  fi

  if (( window_start > 0 )); then
    delta=$(( rc - base_count ))
    elapsed=$(( now - window_start ))

    if (( delta >= RESTART_THRESHOLD && elapsed <= WINDOW_SECONDS )); then
      log "Crash loop detected: delta=${delta} in ${elapsed}s (health=$health)."
      recreate_service
    elif (( elapsed > WINDOW_SECONDS )); then
      base_count="$rc"
      window_start="$now"
      log "Window reset: restart_count=$rc health=$health cid=$cid"
    fi
  fi

  sleep "$CHECK_EVERY_SEC"
done

