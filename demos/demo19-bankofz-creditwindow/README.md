# demo19 — the credit score is the mean of whoever answers in time

**The story.** When Bank of Z creates a customer, `CRECUST` fires five credit agencies asynchronously,
waits **one fixed 3-second window**, and then takes whatever replies arrived. The stored credit score is
the **integer mean of only the responders** — the divisor is the responder count, never the fan-out of
five — and **zero responders aborts customer creation**. The behaviour is non-deterministic (it depends on
which agencies win the timing race), the code comment is wrong about it, and there are no example tests for
it, so it is exactly the kind of intent that survives in neither code comments nor tests. A modernisation to
Java has four ways to get it wrong; the spec pins the contract so each is caught.

## What the demo shows

One distilled contract (`spec/credit.allium`), checked against three candidate implementations of the
credit check. The monitor pinpoints exactly which rule each wrong port broke:

| candidate | what it does | monitor verdict |
|-----------|--------------|-----------------|
| `faithful` | mean of responders; create iff ≥1 replied (the COBOL rule) | all invariants hold |
| `divide_by_5` | divides the sum by 5, not by the responder count | **`score_is_responder_mean` fails** |
| `timeout_error` | fails the whole request if any agency times out | **`proceeds_on_partial` fails** |

The four invariants: `score_is_responder_mean` (floor of sum ÷ responders, checked per row), 
`at_most_five_responders`, `no_creation_without_a_responder` (zero responders ⇒ not created), and
`proceeds_on_partial` (one-to-four responders ⇒ still created).

Run it:

```
python3 generate_traces.py      # faithful / divide_by_5 / timeout_error traces over representative windows
./check.sh                      # check + monitor each candidate
```

## Where this is in the real code (verified)

- `CRECUST.cbl:733` `EXEC CICS DELAY FOR SECONDS(3)` — the single window.
- `CRECUST.cbl:749` `EXEC CICS FETCH ANY … NOSUSPEND` — drain only the children that finished (non-blocking).
- `CRECUST.cbl:812` `COMPUTE WS-ACTUAL-CS-SCR = WS-TOTAL-CS-SCR / WS-RETRIEVED-CNT` — mean over the responder count, integer truncation.
- `CRECUST.cbl:774` `IF WS-RETRIEVED-CNT = 0 → WS-CREDIT-CHECK-ERROR = 'Y'` — zero responders aborts (before the counter increment and the DB2 insert, so no customer row is written).
- `CRDTAGY1.cbl:110` random 1-3s delay; `:201` random score 1-999. All five agencies are identical.

The four Java-port traps: wait for all five (`allOf().join()`), treat a timeout as an error, divide by five,
or use a rounding/float average. `divide_by_5` and `timeout_error` are shown here; see below on the others.

## The real highlight: the checker is honest about what it cannot prove

This is a **windowed-reducer** demo, and its sharpest point is the **decidable-fragment boundary**. The
contract — score is the floor of sum ÷ responders — is nonlinear (a division by a variable), so at design time
`analyse` does not pretend to prove it. It says so explicitly:

> `Not checked statically, use monitor on real traces: score_is_responder_mean (a product of two unknowns).`

That refusal is the feature. The tool will not hand you false assurance for a property outside its fragment;
it tells you the honest status and points you at `monitor`, which does check it exactly, per row. The other
three invariants (the bounds and the create-iff-responder gates) are linear and `analyse` handles them.

This is **not** a concurrency demo. The async fan-out, the 3-second window and the response race live entirely
in `generate_traces.py`; the spec is observable-state with no actions, so `analyse` reasons about no
interleavings. (The genuine concurrency finding in this codebase — the account-number counter race, F3 — IS
provable at design time: see **demo20**, which models the number as an abstract sort and gets `analyse` to
prove the locked allocator duplicate-free and refute the unlocked one. demo19's nonlinear *mean* is the part
that genuinely stays outside the fragment and defers to `monitor`.)

## Honest scope

`generate_traces.py` replays a fixed, representative spread of windows (5/3/2/1/0 responders) so the demo is
reproducible and covers the edge cases — it is a model, not the CICS binary (Bank of Z runs only on z/OS; see
demo9). The real-source evidence is in `source/evidence.cbl`.

One trap this per-event spec does **not** catch: a "wait for all five" port. It always sees five responders,
so every per-event invariant holds; what it changes is the *distribution* (it never experiences a partial
window), a property of the run, not of a single creation. Catching that needs a distributional check over many
traces, not this contract. Stated plainly so the demo does not overclaim.
