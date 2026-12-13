#!/bin/sh
# Создаёт базы для управляемых сценариев истории. Основная warehouse создаётся POSTGRES_DB.
set -eu

for db in hist_source hist_target; do
  if ! psql -U "$POSTGRES_USER" -d "$POSTGRES_DB" -tAc "SELECT 1 FROM pg_database WHERE datname='$db'" | grep -q 1; then
    createdb -U "$POSTGRES_USER" "$db"
  fi
done
