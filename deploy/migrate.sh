#!/bin/sh
# Applies Readest's base schema and incremental migrations to a Supabase Cloud
# database. Mirrors docker/volumes/db/apply-migrations.sh, but connects with
# $DATABASE_URL (Supabase Cloud has no supabase_admin login) and also applies
# the base schema once.
#
#   DATABASE_URL='postgresql://postgres:...@db.<ref>.supabase.co:5432/postgres' deploy/migrate.sh
#
# Applied files are recorded in readest_meta.migrations; safe to re-run.
# The connection string is read from the environment and never printed.
set -eu

: "${DATABASE_URL:?DATABASE_URL must be set}"

ROOT="$(cd "$(dirname "$0")/.." && pwd)"
DB_DIR="$ROOT/docker/volumes/db"

psql_db() {
  psql "$DATABASE_URL" -v ON_ERROR_STOP=1 --no-psqlrc -q "$@"
}

psql_db -c "CREATE SCHEMA IF NOT EXISTS readest_meta"
psql_db -c "CREATE TABLE IF NOT EXISTS readest_meta.migrations (
  name text PRIMARY KEY,
  applied_at timestamp with time zone NOT NULL DEFAULT now()
)"

apply() {
  name="$1"
  file="$2"
  if [ -n "$(psql_db -tAc "SELECT 1 FROM readest_meta.migrations WHERE name = '$name'")" ]; then
    echo "migrate: $name already applied, skipping"
    return
  fi
  echo "migrate: applying $name"
  # Supabase Cloud already owns auth.* functions as supabase_auth_admin, and
  # the postgres role may not ALTER them; drop those docker-only statements.
  filtered="$(mktemp)"
  grep -v '^ALTER FUNCTION auth\.' "$file" > "$filtered"
  psql_db -f "$filtered"
  psql_db -c "INSERT INTO readest_meta.migrations (name) VALUES ('$name')"
  rm -f "$filtered"
}

apply "000_base_schema.sql" "$DB_DIR/init/schema.sql"
for sql in "$DB_DIR"/migrations/*.sql; do
  [ -f "$sql" ] || continue
  apply "$(basename "$sql")" "$sql"
done

echo "migrate: done ($(psql_db -tAc 'SELECT count(*) FROM readest_meta.migrations') applied)"
