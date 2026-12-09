#!/usr/bin/env bash
#
# run.sh [correct|broken|<isolation level>]
#
# Changes ONE database setting, the default transaction isolation level, runs the concurrent savings
# workload under it, and monitors the resulting ledger against the distilled spec. The application
# code is identical every time; only the database config changes.
#
#   ./run.sh correct   -> default_transaction_isolation = serializable   (ledger reconciles)
#   ./run.sh broken    -> default_transaction_isolation = read committed  (lost updates; monitor fails)
#
set -u
cd "$(dirname "$0")"

MODE="${1:-correct}"
case "$MODE" in
  correct) ISO="serializable";    NOTE="CORRECT config: default_transaction_isolation = serializable";;
  broken)  ISO="read committed";  NOTE="BROKEN config: default_transaction_isolation = read committed";;
  *)       ISO="$MODE";           NOTE="config: default_transaction_isolation = $MODE";;
esac

# resolve the v4 allium the same way start-demo.sh did
if   [ -n "${ALLIUM:-}" ]; then A="$ALLIUM"
elif [ -f .allium-path ]; then A="$(cat .allium-path)"
else A=allium; fi

echo "======================================================================"
echo "  $NOTE"
echo "======================================================================"
echo "==> Applying the database config change:"
echo "    ALTER DATABASE bank SET default_transaction_isolation = '$ISO';"
docker exec allium_pg psql -U postgres -d bank -c \
  "ALTER DATABASE bank SET default_transaction_isolation = '$ISO';" >/dev/null

TRACE="demo/traces/$MODE.trace"
echo "==> Running the concurrent savings workload (identical app code)…"
./.venv/bin/python demo/savings_ledger.py "$TRACE" "$NOTE"

echo "==> Monitoring the captured ledger against spec/savings.allium:"
echo "    \$ allium monitor spec/savings.allium $TRACE"
"$A" monitor spec/savings.allium "$TRACE" --tol 0.005 | python3 -m json.tool
