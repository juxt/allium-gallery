# Demo 14 — the checker catches where a new feature collides with a dependency's obligation

This is the honest version of the library-spec story, and the one that matters. It is **not** about hiding
requirements from the model. The API's contract is fully published; both a plain agent and an
Allium-grounded one have all of it. The question is the one that actually bites in practice: as you build
something non-trivial against a third-party API, your own features start to *interact* with that API's
obligations in ways you did not foresee, and holding every obligation in your head while you add a feature
is where even a capable engineer slips. This demo shows the checker catching exactly that, at design time,
on a lightweight artefact, before any code exists.

## The setup

`csd_contract.allium` is the settlement venue's published library spec, six obligations a consumer must
uphold (matching, DvP, cut-off, restricted-security, partial-flag, ISIN validity). `consumer_v1.allium` is
a consumer that satisfies all six:

```
$ allium analyse consumer_v1.allium
SafeConsumer SATISFIES contract `csd/SettlementVenue`.
```

## The feature that collides

Now add a feature: **securities lending**. When your book is short, borrow the security and deliver it, so
the trade still settles. Reasonable, common, and nothing in it *looks* like it touches the restriction
rule. But a borrowed security may be under a lock-up, so a borrow-and-deliver path can deliver a
**restricted** security the venue forbids before release. That is the interaction: your lending feature
against the venue's `not_restricted` obligation. `consumer_v2_bug.allium` adds the feature the way an
engineer focused on covering the short would, and the checker catches it the moment it is written:

```
$ allium analyse consumer_v2_bug.allium
LendingConsumer does NOT satisfy contract `csd/SettlementVenue`:
action `borrow_and_deliver` does not preserve expectation `not_restricted`.
```

It names the new action and the obligation it collides with. You did not have to remember the restriction
rule while adding lending; the check remembered it for you.

## It catches every collision, not just the first

Add the restriction guard to the borrow path but forget that a short which borrows must still flag
partial, and the checker catches *that* collision too:

```
action `borrow_and_deliver` does not preserve expectation `partial_ready`.
```

Only when the new action honours every obligation does the consumer satisfy the contract again
(`consumer_v2_fixed.allium`). That is the design-time loop: each feature you add is checked against the
whole of the dependency's contract, and every place the two interact and you fell short is surfaced by
name, deterministically, one after another.

## Why this is the honest claim

- **No secret requirements.** Both a plain agent and the Allium one have the full contract. This is not
  about the model not knowing a rule.
- **The value is the continuous check, not the knowledge.** A plain agent, holding the contract and its new
  feature in its head, can miss that the two interact. The Allium agent's `analyse` says so at the moment
  it writes the action, and keeps saying so until every interaction is handled.
- **It is exactly the mechanism behind our one clean prior result.** The same-turn hook moved
  promise-preservation from 0 of 4 to 4 of 4 by confronting a model when a change weakened a promise. This
  is that, pointed across the boundary to a dependency's contract.

Run `./check.sh` to see all three verdicts.

## Files

```
csd_contract.allium      the venue's published library spec (six obligations)
consumer_v1.allium       base consumer            -> SATISFIES
consumer_v2_bug.allium   + securities lending     -> REFUSED (borrow_and_deliver vs not_restricted)
consumer_v2_fixed.allium + lending, done right    -> SATISFIES (every obligation preserved on the new path)
check.sh                 show the three verdicts
```

Needs a v4-capable `allium` with behavioural cross-module checking (the current `v4` build). Set
`ALLIUM=/path` if it is not on your PATH.
