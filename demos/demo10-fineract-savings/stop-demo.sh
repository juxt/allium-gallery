#!/usr/bin/env bash
#
# stop-demo.sh — tear down everything start-demo.sh brought up. Pass --clean to remove the venv too.
#
set -euo pipefail
cd "$(dirname "$0")"

echo "==> Removing PostgreSQL ('allium_pg')…"
docker rm -f allium_pg >/dev/null 2>&1 || true

echo "==> Removing the resolved-allium marker…"
rm -f .allium-path

if [ "${1:-}" = "--clean" ]; then
  echo "==> Removing the Python .venv and caches…"
  rm -rf .venv demo/__pycache__
fi

echo "==> Done."
