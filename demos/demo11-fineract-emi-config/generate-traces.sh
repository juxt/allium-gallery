#!/usr/bin/env bash
#
# generate-traces.sh — regenerate the two traces from the REAL Fineract ProgressiveEMICalculator, once
# under the contracted day-count (30/360) and once after a config change (actual/365). Requires a
# Fineract source checkout (set FINERACT_DIR) and its Gradle build. The traces are committed, so this
# is only needed to re-prove they come from real Fineract, or to change the grid.
#
set -euo pipefail
cd "$(dirname "$0")"
HERE="$PWD"

FINERACT_DIR="${FINERACT_DIR:?set FINERACT_DIR to an Apache Fineract checkout}"
if [ ! -f "$FINERACT_DIR/gradlew" ]; then
  echo "Fineract checkout not found at $FINERACT_DIR." >&2
  echo "Clone github.com/apache/fineract and set FINERACT_DIR=/path/to/it." >&2
  exit 1
fi

TESTDIR="$FINERACT_DIR/fineract-progressive-loan/src/test/java/org/apache/fineract/portfolio/loanproduct/calc"
cp harness/AlliumBulkTraceTest.java "$TESTDIR/"

gen() {  # $1 = day-count, $2 = output trace
  ( cd "$FINERACT_DIR" && ./gradlew :fineract-progressive-loan:test \
       --tests "org.apache.fineract.portfolio.loanproduct.calc.AlliumBulkTraceTest" \
       --init-script "$HERE/harness/forward-props.init.gradle" \
       -Dallium.diy="$1" -Dallium.trace.out="$2" --rerun-tasks --console=plain -q )
}

echo "==> Generating CORRECT trace (day-count 30/360) from the real ProgressiveEMICalculator…"
gen DAYS_360 "$HERE/demo/traces/correct.trace"
echo "    $(grep -c '^period=' demo/traces/correct.trace) rows -> demo/traces/correct.trace"

echo "==> Changing ONE config value (day-count -> actual/365) and regenerating from the SAME calculator…"
gen DAYS_365 "$HERE/demo/traces/broken.trace"
echo "    $(grep -c '^period=' demo/traces/broken.trace) rows -> demo/traces/broken.trace"

echo "==> Done. Now run ./check-traces.sh"
