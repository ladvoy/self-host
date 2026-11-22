#!/usr/bin/env bash
# Bring up the core (db, brain, web-ui). Build the butler image.
# Start butler only when TELEGRAM_BOT_TOKEN is set in .env.
set -euo pipefail
root="$(cd "$(dirname "$0")/.." && pwd)"
cd "$root"

load_env() {
  local file="$1"
  [ -f "$file" ] || return 0
  while IFS= read -r line || [ -n "$line" ]; do
    line="${line%$'\r'}"
    case "$line" in
      ""|\#*) continue ;;
    esac
    key="${line%%=*}"
    val="${line#*=}"
    export "$key=$val"
  done < "$file"
}

if [ ! -f .env ]; then
  cp .env.example .env
  echo "Created .env from .env.example. Change SESSION_SECRET before this host is reachable beyond your machine."
fi
load_env .env
mkdir -p .secrets backups
start=$(date +%s)

echo "Starting database, migrations, and brain..."
docker compose up -d --build brain

brain_port="${BRAIN_PUBLISH_PORT:-8080}"
ok=0
for _ in $(seq 1 90); do
  if body=$(curl -sf "http://127.0.0.1:${brain_port}/healthz") && printf '%s' "$body" | grep -q '"db":"ok"'; then
    ok=1
    break
  fi
  sleep 2
done
[ "$ok" -eq 1 ] || { echo "brain did not report db=ok on 127.0.0.1:${brain_port}" >&2; exit 1; }

if [ ! -s .secrets/project.env ]; then
  slug="${PROJECT_SLUG:-home}"
  name="${PROJECT_NAME:-Home}"
  case "$slug" in
    *[!a-z0-9-]*) echo "PROJECT_SLUG must be lowercase letters, digits, and hyphens" >&2; exit 1 ;;
  esac
  case "$name" in
    *\"*) echo "PROJECT_NAME must not contain quotes" >&2; exit 1 ;;
  esac
  body=$(curl -sf -X POST "http://127.0.0.1:${brain_port}/v1/projects" \
    -H "Content-Type: application/json" \
    -d "{\"slug\":\"${slug}\",\"name\":\"${name}\"}") || {
    echo "POST /v1/projects failed. If this slug already exists, restore .secrets/project.env or remove the db volume." >&2
    exit 1
  }
  got_slug=$(printf '%s' "$body" | sed -n 's/.*"slug":"\([^"]*\)".*/\1/p')
  admin=$(printf '%s' "$body" | sed -n 's/.*"admin_token":"\([^"]*\)".*/\1/p')
  ctx=$(printf '%s' "$body" | sed -n 's/.*"context_token":"\([^"]*\)".*/\1/p')
  if [ -z "$got_slug" ] || [ -z "$admin" ] || [ -z "$ctx" ]; then
    echo "project response did not include slug and both tokens" >&2
    exit 1
  fi
  printf 'BRAIN_PROJECT_ID=%s\nBRAIN_ADMIN_TOKEN=%s\nBRAIN_CONTEXT_TOKEN=%s\n' "$got_slug" "$admin" "$ctx" > .secrets/project.env
  echo "Wrote .secrets/project.env. The brain shows these tokens once; keep the file."
else
  echo ".secrets/project.env already present; not creating another project."
fi

echo "Starting web-ui..."
docker compose --profile ui up -d --build web

echo "Building butler image..."
docker compose --profile telegram build butler

if [ -n "${TELEGRAM_BOT_TOKEN:-}" ]; then
  echo "Starting butler..."
  docker compose --profile telegram up -d butler
else
  echo "TELEGRAM_BOT_TOKEN is empty. Butler image is built and the container is not started."
fi

"$(dirname "$0")/smoke.sh"
echo "Core ready in $(( $(date +%s) - start ))s. First build includes image pulls; the 10-minute promise is for a machine that already has the images."
