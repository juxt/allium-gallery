#!/usr/bin/env bash
#
# check-traces.sh — Step 2 of the demo. For each captured trace file, show the trace the monitor
# reads, then run `allium monitor` on it and show the verdict. Nothing is hidden.
#
# Note: no `set -e`/`pipefail`. `allium monitor` exits non-zero when it finds a violation, which is
# the whole point of the unguarded case; we want the script to finish and show both verdicts.
set -u
cd "$(dirname "$0")"

# resolve the v4 allium the same way the rest of the demo does
if   [ -n "${ALLIUM:-}" ]; then A="$ALLIUM"
elif [ -f .allium-path ]; then A="$(cat .allium-path)"
else A=allium; fi

SPEC=demo/conservation.allium

for t in demo/traces/guarded.trace demo/traces/unguarded.trace; do
  echo "======================================================================"
  echo "  TRACE FILE: $t   (this is all the monitor sees)"
  echo "======================================================================"
  cat "$t"
  echo
  echo "  \$ allium monitor $SPEC $t"
  "$A" monitor "$SPEC" "$t" --tol 0.005 | python3 -m json.tool
  echo
done
