#!/usr/bin/env bash
#
# start-demo.sh — bring up everything the Fineract savings monitoring demo needs:
#   a throwaway PostgreSQL (Docker/OrbStack), a Python venv with pg8000, and a v4 `allium`.
# Idempotent. After this, use ./run.sh correct and ./run.sh broken.
#
set -euo pipefail
cd "$(dirname "$0")"

CONTAINER=allium_pg
PORT=55432

# --- resolve a v4-capable allium FIRST (the whole demo needs it) ---
echo "==> Resolving a v4-capable 'allium'…"
if   [ -n "${ALLIUM:-}" ]; then ALLIUM_BIN="$ALLIUM"
else ALLIUM_BIN="allium"; fi
if ! command -v "$ALLIUM_BIN" >/dev/null 2>&1; then
  echo "    ERROR: '$ALLIUM_BIN' not found. Install a v4 allium or run: ALLIUM=/path/to/allium ./start-demo.sh" >&2; exit 1
fi
if ! "$ALLIUM_BIN" --version 2>/dev/null | grep -qE "versions:.*4"; then
  echo "    ERROR: '$ALLIUM_BIN' ($("$ALLIUM_BIN" --version 2>/dev/null | head -1)) does not support language v4." >&2; exit 1
fi
command -v "$ALLIUM_BIN" > .allium-path
echo "    OK: $("$ALLIUM_BIN" --version | head -1)"

echo "==> Checking Docker (OrbStack)…"
docker info >/dev/null 2>&1 || { echo "    Docker is not responding. Start OrbStack and retry." >&2; exit 1; }

echo "==> Starting PostgreSQL ('$CONTAINER' on port $PORT)…"
docker rm -f "$CONTAINER" >/dev/null 2>&1 || true
docker run -d --name "$CONTAINER" -e POSTGRES_PASSWORD=pw -e POSTGRES_DB=bank -p "$PORT:5432" postgres:16 >/dev/null

echo "==> Setting up the Python environment (.venv + pg8000)…"
[ -d .venv ] || python3 -m venv .venv
./.venv/bin/pip install -q --disable-pip-version-check pg8000

printf "==> Waiting for PostgreSQL to accept host connections"
for i in $(seq 1 40); do
  if ./.venv/bin/python - <<'PY' >/dev/null 2>&1
import pg8000
pg8000.connect(host="localhost", port=55432, database="bank", user="postgres", password="pw").close()
PY
  then echo " ready."; break; fi
  printf "."; sleep 1
  if [ "$i" -eq 40 ]; then echo; echo "    PostgreSQL did not accept host connections in time." >&2; exit 1; fi
done

cat <<EOF

Environment is up. Run the demo:

  # the spec distilled from Fineract's SavingsAccount, verified by the checker
  $(cat .allium-path) analyse spec/savings.allium

  # run the live workload under a CORRECT database config, then monitor the ledger
  ./run.sh correct

  # change ONE Postgres setting (isolation level) and run again: the monitor now fails
  ./run.sh broken

Tear everything down when finished:

  ./stop-demo.sh
EOF
