#!/usr/bin/env bash
# Design-time: the checker refuses the incomplete design and passes the complete one.
# Code-out: the hidden test suite scores the obligations-blind and spec-guided solutions.
set -u
cd "$(dirname "$0")"
if   [ -n "${ALLIUM:-}" ]; then A="$ALLIUM"
else A=allium; fi
echo "== DESIGN TIME (the checker, on a lightweight artefact, before any code) =="
for d in design_naive design_safe; do
  v=$("$A" analyse "$d.allium" 2>/dev/null | python3 -c 'import sys,json
d=json.load(sys.stdin)
for x in d["diagnostics"]:
    if x.get("code") in ("contract-satisfied","contract-not-satisfied"): print(x["message"].split(":")[0]+":"+x["message"].split(":",1)[1][:80]); break')
  echo "  $d.allium -> $v"
done
echo "== CODE OUT (the held-out test suite: obligations the shipped code satisfies) =="
T=$(mktemp -d); cp harness.py test_obligations.py "$T"/
for sol in solution_naive solution_with_libspec; do
  cp "$sol.py" "$T/solution.py"
  r=$( cd "$T" && SOLUTION=solution python3 -m pytest test_obligations.py -q 2>/dev/null | tail -1 )
  echo "  $sol.py -> $r"
done
rm -rf "$T"
