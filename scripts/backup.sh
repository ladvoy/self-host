#!/usr/bin/env bash
# pg_dump the compose database into backups/. Does not print connection secrets.
set -euo pipefail
root="$(cd "$(dirname "$0")/.." && pwd)"
cd "$root"

if [ -f .env ]; then
  while IFS= read -r line || [ -n "$line" ]; do
    line="${line%$'\r'}"
    case "$line" in
      ""|\#*) continue ;;
    esac
    key="${line%%=*}"
    val="${line#*=}"
    export "$key=$val"
  done < .env
fi

mkdir -p backups
user="${POSTGRES_USER:-brain}"
db="${POSTGRES_DB:-brain}"
stamp="$(date -u +%Y%m%dT%H%M%SZ)"
out="backups/brain-${stamp}.sql"
docker compose exec -T db pg_dump -U "$user" -d "$db" --no-owner -f /tmp/ladvoy-backup.sql
docker compose cp "db:/tmp/ladvoy-backup.sql" "$out"
docker compose exec -T db rm -f /tmp/ladvoy-backup.sql
echo "Wrote $out"
