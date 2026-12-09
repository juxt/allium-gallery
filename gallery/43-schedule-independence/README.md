# 43 — schedule-independence (does order matter? proved, not assumed)

`allium analyse` decides, for every pair of actions, whether **a-then-b reaches the same state as b-then-a** from
any common state where both are enabled, and folds the result into its coordination analysis. If every pair
commutes it emits a `schedule-independent` advisory: by Newman's lemma (local confluence + termination ⇒ global
confluence), any interleaving of the same multiset of operations converges to one state. That is the property a
replicated, reordered, or parallelised system needs — the design-time licence to stop caring about order. An
order-dependent pair is reported with a diverging witness.

This is the semantic counterpart to the frame-based conflict check (gallery 39). Disjoint footprints are a
*sufficient* structural reason to commute; this decides the *semantic* question, so it recognises
commuting-but-overlapping actions the structural test would flag. Nothing here is hand-written; the verdicts are
the Z3-backed binary's.

## Increments commute; overwrite-vs-increment does not

```
allium analyse convergent.allium
  [schedule-independent] every action pair in `Tally` commutes; any interleaving converges

allium analyse order-dependent.allium
  [order-dependent] `bump` then `promote` and `promote` then `bump` can reach different states (tier: 5 (a;b) vs 6 (b;a))
```

In `convergent.allium` every action increments a shared total, and addition commutes, so the tool proves
schedule-independence even though the actions all write the *same* cell (overlapping footprints). A purely
structural conflict check cannot conclude this; the semantic check can.

In `order-dependent.allium`, `bump` increments the tier and `promote` sets it to 5. These do not commute, and the
witness shows exactly why: run `bump` then `promote` and the bump is lost (tier 5); run `promote` then `bump` and
it survives (tier 6). Order is observable, so this component cannot be replicated or reordered freely — you must
coordinate, or redesign `promote` to commute.

## Where it sits

Together with the design-time consistency work this completes a lattice of order questions on one spec: gallery 39
(which actions structurally conflict), 40 (does a conflict break an invariant — invariant-confluence), and 43
(does order matter at all — state-convergence). These are orthogonal, not a ladder: gallery 40's `OverdraftPool`
is schedule-independent (order never matters) yet still needs coordination for `within_limit`, because two draws
race on the same aggregate through their guards, not through ordering. Convergence of state and preservation of an
invariant are different questions, and `analyse` answers both.

Boundary: the check assumes both actions are enabled at the common pre-state and compares the resulting states;
it certifies effect-commutativity. Termination (the other half of Newman's lemma) is assumed, not proved here.
