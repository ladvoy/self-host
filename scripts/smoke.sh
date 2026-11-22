#!/usr/bin/env bash
# Core is up: brain db=ok, admin token works, /signin is 200.
set -euo pipefail
root="$(cd "$(dirname "$0")/.." && pwd)"
cd "$root"

load_env() {
  local file="$1"
  [ -f "$file" ] || { echo "missing $file" >&2; exit 1; }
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

load_env .env
load_env .secrets/project.env

brain_port="${BRAIN_PUBLISH_PORT:-8080}"
web_port="${WEB_PUBLISH_PORT:-3000}"

ok=0
for _ in $(seq 1 30); do
  if body=$(curl -sf "http://127.0.0.1:${brain_port}/healthz") && printf '%s' "$body" | grep -q '"db":"ok"'; then
    ok=1
    break
  fi
  sleep 2
done
[ "$ok" -eq 1 ] || { echo "GET /healthz did not report db=ok" >&2; exit 1; }
echo "brain /healthz db=ok"

: "${BRAIN_PROJECT_ID:?}"
: "${BRAIN_ADMIN_TOKEN:?}"
: "${BRAIN_CONTEXT_TOKEN:?}"
code=$(curl -s -o /tmp/ladvoy-project.json -w "%{http_code}" \
  -H "Authorization: Bearer ${BRAIN_ADMIN_TOKEN}" \
  "http://127.0.0.1:${brain_port}/v1/projects/${BRAIN_PROJECT_ID}")
[ "$code" = "200" ] || { echo "GET /v1/projects/${BRAIN_PROJECT_ID} returned $code" >&2; exit 1; }
echo "brain project ${BRAIN_PROJECT_ID} accepts the saved admin token"

ok=0
for _ in $(seq 1 30); do
  if page=$(curl -sf "http://127.0.0.1:${web_port}/signin") && printf '%s' "$page" | grep -q "Sign in"; then
    ok=1
    break
  fi
  sleep 2
done
[ "$ok" -eq 1 ] || { echo "GET /signin did not return a Sign in page" >&2; exit 1; }
echo "web-ui /signin 200"
