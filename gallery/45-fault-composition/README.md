# 45 — the composition-site fault, on today's engine

The fault-architecture design pass (DECISIONS 2026-09-27) ratified a composition site whose headline promise was
"mostly assembly of parts we already built, over one new primitive." The load-bearing half of that claim is that
*fault interaction*, the outage that happens only when two failure-domain events coincide, needs **no new solver**:
it reduces to the invariant-confluence check already shipped in gallery 40. This example is that claim, run.

`in_sync` is a shared redundancy margin (in-sync replicas); `min_isr` is the floor an acked write needs. Two
failure-domain events each draw the margin down by one: `lose_az` (an availability zone goes, taking one broker)
and `upgrade` (a broker pulled out for a rolling deploy). Each is guarded so that alone it keeps the margin at or
above the floor. The question is what their concurrence does.

```
allium analyse replication-margin.allium
  [coordination-required] concurrent `lose_az` ∥ `upgrade` can break invariant `margin` (each preserves it alone)
  [coordination-required] concurrent `lose_az` ∥ `lose_az` ...
  [coordination-required] concurrent `upgrade` ∥ `upgrade` ...
  [schedule-independent]  every action pair commutes; any interleaving converges
```

The first line is the incident every operator has lived: an availability-zone loss *during a deploy*, where the
deploy had quietly spent the redundancy that would otherwise have absorbed the zone loss. Each event alone is
fine; together they cross the floor. The tool raised it from a five-line component, and it did so through the
exact check that decides the shared overdraft in gallery 40, because `in_sync >= min_isr` is `house_exposure <=
house_limit` wearing a different hat. `min_isr` is `within_house`.

The last line is worth pausing on, because it looks like a contradiction and is not. The component is
**schedule-independent**, the two decrements commute, so order genuinely does not matter, and yet coordination is
still required. Convergence of state and preservation of an invariant are different questions (gallery 43): the
events reach the same margin in either order, and that margin is still below the floor. A system can be perfectly
order-insensitive and still need coordination, and conflating the two is how the outage gets missed.

## Why this example matters to the design

It is the empirical proof of the ratified reduction. The composition site's overlapping-domain faults, the ones
we worried would explode combinatorially, are concurrent draws on a shared safety margin, and concurrent draws on
a shared aggregate are precisely what the confluence engine was built to decide. No fault-interaction solver was
written for this; the same `analyse` that checks a bank overdraft checks a replication margin.

## A modelling shortcut to be honest about

`lose_az` is written here as an `action` with a guard, but losing a zone is not an action, it is a PERTURBATION,
done to the system by the outside world, and `upgrade` is an OPERATION driven by the release pipeline. Neither is
a core action, and neither should really carry a `requires` (the world does not consult your precondition before a
zone fails). This spec dresses them as guarded actions only to reuse the confluence-on-actions engine; the
arithmetic is identical, so the result stands, but the category is a shortcut. The guard is really the ENVELOPE
condition ("at most one loss at a time is tolerated"), not a precondition. The correct ontology already lives in
the failure-domain engine core (`allium-v4/src/composition.rs`), which takes domains as footprints and a
co-occurrence budget with NO guards. See `frontier/action-vs-perturbation.md`. What the composition
site still needs beyond today is narrow and known: the failure-domain model to *derive* these decrements from a
declared deployment rather than hand-writing them as actions, and the window (D21) to say "throughout the deploy."
Everything between the declared deployment and this verdict is already here.
