# Demos

Self-contained demo directories, originally built for a workshop. `cd` into one and run the commands in its README. The "talk part" column and the talk lines in each README are presenter notes from that workshop.

| dir | talk part | what it shows |
|---|---|---|
| `demo1-bank-account` | opener, TLA+ comparison | the canonical TLA+ 101 "no overdrafts" bug, and the same bug and fix in Allium — TLC finds it by state exploration, `analyse` by reasoning over the transition relation, and hands you the guard |
| `demo2-gateability` | Part 2, encoding | the same rule as a prose comment is invisible to the checker; as structure it can be checked |
| `demo3-design-time-verdict` | Part 2, encoding | an edit that breaks an invariant, caught at design time over all values, before any code |
| `demo4-reg-reporting-balance` | Part 3, verification | distil buggy code, assert the accounting identity, `analyse` finds where the code breaks it |
| `demo5-fineract-gate` | Part 3, verification | the distilled invariants hold on 150 real Fineract schedules, and catch every injected break |
| `demo6-double-entry` | Part 3, verification | a one-line double-entry invariant catches a ledger error nothing in the codebase checks for |
| `demo7-elicited-spec-gate` | Part 1 to Part 3 | the elicited spec becomes the gate: it catches a wrong-method or wrong-convention build, the same policy in prose cannot be run against anything |
| `demo17-bankofz-fundscheck` | Part 3, legacy modernisation | distil one overdraft obligation from the real IBM Bank of Z; `analyse` shows it isn't entailed by the money-movement logic, `monitor` shows it holds on the payment path and fails on teller/transfer/ims — a per-path rule a Java rewrite would flatten |
| `demo18-bankofz-penny` | Part 3, legacy modernisation | money parses through an IEEE double and truncates (zero `ROUNDED` in the whole CICS tree); the system of record is a penny low on 6% of inputs, and a correct-looking Java port diverges from it |
| `demo19-bankofz-creditwindow` | Part 3, legacy modernisation | a new customer's credit score is the mean of the agencies that answer within a 3s window; the spec pins the contract and each wrong port (divide-by-5, timeout-as-error) trips exactly its own invariant; the nonlinear mean is honestly deferred to `monitor` |
| `demo20-bankofz-counter` | Part 3, legacy modernisation | the account-number counter race, proved at design time: `analyse` proves the ENQ-locked allocator cannot hand two accounts the same number and refutes the non-atomic one, naming the offending action. The genuine concurrency-spec test — model the key as an abstract sort to stay in the EPR fragment |

Demos 17-20 are distilled from the full `IBM/Bank-of-Z` source and were verified against the binary on build
(2026-10-03). demo17/19 use stdlib-only trace models of the real paths (not the CICS/DB2 binary, which runs
only on z/OS); demo18 is deterministic arithmetic; demo20 is a pure design-time `analyse` proof (no traces).
Each carries real-source evidence under `source/`.

## Apache Fineract allocation-layer bugs (latent bugs found by distilling, confirmed on the real code)

| dir | what it shows |
|---|---|
| `demo21-fineract-allocation-cover` | **A one-character typo passes the product API's validation and bricks every repayment.** A misspelled allocation-rule name parses to `null`; the validator checks `size==12 && distinct` (null counts as a distinct value) but not total-cover/non-null; `groupingBy(getDueType)` then NPEs. **Confirmed by a red JUnit test on real Fineract 1.15.0**; a spec-grounded patch makes it green with the existing suite still passing. |
| `demo22-fineract-replay-overpayment` | **Replaying a loan silently converts a customer's overpaid credit into new debt** (the `monitor` showcase). **Confirmed by a red JUnit test on the real processor**, which also emits the trace; `monitor` over that real-code trace flags the chargeback creating 300 of new principal where 300 of credit should have absorbed it. |

How to run them:

Set `FINERACT_DIR` to a checkout of [Apache Fineract](https://github.com/apache/fineract) at 1.15.0 and run from this directory:

```
DEMOS=$PWD

# demo21 — the red test on the real codebase (then patch to green):
cd "$FINERACT_DIR"
cp "$DEMOS"/demo21-fineract-allocation-cover/realcode/AlliumAllocationCoverGapTest.java fineract-progressive-loan/src/test/java/org/apache/fineract/portfolio/loanproduct/domain/
./gradlew :fineract-progressive-loan:test --tests '*AlliumAllocationCoverGapTest*' --offline   # 1 of 2 fails = bug present
git apply "$DEMOS"/demo21-fineract-allocation-cover/realcode/cover-check.patch
./gradlew :fineract-progressive-loan:test --tests '*AlliumAllocationCoverGapTest*' --tests '*AdvancedPaymentAllocationsValidatorTest*' --offline  # green, suite still passes
git checkout -- fineract-progressive-loan/src/main/java/org/apache/fineract/portfolio/loanproduct/domain/AdvancedPaymentAllocationsValidator.java

# demo22 — the monitor showcase (trace captured from the real processor):
cd "$FINERACT_DIR"
cp "$DEMOS"/demo22-fineract-replay-overpayment/realcode/AlliumReplayOverpaymentTest.java fineract-provider/src/test/java/org/apache/fineract/portfolio/loanaccount/domain/transactionprocessor/impl/
./gradlew :fineract-provider:test --tests '*AlliumReplayOverpaymentTest*' --offline   # red test confirms the bug + emits real traces
cd "$DEMOS"/demo22-fineract-replay-overpayment
allium monitor spec/replay-conservation.allium traces/replay-from-real-code.trace   # VIOLATION (credit -> debt)
allium monitor spec/replay-conservation.allium traces/live-from-real-code.trace     # holds
```

The through-line across all of these: distil the real requirement as a spec → it catches what Fineract's own
validator/tests miss → running it (a red test on the real code, or `monitor` over a trace) makes the bug
viscerally real → the same spec grounds a safe patch, confirmed by re-running to green. A fourth candidate
(F-A4, an in-advance allocation order that contradicts its strategy name) was investigated and **downgraded**:
Fineract's own tests assert that order, so it is a misleading label, not a bug their tests miss.

## Preflight

The demos need an `allium` CLI that supports language version 4. Check with `allium --version`, which should list 4 among its language versions. Scripts use `allium` on your PATH, or `$ALLIUM` if set.

## Reading analyse output

`analyse` prints two advisory warnings on almost every spec here, a `linear-arithmetic tier` coverage line and a `states only what must not happen ... state an objective` nudge. Ignore both. The line to read is the one that reads `can break arithmetic invariant`. To cut the JSON down to it:

```
allium analyse SPEC.allium | python3 -c "import sys,json;[print(d['severity'].upper(),'—',d['message']) for d in json.load(sys.stdin)['diagnostics'] if 'invariant' in d['message']]"
```

## What to run live and what to pre-bake

Run `analyse` and `monitor` live. They are fast and give the same result every time. Do not generate code or tests live, it is slow and the output varies. The tables marked pre-baked in each README are captured numbers, not something to reproduce on stage.

Captured numbers come from the original runs; the harnesses that produced the slower ones are not included here.
