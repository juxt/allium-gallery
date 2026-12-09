# demo20 — the account-number counter race, proved at design time

**The story.** Bank of Z allocates each new account number by a read-increment-write of a DB2 `CONTROL`
row, wrapped in an `EXEC CICS ENQ`/`DEQ` lock held across the write (the code calls it a "Named Counter",
but it is a hand-rolled counter plus an application lock). Drop that lock, or let a modernisation replace it
with a non-atomic read-then-write, and two concurrent account creations read the same number and both commit
it: **two accounts, one number — a duplicate key.** This demo proves, at design time, that the atomic
(locked) version cannot do that and that the racy version can — and names the action at fault.

## What the demo shows — `analyse`, no traces

Three specs, same relational model, differing only in atomicity:

| spec | the allocation | `analyse` verdict |
|------|----------------|-------------------|
| `allocate-atomic` | reserve the number **and** mark it used in one step (ENQ held) | **`prevent duplicate` PROVED** — discharged inductively, base case + inductive step |
| `allocate-racy` | `reserve` reads an unused number, `commit` marks it used later | **`prevent duplicate` REFUTED** — `assigned_is_used` is not inductive, action `reserve` breaks it (with a counterexample) |
| `allocate-twophase` | split kept, but `reserve` now **claims** the ticket atomically and is guarded on the claim; `commit` still marks `used` later | **`prevent duplicate` PROVED** — but it takes an extra relation, an extra guard and an extra init clause to say what `atomic` says in one `ensures` |

### Why you can't fix the race by tightening `reserve`'s guard

The tempting move on `allocate-racy` is to strengthen `reserve`'s `requires` (say to `(not assigned(a, t)) and
(not reserved(a))`). It changes nothing. A `requires` only filters which pre-states an action fires from; the
invariant breaks in the `ensures`, where `reserve` sets `assigned(a, t)` but never the marker the invariant
demands. Worse, under `assigned_is_used` the swap is strictly *weaker* (`not used(t)` already implies `not
assigned(a, t)`), so it widens the hole. Uniqueness has to be enforced **at `reserve`**, because `reserve` is
where `assigned` is set. `allocate-twophase` shows the minimal honest repair: give `reserve` its own claim
marker and guard it — correct, but clunky, and it only earns its keep if `commit` does work `reserve` can't.

Run it:

```
./check.sh        # analyse both specs; read the prevent-proved / prevent-refuted line
```

This is the same check-then-act race as demo1's overdraft, but **two-entity** (no two allocations share a
number) rather than single-entity. `analyse` proves/refutes it by reasoning over the transition relation —
no trace, no mainframe — and the refutation points straight at the offending action, which is the guard a
rewrite must keep.

## The modelling point (why this works where the first attempt didn't)

The number is modelled as an **abstract `Ticket` sort with a `used` relation**, not as a `Number`. That keeps
uniqueness in the **EPR / relational fragment**, where the checker proves two-entity properties (the same
fragment as the consensus `single_vote` invariant in the gallery). Model the same counter with an integer key
and `analyse` instead reports `unchecked-relational` and defers to `monitor` — because a two-entity property
over a *numeric* key needs both the relational and the arithmetic tiers at once, which don't yet combine (the
mixed-reasoning seam). The lesson for anyone specifying real code: **model identifiers as abstract ordered
sorts, not integers,** to stay in the fragment the checker can discharge — the standard Ivy/mypyvy technique.

## Where this is in the real code (verified)

`source/evidence.cbl` carries the actual lines from `CREACC.cbl`: the `ENQ` on the per-sort-code counter name,
the `SELECT … ADD 1 … UPDATE` of the `CONTROL` row inside the lock, and the `DEQ` only after the `ACCOUNT` and
`PROCTRAN` rows are written (so the lock is held across the whole read-increment-write).

## Honest scope

This proves **uniqueness** — the load-bearing safety property (no two accounts share a number), which a Java
port reaching for a DB sequence or a non-atomic `SELECT max+1 … INSERT` silently breaks. It does **not** cover
the *gap-free / monotonic per-branch* numbering (F3 finding #2): that one is genuinely two-entity **and**
numeric, so it sits on the mixed-reasoning seam and would need a `monitor`, not this proof. The lock is
modelled as the atomicity of the `allocate` action (as demo1 models CICS concurrency as two-step actions),
an abstraction of the real ENQ + DB2 row, faithful to the race structure, not the DB2 mechanics.
