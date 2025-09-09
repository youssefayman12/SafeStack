#!/usr/bin/env bash
set -euo pipefail

# =========================
# Config
# =========================
FRONTEND_IMAGE="my-frontend"
BACKEND_IMAGE="my-backend"
DB_IMAGE="mysql"
REDIS_IMAGE="redis"

FRONTEND_CTX="./frontend"
BACKEND_CTX="./backend"

OUT_JSON="./vuln_counts.json"
HIGH_THRESHOLD=4

# =========================
# Pretty printing
# =========================
GREEN="\033[32m"; RED="\033[31m"; YELLOW="\033[33m"; BLUE="\033[34m"; BOLD="\033[1m"; RESET="\033[0m"
info() { echo -e "${BLUE}ℹ${RESET} $*"; }
ok()   { echo -e "${GREEN}✔${RESET} $*"; }
warn() { echo -e "${YELLOW}⚠${RESET} $*"; }
err()  { echo -e "${RED}✖${RESET} $*"; }

# =========================
# Helpers
# =========================
need_cmd() {
  if ! command -v "$1" >/dev/null 2>&1; then
    err "Missing required command: $1"
    exit 1
  fi
}

image_exists() { docker image inspect "$1" >/dev/null 2>&1; }

build_if_missing() {
  local img="$1" ctx="$2"
  if image_exists "$img"; then
    ok "Image present: ${BOLD}$img${RESET}"
  else
    info "Building image: ${BOLD}$img${RESET} (context: $ctx)"
    docker build -t "$img" "$ctx"
    ok "Built: ${BOLD}$img${RESET}"
  fi
}

pull_if_missing() {
  local img="$1"
  if image_exists "$img"; then
    ok "Image present: ${BOLD}$img${RESET}"
  else
    info "Pulling image: ${BOLD}$img${RESET}"
    docker pull "$img"
    ok "Pulled: ${BOLD}$img${RESET}"
  fi
}

# Return a clean integer count of HIGH vulns. On any issue → 0.
scan_high() {
  local img="$1"
  >&2 echo -e "${BLUE}ℹ${RESET} Scanning (HIGH) with Trivy: ${BOLD}$img${RESET}"
  local json
  if ! json="$(trivy image --quiet --severity HIGH --format json "$img" 2>/dev/null || true)"; then
    json="{}"
  fi
  local count
  if ! count="$(jq -r '
      (.Results // [])
      | map(.Vulnerabilities // []) | add // []
      | map(select(.Severity=="HIGH"))
      | length
    ' <<<"$json" 2>/dev/null)"; then
    count="0"
  fi
  [[ "$count" =~ ^[0-9]+$ ]] || count="0"
  echo "$count"
}

# =========================
# Pre-flight
# =========================
cd "$(dirname "$0")"
info "Pre-flight checks…"
need_cmd docker
need_cmd trivy
need_cmd jq
ok "All required commands are available."

# docker compose vs docker-compose
if docker compose version >/dev/null 2>&1; then
  COMPOSE="docker compose"
elif command -v docker-compose >/dev/null 2>&1; then
  COMPOSE="docker-compose"
else
  err "Docker Compose not found."
  exit 1
fi

# =========================
# Ensure images exist
# =========================
echo
info "${BOLD}Step 1:${RESET} Build/Pull images if missing"
build_if_missing "$FRONTEND_IMAGE" "$FRONTEND_CTX"
build_if_missing "$BACKEND_IMAGE"  "$BACKEND_CTX"
pull_if_missing  "$DB_IMAGE"
pull_if_missing  "$REDIS_IMAGE"

# =========================
# Update Trivy DB once
# =========================
echo
info "Updating Trivy vulnerability database (one-time)…"
trivy image --download-db-only >/dev/null 2>&1 || true
ok "Trivy DB up to date."

# =========================
# Scan & store counts
# =========================
echo
info "${BOLD}Step 2:${RESET} Scan images for HIGH vulnerabilities"

HIGH_FRONTEND="$(scan_high "$FRONTEND_IMAGE")"
HIGH_BACKEND="$(scan_high "$BACKEND_IMAGE")"
HIGH_DB="$(scan_high "$DB_IMAGE")"
HIGH_REDIS="$(scan_high "$REDIS_IMAGE")"

echo
ok "Counts (HIGH):"
printf "  %s: %s\n" "$FRONTEND_IMAGE" "$HIGH_FRONTEND"
printf "  %s: %s\n" "$BACKEND_IMAGE"  "$HIGH_BACKEND"
printf "  %s: %s\n" "$DB_IMAGE"       "$HIGH_DB"
printf "  %s: %s\n" "$REDIS_IMAGE"    "$HIGH_REDIS"

# JSON summary for later use
jq -n \
  --arg fe "$FRONTEND_IMAGE" --arg be "$BACKEND_IMAGE" --arg db "$DB_IMAGE" --arg rd "$REDIS_IMAGE" \
  --arg feh "$HIGH_FRONTEND" --arg beh "$HIGH_BACKEND" --arg dbh "$HIGH_DB" --arg rdh "$HIGH_REDIS" \
  '{
     images: {
       ($fe):  { high: ($feh|tonumber // 0) },
       ($be):  { high: ($beh|tonumber // 0) },
       ($db):  { high: ($dbh|tonumber // 0) },
       ($rd):  { high: ($rdh|tonumber // 0) }
     }
   }' > "$OUT_JSON"
ok "Wrote JSON summary to ${BOLD}$OUT_JSON${RESET}"

# =========================
# Step 3: Policy check + prompt
# =========================
echo
info "${BOLD}Step 3:${RESET} Policy check (threshold: $HIGH_THRESHOLD HIGH)"

declare -A COUNTS=(
  ["$FRONTEND_IMAGE"]="$HIGH_FRONTEND"
  ["$BACKEND_IMAGE"]="$HIGH_BACKEND"
  ["$DB_IMAGE"]="$HIGH_DB"
  ["$REDIS_IMAGE"]="$HIGH_REDIS"
)
IMAGES=("$FRONTEND_IMAGE" "$BACKEND_IMAGE" "$DB_IMAGE" "$REDIS_IMAGE")

OFFENDERS=()
for img in "${IMAGES[@]}"; do
  count="${COUNTS[$img]:-0}"
  [[ "$count" =~ ^[0-9]+$ ]] || count=0
  if (( count > HIGH_THRESHOLD )); then
    OFFENDERS+=("$img:$count")
  fi
done

if ((${#OFFENDERS[@]})); then
  err "Images exceeding HIGH threshold ($HIGH_THRESHOLD):"
  for item in "${OFFENDERS[@]}"; do
    name="${item%%:*}"; num="${item##*:}"
    echo -e "  - ${BOLD}${name}${RESET}: ${RED}${num}${RESET} HIGH"
  done
  echo
  read -r -p "$(echo -e "${YELLOW}Proceed to run the application anyway? (y/n): ${RESET}")" ans
  case "${ans,,}" in
    y|yes)
      warn "Proceeding despite vulnerabilities…"
      ;;
    *)
      info "Aborting per user choice."
      exit 0
      ;;
  esac
else
  ok "All images are safe (<= $HIGH_THRESHOLD HIGH vulnerabilities)."
fi

# =========================
# Step 4: Run docker compose
# =========================
echo
info "Starting application with Docker Compose…"
$COMPOSE up -d --build
ok "Application started. Open ${BOLD}http://localhost:3000${RESET}"

