#!/usr/bin/env bash
# Penny-bug demo. The real rule (verified in source): across the whole CICS COBOL
# tree there is ZERO `ROUNDED` and ZERO `ON SIZE ERROR`. Amounts parse through a
# COMP-2 double then MOVE into S9(10)V99 -> truncate toward zero (BNK1CRA.cbl:72/498/1133).
# So the system of record posts a penny LOW on ~6% of ordinary inputs, and a
# "correct" rewrite that rounds properly DIVERGES from it. Both shown below.
set -u
HERE="$(cd "$(dirname "$0")" && pwd)"
ALLIUM="${ALLIUM:-$(cat "$HERE/.allium-path" 2>/dev/null || echo allium)}"
SPEC="$HERE/spec/posting.allium"
echo "### CHECK"
"$ALLIUM" check "$SPEC"
echo
echo "### MONITOR faithful_port  — reproduces the quirk: port matches the record,"
echo "###   but record_matches_entered FAILS (the mainframe itself under-posts a penny)"
"$ALLIUM" monitor "$SPEC" "$HERE/traces/faithful_port.trace"
echo
echo "### MONITOR correct_port   — rounds correctly: port_matches_record FAILS"
echo "###   (the correct rewrite diverges from the system of record by a penny)"
"$ALLIUM" monitor "$SPEC" "$HERE/traces/correct_port.trace"
echo
