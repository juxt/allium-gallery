# 41 — prove at design time, monitor at runtime (one spec, one obligation set)

The mission in a single artifact: **one** spec, proved before deployment and checked during it. `allium analyse`
proves *which invariants concurrency can break* — the coordination obligations, as `coordination-required`
advisories. `allium monitor` then checks a real execution against exactly those. The design-time obligations and
the runtime verdict are two readings of the same statement, and they agree.

Nothing here is hand-written. Every line below is what the Z3-backed binary says today.

## Design time: what must be coordinated

```
allium analyse overdraft.allium
  ->  [coordination-required] concurrent `draw` ∥ `draw` can break invariant `within_limit`
```

`within_limit` (the parent's shared overdraft headroom) needs coordination: two draws on sibling accounts each
respect the limit alone but the merge can breach it. `solvent` (each account's own balance) draws no such
advisory, so it is safe to run coordination-free. So the obligation is: at runtime, watch `within_limit`; you
need not police `solvent`.

## Runtime: a real execution, checked against the plan

An uncoordinated execution, two draws that both cleared against headroom 4 of 5, so the parent's `drawn` ends at
6 while `limit` is 5. Balances stay non-negative throughout.

```
allium monitor overdraft.allium uncoordinated.trace
  ->  ok = false   violations = [within_limit at p=P1]

allium monitor overdraft.allium coordinated.trace
  ->  ok = true    violations = []
```

The runtime verdict lands on `within_limit`, and only `within_limit` — `solvent` holds exactly as the design-time
plan promised it would. The coordinated trace, where the second draw waited, is clean. Design-time prediction and
runtime observation are the same statement about the same invariant, once as a proof and once as an observation.

## Why this is one language, not two tools

The invariant `drawn(p) <= limit(p)` is written once. `analyse` reasons about it symbolically over all
executions; `monitor` evaluates it concretely over one. Neither restates the rule. That is the point of a
behavioural spec language with two modalities over one denotation: the thing you prove is the thing you watch.

Boundary, stated honestly. The runtime monitor evaluates **per-entity** relational arithmetic
(`drawn(p) <= limit(p)`, `balance(a) >= 0`). Genuine cross-record aggregates (a `sum` over all periods, say) are
the schedule engine's job (`allium monitor --format schedule`), not this per-entity path, which skips them rather
than mis-evaluating them.
