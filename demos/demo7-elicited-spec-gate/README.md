# Demo 7 — the spec you elicited becomes the gate

Part 1 to Part 3, the whole talk in one directory. Talk line: "The spec you interviewed for in Part 1 is the thing that catches the bug in Part 3. Prose stops at the interview."

Part 1 showed a disciplined interview gets the bespoke decisions out. This shows what that spec is then worth: the same decisions, written in Allium, run as a gate over an implementation's output. The identical policy in prose (`meridian-schedule.prose.md`) cannot be run against anything.

The policy is Meridian's, from the loan-schedule task: equal-principal amortisation (constant principal, so the instalment declines), declining-balance interest, 30/360 day-count. None of them the common default.

## The two traces for the talk (the minimal story)

For the on-stage story you only need two runs, both against real model output.

**1. The failing trace: the implementation built without the spec.** A model given only the brief built annuity/EMI (constant instalment, principal grows each period). The gate rejects it:

```
allium monitor meridian-schedule.allium traces/model_built_from_brief.trace --tol 0.005
# ok:false, exit 1
# equal_principal  holds:false  witness: [p=p0, q=p1] principal(p) = principal(q) (946.1900 vs 955.6500)
```

Six of the seven invariants hold; only `equal_principal` fails. The one thing the model could not know is the one thing the gate flags.

**2. The resolved trace: the implementation built with the spec.** Give the same model the spec and it builds equal-principal (constant principal `1000.00`, declining instalment). The gate passes:

```
allium monitor meridian-schedule.allium traces/model_built_from_spec.trace --tol 0.005
# ok:true, exit 0 — all seven hold
```

One caveat so the diff on screen does not surprise you: these two traces are **not** near-identical. Every row differs, because the fix is a change of amortisation method (EMI to equal-principal), which is the bug itself. The failing trace has a constant instalment with growing principal; the resolved one has constant principal with a declining instalment. That visible structural difference is the point, not a distraction. If you ever want a one-line fail/fix diff instead, that only exists among the injected mutants (`broken/penny_leak.trace` against `meridian_correct.trace`), but those are not captured from a real build, so they do not carry the "the code was fixed" story.

Everything below is the fuller version of these same two runs, plus the injected mutants and the pipeline detail.

## Provenance (read this first, it is the crux)

This is the greenfield path, and the two artefacts have independent origins:
- `meridian-schedule.allium` is authored from the intended policy (the elicited decisions). It is NOT distilled from any code.
- The code under test is written by a model from the brief.

Because the spec comes from what Meridian wanted and the code comes from what the model built, they can disagree, and the disagreement is the bug. This is the opposite of the distill path (demo 4), where the spec is extracted from the code and so agrees with it by construction; there the catch needs an independently asserted invariant the code does not honour. Here no distillation is involved, and there is no v3 anywhere in this demo.

## How the gate works (the mechanism)

`monitor` does not look at code. It looks at a **trace**: one row per period of a schedule an
implementation actually produced, and it evaluates each invariant on those concrete numbers. A trace
is a plain text file, one period per line, then the loan-level `given` values:

```
period=0 instalment=1120.00 interest=120.00 principal=1000.00 outstanding_start=12000.00 rate_factor=0.01 is_last=F
period=1 instalment=1110.00 interest=110.00 principal=1000.00 outstanding_start=11000.00 rate_factor=0.01 is_last=F
...
period=11 instalment=1010.00 interest=10.00 principal=1000.00 outstanding_start=1000.00 rate_factor=0.01 is_last=T
given disbursed=12000.00
given annual_rate=0.12
```

Each field is a piece of observable state the spec names (`principal(p)`, `outstanding_start(p)`, and
so on). `monitor` reads them and checks, for every period, statements like
`principal(p) = principal(q)` (equal principal) and `sum p :: principal(p) = disbursed`
(conservation). Where a statement fails, it reports the invariant, the period, and the two numbers.

### Where a trace comes from

Two sources in this demo:

1. **Reference and mutants** — `gen.py` computes them directly (the correct schedule and the injected
   wrong ones).
2. **A real implementation** — you run the implementation, take the schedule it produces, and adapt
   it to a trace. `trace_from_impl.py` is that adapter: it reads the schedule as CSV rows
   `period,opening_balance,interest,principal` and derives the two fields the raw output does not
   carry:

   ```python
   rate_factor = round(interest / opening, 6)   # the periodic rate the code actually used
   instalment  = interest + principal
   ```

   deriving `rate_factor` from the code's own numbers is what lets the day-count invariant catch a
   wrong basis: a build that used actual/365 reports a factor of ~0.009863, and
   `rate_factor(p) * 360 = annual_rate * 30` fails.

In production you would skip the CSV hop and instrument `generate_schedule` to emit these rows as it
runs, which is exactly how the Fineract traces were dumped from Fineract's own execution.

### The pipeline, end to end

```mermaid
flowchart LR
  brief["Vague brief"] --> model["Model implements<br/>generate_schedule"]
  model --> run["Run it"]
  run --> csv["Schedule rows<br/>period, opening,<br/>interest, principal"]
  csv --> adapter["trace_from_impl.py"]
  adapter --> trace[("schedule.trace")]
  spec["meridian-schedule.allium<br/>(7 invariants)"] --> monitor{{"allium monitor"}}
  trace --> monitor
  monitor --> verdict["per-invariant verdict<br/>+ witness numbers"]
```

### The whole talk, one thread

```mermaid
flowchart LR
  P1["Part 1: elicit<br/>Meridian policy"] --> spec["meridian-schedule.allium"]
  spec --> P2["Part 2: encode<br/>a checker can act on it"]
  spec --> gate{{"Part 3: monitor<br/>gate over output"}}
  impl["Model's build"] --> gate
  gate --> ok["pass: build matches policy"]
  gate --> fail["fail: equal_principal,<br/>946.19 vs 955.65"]
```

## Run: the correct schedule passes

`meridian-schedule.allium` carries the policy as seven invariants. `traces/meridian_correct.trace` is a schedule that obeys it.

```
allium monitor meridian-schedule.allium traces/meridian_correct.trace --tol 0.005
```

All seven hold, residual zero: equal principal, declining-balance interest, 30/360, instalment split, balance roll-forward, conservation, closes to zero.

## Run: the genuine catch — a model builds it wrong, unprompted

This is the payoff, and it is not injected. Hand a capable model the vague brief (no stakeholder, no spec) and ask it to implement the schedule. It builds annuity (equal instalments), the confident default Part 1's guess-map showed it picks every time. `traces/model_built_from_brief.trace` is that model's real output, put through the pipeline above:

```
# how the trace was made (the model's schedule output -> adapter -> trace):
python3 trace_from_impl.py 0.12 < model_output.csv > traces/model_built_from_brief.trace

# the gate:
allium monitor meridian-schedule.allium traces/model_built_from_brief.trace --tol 0.005
```

Six of seven invariants hold: the model's schedule is competent, it conserves principal, closes to zero, computes interest on the declining balance. Only `equal_principal` fails, witness `946.19 vs 955.65`, because the model built the common method, not Meridian's. The one thing it could not know is the one thing the gate catches.

- KEY LINE: "The model built something plausible and internally consistent. The only thing wrong was our policy, and that is the only thing the gate flagged."

This closes the loop: Part 1 measured that a model guesses this decision wrong every time; Part 3 catches it doing exactly that, on the spec you elicited. Fineract could not show this, because Fineract's code is already correct, so its breaks had to be injected. Here the break is real.

### The positive control: give the model the spec, and it builds right

Hand the same model the v4 spec instead of the bare brief and it builds equal-principal correctly. `traces/model_built_from_spec.trace` is that output, and it passes all seven invariants.

```
allium monitor meridian-schedule.allium traces/model_built_from_spec.trace --tol 0.005
```

So the spec pays off twice on the same policy: as *input* it fixes the build (equal-principal, not EMI), and as a *gate* it proves the build is right. Prose could do the first, a capable model follows it, but not the second.

## Run: injected mutants (the structural catches)

The genuine catch above covers the amortisation-method error. `traces/broken/` holds three more, for the errors that are harder to elicit on demand: a wrong convention and two arithmetic slips. Run each:

```
allium monitor meridian-schedule.allium traces/broken/wrong_daycount.trace --tol 0.005
allium monitor meridian-schedule.allium traces/broken/non_closing.trace    --tol 0.005
allium monitor meridian-schedule.allium traces/broken/penny_leak.trace     --tol 0.005
```

What each does, and the law it trips:

- **wrong_daycount** — used actual/365 instead of 30/360. Fails `daycount_30_360`, witness `3.5507 vs 3.6000`, and nothing else. The clean single-law convention catch.
- **non_closing** — left the final rounding unreconciled, so the loan ends at 0.03 not zero. Trips three at once: `equal_principal` (the short final principal differs from the rest), `conservation`, and `closes_to_zero`.
- **penny_leak** — one principal a penny short. Trips the same three, at residual 0.01.

The gate does not just say BROKEN, it names the invariant, the period, and the two numbers that should have matched. (`traces/broken/equal_instalment.trace` is still here too, a hand-built EMI schedule identical to what the model produced above, kept so the mutant set is complete.)

## The point

Point at the two files. `meridian-schedule.allium` and `meridian-schedule.prose.md` state the same policy. Only one has a command you can run. Switch an implementation to EMI or to actual/365, and the Allium spec objects with a named, reproducible verdict; the prose document says nothing, because nothing can act on it.

- KEY LINE: "Prose carries you to the end of the interview. The spec carries you into CI."

## Honest bound

- `monitor` checks the invariants against the traces you give it. It is a gate over real output, not a proof over all inputs, the same tool and the same bound as the Fineract demos.
- `analyse` (proof over all states) is only PARTIAL here: declining-balance interest is `rate_factor × outstanding`, a product of two per-period values, which is outside the linear-arithmetic tier and is left unchecked. The structural and linear invariants (equal principal, day-count, conservation, closing) are in scope; the nonlinear interest identity is monitor-only. Say which tool you are showing.

## Reproduce

- `gen.py` produces the correct schedule and the injected mutants (`python3 gen.py`). Numbers are chosen to land exactly on 2dp so the correct schedule has no rounding noise.
- `trace_from_impl.py` turns an implementation's schedule output (CSV `period,opening_balance,interest,principal`) into a trace: `python3 trace_from_impl.py 0.12 < impl_output.csv > out.trace`. This is how the two `model_built_from_*` traces were produced.
- The two model traces are committed so the demo is deterministic on stage; regenerate them by re-prompting a model with the brief (fails) or the spec (passes) and re-running the adapter.
