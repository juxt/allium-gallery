#!/usr/bin/env bash
# Credit-score window demo. One distilled contract, checked against three candidate
# implementations of CRECUST's credit check:
#   faithful       score = mean of RESPONDERS; create iff >=1 replied   (the COBOL rule)
#   divide_by_5    divides by the fan-out of 5, not the responder count (a port bug)
#   timeout_error  fails the whole request if any agency times out       (a port bug)
# The monitor pinpoints exactly which rule each wrong port broke. No mainframe:
# generate_traces.py replays representative windows (see README).
set -u
HERE="$(cd "$(dirname "$0")" && pwd)"
ALLIUM="${ALLIUM:-$(cat "$HERE/.allium-path" 2>/dev/null || echo allium)}"
SPEC="$HERE/spec/credit.allium"
echo "### CHECK"
"$ALLIUM" check "$SPEC"
echo
for t in faithful divide_by_5 timeout_error; do
  echo "### MONITOR $t"
  "$ALLIUM" monitor "$SPEC" "$HERE/traces/$t.trace"
  echo
done
