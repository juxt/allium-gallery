# Demo 5 — real bank code: Apache Fineract

Part 3, verification. This answers the question of whether any of it survives on a real, large codebase. Talk line: "A penny buried in a long table gets past a capable model about a third of the time. It never gets past the gate."

State one thing before you start. This is a different checker from demos 2 to 4. `analyse` proves a property over all values on an abstract spec. This uses `monitor`, which checks the spec's invariants against concrete execution traces. That is bounded, not a proof: the confidence comes from the breadth of real inputs, not from covering all of them.

The traces come from driving Fineract's own `ProgressiveEMICalculator` over a grid of amounts, rates and terms from 1 to 24 months. Real code output, not a reimplementation. A few of the 150 schedules are in `traces/` here. The full set and the mutation harness are in the source tree below.

## Run: the invariants hold on real output

```
allium monitor LoanScheduleInvariants.allium traces/d1000_r9.99_m12.trace --tol 0.005
```

```
"detected": true, "periods": 12, "monitored": 6
emi_constant       holds:true  checks:121  max_residual:0.0
principal_split    holds:true  checks:12   max_residual:0.0
balance_rolls      holds:true  checks:11   max_residual:0.0
balance_monotonic  holds:true  checks:11   max_residual:0.0
conservation       holds:true  checks:1    max_residual:0.0
closes_to_zero     holds:true  checks:1    max_residual:0.0
```

Every invariant holds to the penny, residual zero, across all 150 schedules. Point at the trace: the final instalment reads `emi=87.94` where every other period reads `87.91`. Fineract absorbs its rounding into the last payment, so the principals still sum to the disbursed amount and the loan closes to zero. That property is now checked against a written spec rather than assumed.

## Run: the gate catches a break, and names it

A gate that only ever passes proves nothing. `traces/broken/` holds the same `d1000_r9.99_m12` schedule you just watched pass, mutated four ways. Each is one behaviour-breaking edit of the kind a refactor could introduce. Run the penny-leak, a single principal off by `0.01`, the change from `79.58` to `79.57` on the first row and nothing else:

```
allium monitor LoanScheduleInvariants.allium traces/broken/penny_leak__d1000_r9.99_m12.trace --tol 0.005
```

```
"detected": true, "periods": 12, "monitored": 6, "ok": false
emi_constant       holds:true
principal_split    holds:false  residual:0.01  witness: [p=p0] principal(p) = emi(p) - interest(p) (79.5700 vs 79.5800)
balance_rolls      holds:false  residual:0.01  witness: [next=p1, p=p0] outstanding_start(next) = outstanding_start(p) - principal(p) (920.4200 vs 920.4300)
balance_monotonic  holds:true
conservation       holds:false  residual:0.01  witness: [] sum(principal(p)) = disbursed (999.9900 vs 1000.0000)
closes_to_zero     holds:true
```

The gate does not just say BROKEN. It hands back a witness: the invariant that failed, the period it failed at, and the two numbers that should have matched. One penny buried in twelve rows, and it names conservation with `999.99` against `1000.00`. This is the row the model missed a third of the time, from the differential below.

The other three broken traces each violate a different law. `drop_final_rounding` breaks `closes_to_zero`, the loan ends at `0.03` instead of zero. `interest_tweak` breaks `principal_split`, the split no longer nets to the instalment. `neg_amortisation` breaks `balance_monotonic`, a principal of `-1.00` pushes the balance up to `1001.00` at step one. Point the same command at each to see the witness change.

## How the traces were made, and how the breaks were injected

Two separate mechanisms, easy to conflate, so keep them apart. The clean traces are real Fineract output. The broken traces are not. We never edit the Java.

### 1. Capture: real calculator output, nothing reimplemented

A JUnit harness in the Fineract tree instantiates the real `ProgressiveEMICalculator` with the same mock setup Fineract's own `ProgressiveEMICalculatorTest` uses (declining balance, monthly, DAYS_360/DAYS_30, HALF_EVEN rounding). It drives the calculator over a grid of 5 amounts, 5 rates and 6 terms, 150 schedules, and reads each period straight back off the model it returns. The `.trace` file is a transcript of what the real code produced.

```java
// ProgressiveEMITraceHarness.java: a JUnit test run inside the Fineract source tree.
// This is the real calculator, not a reimplementation.
private static final ProgressiveEMICalculator emiCalculator =
        new ProgressiveEMICalculator(new DefaultScheduledDateGenerator());

double[] DISBURSED = { 100, 1000, 5000, 12345.67, 999999.99 };
double[] RATES     = { 0.0, 5.0, 9.99, 18.0, 24.0 };
int[]    MONTHS    = { 1, 2, 3, 6, 12, 24 };          // 5 x 5 x 6 = 150 schedules

// Drive the real code, then read the schedule straight back off the model.
var model = emiCalculator.generatePeriodInterestScheduleModel(periods, details, null, mc);
emiCalculator.addDisbursement(model, DISBURSE_DATE, toMoney(disbursed));

double outstandingStart = disbursed;
for (RepaymentPeriod rp : model.repaymentPeriods()) {
    trace.append("period=%d emi=%s interest=%s principal=%s outstanding_start=%s is_last=%s%n"
        .formatted(i, m(rp.getEmi()), m(rp.getDueInterest()),
                   m(rp.getDuePrincipal()), m(outstandingStart), isLast ? "T" : "F"));
    outstandingStart = toDouble(rp.getOutstandingLoanBalance());   // next start = this end
}
// m(x): x rounded to 2 decimals, HALF_EVEN, matching the currency.
```

### 2. Mutation: edit the output, not the source

The breaks do not touch Fineract at all. A Node script reads a captured trace, changes one number to model what a regressed calculator would have emitted, re-renders the trace, and runs the monitor on it. Editing the output rather than the Java is deliberate: the passing side stays genuine real code, and each break is a one-line, reproducible edit that stands in for a behaviour-changing refactor.

```js
// value1-mutation.mjs: Node, runs OUTSIDE Fineract. It never edits the calculator.
// Read a real trace, change ONE number, re-monitor. Each mutation names the law it should break.
penny_leak: {
  breaks: "conservation",
  apply(m) {
    // one principal a penny light: 79.58 -> 79.57, the rest untouched
    m.periods[0].principal = money(num(m.periods[0].principal) - 0.01);
    return m;
  },
}

const broken = render(penny_leak.apply(parse(realTrace)));   // a trace a broken build would emit
// allium monitor LoanScheduleInvariants.allium broken.trace  ->  conservation holds:false
```

So the clean trace is a fact about the real code, and the broken trace is a hypothesis about a change to it. The monitor treats both the same way, which is the point: it does not know or care which calculator produced the numbers, it only checks them against the spec.

## Pre-baked: the gate catches injected breaks across the full grid

Do not run live, it is slow, and it needs all 150 traces (only four clean samples and four broken ones are copied here for the live `monitor` runs above). The full harness is not included here. These numbers come from `VALUE-FINDINGS.md` (copied here for reference), where the script injects behaviour-breaking changes into each schedule and runs the gate:

```
baseline (no mutation): 150/150 schedules pass, 0 false alarms

mutation             applicable   caught     names the right invariant
drop_final_rounding  96           96/96      96/96
penny_leak           125          125/125    125/125
interest_tweak       150          150/150    150/150
neg_amortisation     125          125/125    125/125
```

Every injected break caught on every schedule, the violated invariant named with its residual.

## Pre-baked: the model differential

Take `penny_leak`, a single 0.01 in a table of up to 24 rows, and ask a capable model to review each schedule in-head, no tools, VALID or BROKEN:

```
reviewer                    clean called VALID   penny-leak caught
deterministic gate          150/150 (0 false)    125/125 = 100%
model, in-head, no tools     12/12  (0 false)      8/12  =  67%
```

The model raised no false alarms but missed the penny one time in three. The gate does not depend on attention holding across a long numeric table.

## Limits, say them

- No real bug was found. Fineract is mature, well-tested code. The injected-mutation study is what shows the gate has teeth.
- `monitor` is bounded per schedule. It checks concrete traces, it does not prove properties for all inputs. Confidence rests on 150 schedules, not a proof.
- One subsystem, not whole-system scale.
- Property tests distilled from this spec do not out-detect Fineract's own suite. On this well-tested arithmetic they are a subset of it. The value is checkability and the gate, not finding bugs the existing tests miss.
