#!/usr/bin/env bash
# Собирает все миграции в один файл supabase/setup_all.sql для SQL Editor в Supabase.
set -euo pipefail
cd "$(dirname "$0")/.."
OUT=supabase/setup_all.sql
{
  echo "-- ====================================================================="
  echo "-- NEVER ALONE — установка базы данных одним файлом."
  echo "-- Supabase → SQL Editor → New query → вставьте весь файл → Run."
  echo "-- Запускать ОДИН раз на новом проекте. Собрано из supabase/migrations."
  echo "-- ====================================================================="
  for f in supabase/migrations/*.sql; do
    echo
    echo "-- >>>>> $(basename "$f")"
    cat "$f"
  done
} > "$OUT"
echo "Готово: $OUT ($(wc -l < "$OUT") строк)"
