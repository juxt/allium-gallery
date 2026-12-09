#!/usr/bin/env bash
# Both the plain and the Allium path have the full venue contract. As a feature is added, the checker
# flags where it collides with the venue's obligations — at design time, before any code.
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
