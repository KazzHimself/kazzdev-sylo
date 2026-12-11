#!/bin/sh
# Sylo container entrypoint.
# Fix data directory ownership, then drop privileges to the sylo user.
set -e
umask 077

DATA_DIR=$(dirname "${DATABASE_PATH:-/app/data/sylo.db}")

if [ "$(id -u)" = "0" ]; then
  mkdir -p "$DATA_DIR" /app/data
  chown -R sylo:sylo "$DATA_DIR" /app/data 2>/dev/null || true
  exec gosu sylo:sylo "$@"
fi

exec "$@"
