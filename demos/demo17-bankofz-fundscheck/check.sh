#!/usr/bin/env bash
# Funds-check demo — the two Allium beats, nothing hidden:
#   1. analyse the distilled spec  -> the overdraft floor is NOT entailed by the
#      money-movement logic, so it needs a separate guard (a design-time finding).
#   2. monitor each route's trace  -> the floor HOLDS on the payment path and
#      FAILS on teller / transfer / ims, each with a named witness row.
# No mainframe, no database: traces come from generate_traces.py, a faithful model
# of the four real paths (see README). The allium binary does the checking.
set -u
HERE="$(cd "$(dirname "$0")" && pwd)"
ALLIUM="${ALLIUM:-$(cat "$HERE/.allium-path" 2>/dev/null || echo allium)}"
SPEC="$HERE/spec/overdraft.allium"

echo "### 1. DESIGN TIME  —  allium analyse spec/overdraft.allium"
"$ALLIUM" analyse "$SPEC"
echo
echo "### 2. RUNTIME  —  allium monitor spec/overdraft.allium traces/<route>.trace"
for t in payment teller transfer ims; do
  echo "--- $t ---"
  "$ALLIUM" monitor "$SPEC" "$HERE/traces/$t.trace"
  echo
done
