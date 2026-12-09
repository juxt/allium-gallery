#!/usr/bin/env bash
# Both a plain and an Allium-grounded engineer have the ledger's full contract. As a feature is added,
# the checker flags where it breaks a ledger obligation — at design time, before any code.
set -u
cd "$(dirname "$0")"
if   [ -n "${ALLIUM:-}" ]; then A="$ALLIUM"
else A=allium; fi
for c in consumer_v1 consumer_v2_bug consumer_v2_fixed; do
  v=$("$A" analyse "$c.allium" 2>/dev/null | python3 -c 'import sys,json
d=json.load(sys.stdin)
for x in d["diagnostics"]:
    if x.get("code") in ("contract-satisfied","contract-not-satisfied"): print(x["message"]); break')
  echo "== $c.allium =="; echo "   $v"; echo
done
