#!/usr/bin/env bash
#
# check-traces.sh — run `allium monitor` on the two large real-Fineract traces and show the verdicts.
# The correct trace holds; the trace generated after the config change fails, and the monitor points
# at the first offending row. No human could scan 2,000 rows; the monitor does it instantly.
#
set -u
cd "$(dirname "$0")"

# resolve a v4 allium: ALLIUM override, else PATH
if   [ -n "${ALLIUM:-}" ]; then A="$ALLIUM"
else A=allium; fi

SPEC=spec/loan.allium

for t in correct broken; do
  f="demo/traces/$t.trace"
  rows=$(grep -c '^period=' "$f")
  echo "======================================================================"
  echo "  $t trace: $rows rows of real ProgressiveEMICalculator output"
  echo "  first two data rows:"
  grep '^period=' "$f" | head -2 | sed 's/^/    /'
  echo "  \$ allium monitor $SPEC $f"
  "$A" monitor "$SPEC" "$f" | python3 -m json.tool
  echo
done
