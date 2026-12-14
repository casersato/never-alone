#!/usr/bin/env bash
# Прогон тестов базы данных NEVER ALONE на чистом PostgreSQL 15+.
# Использует PGHOST / PGPORT / PGUSER из окружения.
#   PGHOST=localhost PGUSER=postgres ./scripts/test_db.sh
set -euo pipefail
cd "$(dirname "$0")/.."

DB="${TEST_DB:-never_alone_test}"
PSQL=(psql -X -q -v ON_ERROR_STOP=1)

"${PSQL[@]}" -d postgres -c "drop database if exists ${DB}" -c "create database ${DB}"
"${PSQL[@]}" -d "${DB}" -f supabase/tests/00_supabase_mock.sql
for f in supabase/migrations/*.sql; do
  echo "→ миграция $(basename "$f")"
  "${PSQL[@]}" -d "${DB}" -f "$f"
done
echo "→ тесты"
"${PSQL[@]}" -d "${DB}" -f supabase/tests/01_guild_flow.sql 2>&1 | sed -e 's/^psql:[^ ]*: NOTICE:  /  /'
