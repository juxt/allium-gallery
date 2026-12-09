# Demo 4 — the report that must balance

Part 3, verification. Point `distill` at existing code, assert the regulatory rule, and `analyse` finds where the code breaks it.

A balance sheet must satisfy `assets = liabilities + equity` before it goes to a regulator. `buggy.py` posts an accrual as two half-entries, which loses a dollar on odd amounts, so the sheet fails to balance, but only for odd accruals. A check that samples a few even amounts passes it. `analyse` proves the identity over every amount, so it cannot miss it and cannot raise a false alarm.

`distilled.v4.allium` is a model of `buggy.py`, distilled from it, so the bug in the spec mirrors a bug in real code.

## Run

```
cat distilled.v4.allium
allium analyse distilled.v4.allium
```

```
action `post` in `BalanceReport` can break arithmetic invariant `accounting_identity`:
... To fix, guard it: `requires assets(e) + accrual = liabilities(e) + equity(e) + equity_delta`.
```

The suggested guard reduces to `accrual = equity_delta`, which is the condition the odd-accrual bug violates. This time the guard is meaningful, say so. Keep `buggy.py` and `correct.py` open beside the output.

## Three conditions to state out loud

A sceptic will find these if you do not.

1. You supply the invariant. The accounting identity is a known regulatory rule you assert. Distill will not invent a rule the buggy code visibly does not honour.
2. Model the effect as an action, not a static law. Written as an absolute law `equity = base + accrual/2 + accrual/2`, v4's `/` is real division, so it simplifies to `equity = base + accrual`, the identity looks satisfiable, and `analyse` flags nothing. The bug shows only when the effect is an `action` with a bracketed effect, which engages the preservation checker.
3. v4 cannot express the parity. It has no integer division or `mod`, so "loses a dollar only on odd amounts" is not statable. The spec captures an over-approximation, `accrual - 1 <= equity_delta <= accrual`, which catches the dollar loss but not the odd-only condition. This is your "what it cannot check" point.

## Do not put this on a slide

`buggy.py` carries a `# BUG: loses $1 for odd accrual` comment. That is an author's note, the model that generated the test arms never saw it. Show the behaviour, not the comment, or it looks like you tipped the model off.

## The contrast, pre-baked, do not run live

This is the foil, not an Allium benefit. Generated pre-submission checks fail by raising a false alarm and blocking a valid filing. From `RESULT.md`, N=6, two routes to a gate:

| route to a gate | opus | sonnet |
|---|---|---|
| prove it, `analyse` | 100 | 100 |
| generate tests, no-spec | 100 | 66.7 |
| generate tests, prose | 66.7 | 50 |
| generate tests, v3 | 100 | 0 |

On the mid-tier model the v3 arm raises a false alarm on all six runs. A check that blocks a valid submission is no use in a gate. `run_gate.py` (in this directory) scores a suite `CATCH`, `MISS` or `FALSEALARM` against the `buggy.py` and `correct.py` beside it; invoke it as `python3 run_gate.py <suite.py>`. It resolves its own paths, so it runs from here. Keep the headline number pre-baked, do not generate suites live.

## Witness footnote

The state `analyse` prints, `accrual=-1, equity_delta=0`, does not satisfy the bracketing axioms, so it is not reachable in the code. The break is still there, and the code-reachable witness is `accrual=1, equity_delta=0`, since `1//2 + 1//2 = 0`. On stage, quote the reachable witness or stay at "analyse proves the action can break the identity". If someone spots the unreachable one, you have the answer ready.
