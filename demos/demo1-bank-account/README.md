# Demo 1 — bank account "no overdrafts": TLA+ and Allium, side by side

The canonical TLA+ 101 example (Hillel Wayne, learntla.com), and the same bug and fix in Allium.
Talk line: "Here is a bug TLA+ has caught for twenty years. Allium catches the same one, and hands
you the fix."

A safety invariant, `balance >= 0`, broken by an unguarded withdrawal, then fixed. TLC finds it by
exploring the state space; Allium finds it by reasoning over the transition relation. Same verdict.

## The bug

Two withdrawals each **check** the balance, then in a **separate step subtract** it. On a small
balance both can pass their check and both subtract, driving the balance below zero. The fix is to
make the check and the subtraction one atomic step.

## Files

| file | what it is |
|---|---|
| `Bank.tla` / `Bank.cfg` | TLA+ (PlusCal): non-atomic check-then-withdraw. TLC finds the overdraft. |
| `BankFixed.tla` / `BankFixed.cfg` | TLA+: one atomic `CheckAndWithdraw`. TLC finds nothing. |
| `buggy.v4.allium` | Allium, minimal: an unguarded `withdraw` action. `analyse` flags it. |
| `fixed.v4.allium` | Allium, minimal: `withdraw` guarded by `requires balance >= 10`. Clean. |
| `actors_buggy.v4.allium` | Allium, faithful: a `Withdrawal` lifecycle over one `Account`, a two-step `check` then `withdraw`. `analyse` flags the stale check. |
| `actors_fixed.v4.allium` | Allium, faithful: one atomic `check_and_withdraw`. Clean. |
| `tla2tools.jar` | TLC and the PlusCal translator, so the TLA+ side runs with no install. |

## Run — Allium

Fast and deterministic; run these live.

```
cat buggy.v4.allium
allium analyse buggy.v4.allium      # exit 1 — the invariant can be broken
allium analyse fixed.v4.allium      # exit 0 — the guard preserves it
```

The buggy spec reports (the coverage and "state an objective" advisory lines are info, ignore them):

```
action `withdraw` in `Account` can break arithmetic invariant `no_overdraft`:
from a state satisfying it (e.g. balance=5, balance'=-5), the action reaches a
state that violates it. To fix, guard it: `requires balance - 10 >= 0`.
```

To pull just that line out of the JSON:

```
allium analyse buggy.v4.allium | python3 -c "import sys,json;[print(d['message']) for d in json.load(sys.stdin)['diagnostics'] if 'can break' in d['message']]"
```

## Run — TLA+ (with TLC)

Needs Java (`java -version`; any 11+ is fine). Everything else is in `tla2tools.jar`. The `.tla`
files already contain the PlusCal translation, so you can skip straight to TLC.

```
# Buggy: TLC finds the overdraft and prints the interleaving that reaches it.
java -cp tla2tools.jar tlc2.TLC -config Bank.cfg Bank.tla

# Fixed: TLC explores every state and finds no violation.
java -cp tla2tools.jar tlc2.TLC -config BankFixed.cfg BankFixed.tla
```

`Bank.tla` gives:

```
Error: Invariant NoOverdraft is violated.
Error: The behavior up to this point is:
State 1:  /\ acc = 5    /\ amount = <<1, 5>>
State 2:  Check     ...  acc = 5
State 3:  Check     ...  acc = 5      \* both actors pass the check on balance 5
State 4:  Withdraw  ...  acc = 4
State 5:  Withdraw  ...  acc = -1     \* both subtract; overdraft
```

`BankFixed.tla` gives `Model checking completed. No error has been found.`

If you edit the PlusCal (the `(*--algorithm ... *)` block), re-translate first:

```
java -cp tla2tools.jar pcal.trans Bank.tla     # regenerates the TLA+ below the block
```

## A faithful rendering: many actors, a non-atomic withdrawal

The minimal specs above capture the invariant and the fix, but not what makes `Bank.tla` *the* TLA+ 101
example: the bug is a **non-atomic** withdrawal, **many of them racing** on **one shared account**. With
multi-entity checking, Allium can model all three.

The lifecycle lives on the `Withdrawal`, not the actor. A withdrawal is the thing that happens once, check
then subtract then done; an actor is free to make as many withdrawals, against as many accounts, as it
likes, each its own `Withdrawal` entity. (Bank.tla conflates the two, its `process actor` carries the `pc`,
which is exactly why its actors are single-shot. Putting the lifecycle on the transaction is the more
honest model, and multi-entity checking is what makes it possible.) `pc(Withdrawal)` maps straight onto the
PlusCal `pc`:

```
observable state pc(Withdrawal) :
  { initial fresh | checked | terminal done }   -- the PlusCal `pc`, with start and end marked inline

action check(w : Withdrawal, acc : Account)       -- the `Check` label: confirm the balance covers it,
  requires pc(w) = fresh and amount(w) <= balance(acc)   -- and advance to the withdraw step
  ensures pc(w) = checked

action withdraw(w : Withdrawal, acc : Account)     -- the `Withdraw` label: a SEPARATE step that
  requires pc(w) = checked                          -- trusts the earlier check and subtracts
  ensures pc(w) = done and balance(acc) = old(balance(acc)) - amount(w)
```

Each withdrawal runs once, `fresh → checked → done`. Marking `initial` and `terminal` right in the enum is
shorthand for a separate `init means pc(w) = fresh` and `terminal pc(w) = done`, and they are the direct
analogues of the PlusCal `Init` and `Terminating`.

The flaw is the same one TLA+ finds: `withdraw` trusts a check that another withdrawal may have
invalidated. `analyse` reports it:

```
$ allium analyse actors_buggy.v4.allium      # exit 1
action `withdraw` in `Bank` can break arithmetic invariant `no_overdraft`:
from a state satisfying it (e.g. amount=2, balance=1, balance'=-1), the action
reaches a state that violates it.
```

`actors_fixed.v4.allium` collapses the two steps into one atomic action, exactly like BankFixed.tla's
single `CheckAndWithdraw` label, and it checks clean:

```
action check_and_withdraw(w : Withdrawal, acc : Account)   -- one step: the guard tests the current balance
  requires pc(w) = fresh and amount(w) <= balance(acc)      -- and the subtraction uses that same balance
  ensures pc(w) = done and balance(acc) = old(balance(acc)) - amount(w)

$ allium analyse actors_fixed.v4.allium      # exit 0
```

**Honest about the witness.** TLA+ finds the bug by exploring a concrete interleaving: two withdrawals both
`Check` on balance 5, then both `Withdraw` to -1. Allium does not explore interleavings. It sees the same
flaw structurally: because `check` and `withdraw` are separate steps, there is a reachable state where a
withdrawal is `checked` but the account has since dropped below its `amount`, and `withdraw` from there
breaks the invariant. Separate the check from the subtraction and the invariant can break; make them atomic and it
holds, the same lesson, reached by reasoning over the transition relation rather than by enumerating
schedules.

## The correspondence

| | TLA+ / TLC | Allium / analyse |
|---|---|---|
| the machine | PlusCal process + `acc` | `component` + `observable state balance` |
| the safety property | `NoOverdraft == acc >= 0` | `invariant no_overdraft means balance >= 0` |
| the bug | non-atomic `Check` / `Withdraw` (two labels) | unguarded `withdraw` action |
| the finding | error trace to `acc = -1` | "withdraw can break no_overdraft (e.g. balance=5)" |
| the fix | one atomic `CheckAndWithdraw` label | `requires balance >= 10` on the action |
| after the fix | no counterexample | invariant checked, exit 0 |

## What to say about the differences

1. **Trace vs transition.** TLC finds a concrete *interleaving* by exploring reachable states at a
   fixed size (here two actors). Allium reasons over the *transition relation* directly, no fixed size,
   and gives a counterexample *state pair* (`balance=5, balance'=-5`) rather than a path. Same bug,
   different witness.
2. **The fix is handed to you.** Allium names the guard to add (`requires balance - 10 >= 0`); TLC
   reports the violation and leaves the fix to you.
3. **Allium also flags missing liveness.** On the fixed spec Allium adds an advisory: the component
   says what must *not* happen but not what it must *achieve*. TLA+ checks only the invariant you wrote.

The numbers differ between the two renderings (TLA+ starts at `acc = 5` with a chosen amount; Allium
starts at `balance = 100` and withdraws a fixed 10). The bug and the fix are identical; only the
concrete witness values change.
