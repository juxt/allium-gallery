#!/usr/bin/env bash
# Run the checker on both consumers against the imported gateway library spec. The correct one satisfies
# the contract; the buggy one is refused, naming the action that violates the gateway's obligation.
set -u
cd "$(dirname "$0")"
if   [ -n "${ALLIUM:-}" ]; then A="$ALLIUM"
else A=allium; fi
for c in consumer_ok consumer_bug; do
  echo "======================================================================"
  echo "  \$ allium analyse $c.allium"
  "$A" analyse "$c.allium" 2>/dev/null | python3 -c '
import sys,json
d=json.load(sys.stdin)
for x in d["diagnostics"]:
    if x.get("code") in ("contract-satisfied","contract-not-satisfied"):
        print("   "+x["severity"].upper()+": "+x["message"])
'
  "$A" analyse "$c.allium" >/dev/null 2>&1; echo "   exit: $?"
done
