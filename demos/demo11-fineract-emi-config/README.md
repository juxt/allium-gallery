# Real Fineract, a large trace, and a config change that breaks it silently

This demo runs the **real** Apache Fineract loan-schedule engine, captures a large trace of its output,
and shows that changing one configuration value silently changes the numbers, in a way the code never
flags, and that a distilled specification catches it instantly across thousands of rows no human would
read.

Unlike the other live demos, the trace here is produced by the genuine
`ProgressiveEMICalculator` executing, not a reproduction.

## The idea

Fineract computes each period's interest using a day-count convention (days-in-month over
days-in-year). Under the common 30/360 convention, a period's interest is the opening balance times the
monthly rate. Change the convention to actual/365, a single configuration value, and every interest
figure shifts by roughly one and a half percent. The calculator does not complain: a different
convention is a perfectly valid setting, and the schedule it produces is still internally consistent
(the instalment still splits into interest and principal, the balance still rolls forward). Nothing in
the code flags it. But if your product's contract assumes 30/360, the deployed numbers are now wrong,
silently.

The distilled spec pins the contracted convention. Fineract accrues interest daily and rounds to the
cent, so its figure sits within a penny of the idealised monthly formula; the invariant admits that
penny of rounding, while a day-count drift lands far outside it (about 20p on the first period alone).
The spec holds on the correctly configured output and fails the moment the convention drifts, pointing
at the exact row.

## What is real

- `source/ProgressiveEMICalculator.java` is the genuine Fineract engine.
- `harness/AlliumBulkTraceTest.java` drives that real engine over ~90 loans and writes one trace per
  run; the day-count convention is read from a system property, so the same real code runs under the
  contracted config and the changed config.
- `demo/traces/correct.trace` and `demo/traces/broken.trace` are the real engine's output, ~2,160 rows
  each, one per repayment period across all the loans. They are committed so the demo runs without a
  Fineract build; `generate-traces.sh` regenerates them from source.
- `spec/loan.allium` was distilled from the calculator, each invariant tied to its logic.

## Prerequisites

- A v4-capable `allium` (`allium --version` lists language version 4). If it is not on your PATH,
  `export ALLIUM=/path/to/allium`.
- Python 3 (for pretty-printing the monitor output).
- Regenerating the traces additionally needs a Fineract source checkout and its Gradle build
  (`FINERACT_DIR`); the committed traces mean this is optional.

## Run it

```sh
# 1. the spec distilled from the real calculator, verified by the checker
allium analyse spec/loan.allium

# 2. monitor the two large real-Fineract traces and see the verdicts
./check-traces.sh
```

`check-traces.sh` shows, for each ~2,160-row trace, the first couple of rows and the monitor verdict.
The correct trace passes all four invariants. The broken trace fails `interest_matches_contract` at the
first row, with the witness `outstanding_start(p) * annual_rate(p) / 1200 - interest(p) <= 1/100 (0.2033
vs 0.0100)`, while `principal_split`, `interest_nonneg` and `interest_le_emi` all still hold, because the
schedule is internally consistent. That contrast is the whole point: the config change is invisible to
the structural checks and to the code, and only the contract-pinned value invariant catches it.

To regenerate the traces from the real engine (optional):

```sh
FINERACT_DIR=/path/to/fineract-checkout ./generate-traces.sh
```

This runs the real `ProgressiveEMICalculator` twice, once with the day-count convention set to 30/360
and once to actual/365, the single configuration change, and writes the two traces. Then rerun
`./check-traces.sh`.

## Why this matters

The calculation is correct code, unchanged between the two runs. The difference is one configuration
value, the kind of environmental setting that drifts between environments or is set wrong on a new
deployment. It changes real money on every schedule, the code raises nothing, and the schedules look
self-consistent. Reviewing 2,160 rows by hand to notice a one-and-a-half-percent interest shift is not
feasible. The monitor, given a spec that pins the intended behaviour, flags it in milliseconds and names
the first offending row. That is the value: a specification checked against the running system's own
output catches configuration-induced errors that neither the code nor a human reviewer will.

## Honest scope

The interest figures are the genuine calculator's. The demo compares two real runs under different
day-count configuration; it is not a claim of a defect in Fineract (a 30/360 deployment is correct for a
30/360 contract). What it demonstrates is real and general: a configuration factor that silently changes
a financial result, invisible to the code, caught by a spec monitored against the output. The monitor
consumes traces, so against a live Fineract it would read the schedules the system already produces.

## Files

```
source/ProgressiveEMICalculator.java   the real Fineract engine the spec was distilled from
harness/AlliumBulkTraceTest.java       drives the real engine over many loans; day-count from a property
harness/forward-props.init.gradle      lets generate-traces.sh pass that property into a clean checkout
spec/loan.allium                       the distilled spec (4 invariants; interest pinned to the contract)
generate-traces.sh                     regenerate both traces from the real engine (needs FINERACT_DIR)
check-traces.sh                        monitor both traces, show the verdicts (the live demo step)
demo/traces/correct.trace              real output under 30/360 (~2,160 rows), the monitor passes
demo/traces/broken.trace               real output under actual/365 (~2,160 rows), the monitor fails
```
