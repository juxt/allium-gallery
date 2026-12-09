#!/usr/bin/env bash
#
# stop-demo.sh — tear down everything start-demo.sh brought up.
#   Removes the PostgreSQL container and the trace files. The Python .venv is left in
#   place so the next start is fast and works offline; pass --clean to remove it too.
#
set -euo pipefail
cd "$(dirname "$0")"

CONTAINER=allium_pg

echo "==> Removing PostgreSQL ('$CONTAINER')…"
docker rm -f "$CONTAINER" >/dev/null 2>&1 || true

echo "==> Removing trace files and resolved-allium marker…"
rm -f /tmp/xfr_*.trace .allium-path

if [ "${1:-}" = "--clean" ]; then
  echo "==> Removing the Python .venv…"
  rm -rf .venv demo/__pycache__
fi

echo "==> Done."
