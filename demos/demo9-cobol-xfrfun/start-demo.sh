#!/usr/bin/env bash
#
# start-demo.sh — bring up everything the XFRFUN monitoring demo needs:
#   a throwaway PostgreSQL (via Docker/OrbStack), a Python venv with the pg8000 driver,
#   and a check that a v4-capable `allium` is reachable.
# Idempotent: safe to run again; it recreates the database fresh.
#
set -euo pipefail
cd "$(dirname "$0")"

CONTAINER=allium_pg
PORT=55432

# The v4 `allium`: an explicit ALLIUM override, else `allium` on PATH.
if [ -n "${ALLIUM:-}" ]; then
  ALLIUM_BIN="$ALLIUM"
else
  ALLIUM_BIN="allium"
fi

# --- resolve a v4-capable allium FIRST (fail fast; the whole demo needs it) ---
echo "==> Resolving a v4-capable 'allium'…"
if ! command -v "$ALLIUM_BIN" >/dev/null 2>&1; then
  echo "    ERROR: '$ALLIUM_BIN' not found. Install a v4 'allium', or run:" >&2
  echo "           ALLIUM=/path/to/allium ./start-demo.sh" >&2
  exit 1
fi
if ! "$ALLIUM_BIN" --version 2>/dev/null | grep -qE "versions:.*4"; then
  echo "    ERROR: '$ALLIUM_BIN' ($("$ALLIUM_BIN" --version 2>/dev/null | head -1)) does not support language v4." >&2
  echo "           Point the demo at a v4 binary:  ALLIUM=/path/to/allium ./start-demo.sh" >&2
  exit 1
fi
ALLIUM_RESOLVED="$(command -v "$ALLIUM_BIN")"
echo "$ALLIUM_RESOLVED" > .allium-path       # run_demo.py reads this
echo "    OK: $("$ALLIUM_BIN" --version | head -1)"

echo "==> Checking Docker (OrbStack)…"
if ! docker info >/dev/null 2>&1; then
  echo "    Docker is not responding. Start OrbStack, then run this again." >&2
  exit 1
fi

echo "==> Starting PostgreSQL ('$CONTAINER' on port $PORT)…"
docker rm -f "$CONTAINER" >/dev/null 2>&1 || true
docker run -d --name "$CONTAINER" \
  -e POSTGRES_PASSWORD=pw -e POSTGRES_DB=bank \
  -p "$PORT:5432" postgres:16 >/dev/null

echo "==> Setting up the Python environment (.venv + pg8000)…"
[ -d .venv ] || python3 -m venv .venv
./.venv/bin/pip install -q --disable-pip-version-check pg8000

# Wait until the HOST can actually open a database connection, using the same driver and path the
# demo uses. Container-internal readiness (pg_isready) can be true before the port forward is, so we
# test the real thing.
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

  # 1. the checker verifying the spec distilled from the real COBOL
  $ALLIUM_RESOLVED analyse spec/xfrfun.allium

  # 2. capture execution traces to files you can open and read
  ./.venv/bin/python demo/capture_traces.py
  cat demo/traces/unguarded.trace

  # 3. run 'allium monitor' on those trace files and see the verdicts
  ./check-traces.sh

Tear everything down when finished:

  ./stop-demo.sh
EOF
