# 44 — capital markets (a second-domain check of the consistency & coordination work)

Everything in galleries 38–43 was built on bank accounts. The honest question is whether that machinery is
general or whether it was quietly shaped to overdrafts. This entry points the whole pipeline at a different
domain, a central counterparty margining clearing members, and reports what carried over and what did not.
Nothing is hand-written; it is what the v4 binary says.

`margin.allium` gives each `Member` an `exposure` margined against its posted `collateral`, and caps the house's
total `house_exposure` across all members. Per-member margining is independent; the house cap is a shared
aggregate, the same structural shape as the shared overdraft in gallery 40, in CCP vocabulary.

## What carried over, unchanged

```
allium analyse margin.allium
  [coordination-required] concurrent `trade` ∥ `trade` can break invariant `within_house` (each preserves it alone)
  [schedule-independent]  every action pair in `MarginBook` commutes; any interleaving converges

allium monitor margin.allium lost-update.json      --model serializable
  -> VIOLATION: NotConserved   (exposure(M1): expected 200, observed 100)
allium monitor margin.allium house-lost-update.json --model serializable
  -> VIOLATION: NotConserved   (house_exposure: expected 200, observed 100)
```

The coordination verdict is exactly right, and it needed no new tooling: `within_house` needs coordination
because two members trading concurrently both raise the shared house exposure, while `margined` is per-member and
independent. The book is schedule-independent (trades are additive), and spec-relative conservation catches a lost
update both on a member's own exposure and on the shared `house_exposure` — a single `trade` moves both counters,
and both are tracked. The shared-aggregate pattern recurs across domains, so the analysis recurs with it.

## What it caught in the writing

Drafting this spec, `analyse` flagged `arithmetic-unsafe: post_collateral can break margined`. It was right:
`post_collateral` had no `amount >= 0` guard, so a negative posting could drop collateral below exposure. The fix
is the `requires amount >= 0` now in the spec. A design-time check earning its place on a spec it had never seen.

## The gap it exposed, and closed

This check first surfaced a real limitation: spec-relative conservation tracked only a *single per-entity* counter
per action, so the nullary shared `house_exposure`, and the fact that one `trade` moves two counters at once, fell
outside it. That is now fixed. Conservation follows *every* counter an action mutates, per-entity and nullary
alike, and reports keys in a stable order. The `house-lost-update.json` case above, a lost update on the shared
house counter, is caught for the same reason the per-member one is. Underneath, `old(house)` on a nullary
observable is now recognised too (it was invisible before, because the check keyed `old` reads through the
application head, which a bare name does not have) — a latent blind spot the second-domain exercise flushed out.
