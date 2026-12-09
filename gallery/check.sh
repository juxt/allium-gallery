#!/usr/bin/env bash
# Runs the whole gallery. Directories are TYPES of issue; within each, every file flags something unique:
# a bug/fixed pair, extra `variant-*` flags, a `showcase` of an expressive feature, or a runtime trace.
# Nothing here is hand-written output — it is whatever `allium analyse` / `allium monitor` says today.
set -u
cd "$(dirname "$0")"
if   [ -n "${ALLIUM:-}" ]; then A="$ALLIUM"
else A=allium; fi

salient() {  # most salient line: a problem if any; else a positive verdict; else clean
  python3 -c '
import sys, json
ds = json.load(sys.stdin).get("diagnostics", [])
pick = next((x for x in ds if x.get("severity") == "error"), None) \
    or next((x for x in ds if x.get("severity") == "warning"), None) \
    or next((x for x in ds if x.get("code") in ("contract-satisfied","prevent-proved")), None)
print("clean" if not pick else "[%s] %s" % (pick.get("code") or "-", pick["message"].split(". ")[0][:100]))
'
}
advisory() {  # surface a named info/debug code (for advisory/debug showcases)
  python3 -c '
import sys, json
want = sys.argv[1]; ds = json.load(sys.stdin).get("diagnostics", [])
x = next((x for x in ds if x.get("code")==want), None)
print(("[%s] %s" % (want, x["message"].split(". ")[0][:85])) if x else "clean (no %s)" % want)
' "$1"
}
one() { echo "   $1: $( (cd "$2" && $A analyse "$3" 2>/dev/null) | salient)"; }

for d in $(ls -d [0-9]*/ | sort -t- -k1 -n); do
  d=${d%/}
  echo "== $d =="
  case "$d" in
    12-baseline-regression)
      echo "   guarantee weakened : $($A analyse "$d/weakened.allium"        --baseline "$d/baseline.allium"           2>/dev/null | salient)"
      echo "   objective removed  : $($A analyse "$d/objective-removed.allium" --baseline "$d/objective-baseline.allium" 2>/dev/null | salient)"
      echo "   prevent removed    : $($A analyse "$d/prevent-removed.allium"   --baseline "$d/prevent-baseline.allium"   2>/dev/null | salient)"
      echo "   (fix) preserved    : $($A analyse "$d/preserved.allium"        --baseline "$d/baseline.allium"           2>/dev/null | salient)" ;;
    13-vacuous-component)
      echo "   bug:   $( (cd "$d" && $A analyse bug.allium 2>/dev/null) | advisory vacuous-component)"
      echo "   fixed: $( (cd "$d" && $A analyse fixed.allium 2>/dev/null) | advisory vacuous-component)" ;;
    21-parameterised-venue)
      one "showcase (allocator uses map/Seat)" "$d" allocator.allium
      for v in "$d"/variant-*.allium; do [ -f "$v" ] && one "$(basename "$v" .allium)" "$d" "$(basename "$v")"; done ;;
    22-free-input)
      echo "   showcase (--min-severity debug): $( (cd "$d" && $A analyse --min-severity debug showcase.allium 2>/dev/null) | advisory free-input)" ;;
    27-epr-fragment)
      echo "   showcase (cyclic QAG): $( (cd "$d" && $A analyse showcase.allium 2>/dev/null) | advisory not-in-epr)"
      one "variant-in-epr (acyclic)" "$d" variant-in-epr.allium ;;
    30-paxos)
      echo "   bug (existential macros): $( (cd "$d" && $A analyse bug.allium 2>/dev/null) | advisory not-in-epr)"
      one "fixed (stored max, in EPR)" "$d" fixed.allium ;;
    23-runtime-monitor)
      echo "   good.trace: $($A monitor "$d/spec.allium" "$d/good.trace" 2>/dev/null | python3 -c 'import sys,json;print("ok=",json.load(sys.stdin).get("ok"))')"
      echo "   bad.trace : $($A monitor "$d/spec.allium" "$d/bad.trace"  2>/dev/null | python3 -c 'import sys,json;d=json.load(sys.stdin);print("ok=",d.get("ok"),"|",str(d.get("violations",[{}])[0])[:70])')" ;;
    38-consistency-checking)
      for h in "$d"/*.json; do
        m=serializable; case "$(basename "$h")" in shadowed-read*) m=causal;; stale-read*) m=strict-serializable;; write-skew-si*) m=snapshot-isolation;; esac
        echo "   $(basename "$h" .json) (--model $m): $($A monitor "$h" --model "$m" 2>/dev/null | python3 -c '
import sys, json
d = json.load(sys.stdin); v = d.get("verdict")
kind = v if isinstance(v, str) else list(v.keys())[0]
print(("holds" if d.get("holds") else "VIOLATION: " + kind))' 2>/dev/null)"
      done ;;
    39-anomaly-surface|40-invariant-confluence|43-schedule-independence)
      for s in "$d"/*.allium; do
        echo "   $(basename "$s" .allium):"
        $A analyse "$s" 2>/dev/null | python3 -c '
import sys, json
codes = ("coordination-required","order-dependent","schedule-independent","anomaly-possible")
ds = [d for d in json.load(sys.stdin)["diagnostics"] if d.get("code") in codes]
print("\n".join("     ["+d["code"]+"] "+d["message"][:110] for d in ds) or "     (no coordination concern — safe coordination-free)")'
      done ;;
    41-prove-then-monitor)
      echo "   design-time plan   : must_coordinate = $($A analyse "$d/overdraft.allium" 2>/dev/null | python3 -c 'import sys,json,re
inv=sorted({re.search(r"invariant .([^`]+).",m["message"]).group(1) for m in json.load(sys.stdin)["diagnostics"] if m.get("code")=="coordination-required"})
print(inv)')"
      echo "   runtime uncoordinated: $($A monitor "$d/overdraft.allium" "$d/uncoordinated.trace" 2>/dev/null | python3 -c 'import sys,json;d=json.load(sys.stdin);print("ok=",d["ok"],"|",[(v.get("invariant"),v.get("witness")) for v in d.get("violations",[])])')"
      echo "   runtime coordinated  : $($A monitor "$d/overdraft.allium" "$d/coordinated.trace" 2>/dev/null | python3 -c 'import sys,json;d=json.load(sys.stdin);print("ok=",d["ok"])')" ;;
    42-spec-relative-consistency)
      for h in clean impossible-value dirty-read lost-update; do
        echo "   $h: $($A monitor "$d/ledger.allium" "$d/$h.json" --model serializable 2>/dev/null | python3 -c 'import sys,json;d=json.load(sys.stdin);v=d["verdict"];print("holds" if d["holds"] else "VIOLATION: "+(v if isinstance(v,str) else list(v.keys())[0]))')"
      done ;;
    44-capital-markets-margin)
      echo "   analyse (coordination):"
      $A analyse "$d/margin.allium" 2>/dev/null | python3 -c 'import sys,json
for x in json.load(sys.stdin)["diagnostics"]:
  if x.get("code") in ("coordination-required","schedule-independent"): print("     ["+x["code"]+"]",x["message"][:100])'
      for h in lost-update house-lost-update; do
        echo "   monitor $h: $($A monitor "$d/margin.allium" "$d/$h.json" --model serializable 2>/dev/null | python3 -c 'import sys,json
v=json.load(sys.stdin)["verdict"]
kind=v if isinstance(v,str) else list(v.keys())[0]
key=(v[kind].get("key","") if isinstance(v,dict) and isinstance(v[kind],dict) else "")
print("VIOLATION: "+kind+(" on "+key if key else ""))')"
      done ;;
    45-fault-composition)
      $A analyse "$d/replication-margin.allium" 2>/dev/null | python3 -c 'import sys,json
for x in json.load(sys.stdin)["diagnostics"]:
  if x.get("code") in ("coordination-required","schedule-independent"): print("   ["+x["code"]+"]",x["message"][:100])' ;;
    *)
      [ -f "$d/bug.allium" ]      && one "bug" "$d" bug.allium
      [ -f "$d/fixed.allium" ]    && one "fixed" "$d" fixed.allium
      [ -f "$d/showcase.allium" ] && one "showcase" "$d" showcase.allium
      for v in "$d"/variant-*.allium; do [ -f "$v" ] && one "$(basename "$v" .allium)" "$d" "$(basename "$v")"; done ;;
  esac
done
