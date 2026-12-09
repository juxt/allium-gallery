#!/usr/bin/env bash
# One published contract (the venue's booking rules); two very different components that each meet it,
# plus a third with a careless new feature that the checker refuses. Design-time, before any code.
set -u
cd "$(dirname "$0")"
if   [ -n "${ALLIUM:-}" ]; then A="$ALLIUM"
else A=allium; fi
for c in hold_then_confirm instant_confirm instant_confirm_bug; do
  v=$("$A" analyse "$c.allium" 2>/dev/null | python3 -c 'import sys,json
d=json.load(sys.stdin)
for x in d["diagnostics"]:
    if x.get("code") in ("contract-satisfied","contract-not-satisfied"): print(x["message"]); break')
  echo "== $c.allium =="; echo "   $v"; echo
done
