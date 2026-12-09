# Demo 12 — a library spec catches an impedance mismatch with an external API

You consume a payments API another team owns. You can call it, and you write integration tests against
it. What you cannot easily know is a subtle property of its internals: **it deduplicates on the
idempotency key alone.** Resubmit under a key it has already seen and it returns the *original* result
and silently ignores a changed amount, no error. Nothing in your own tests will teach you that, because
you test the behaviour you understand, and your mock of the gateway encodes your assumption, not theirs.

This demo shows the gateway's behaviour written down once, as an Allium **library spec**, and the
checker using it to catch a consumer whose change violates that obligation, at design time, without ever
running the gateway.

## The obligation, stated once

`payment_gateway.allium` is the contract the API team publishes. Alongside what it provides, it states
the obligation it places on you:

```
expects amount_stable_per_key means submitted(c) implies amount_matches_key(c)
```

In words: every charge you submit must carry an amount that matches the amount first pinned to its
idempotency key. Because the gateway dedups on the key alone, a changed amount under a seen key is not
applied and not rejected, it is silently dropped.

## The impedance mismatch

`consumer_bug.allium` is a `PaymentService` that `satisfies` the gateway contract. It even declares the
obligation as its own invariant, it believes it honours it. Then a plausible feature lands: "if the
customer edits their cart after a timeout, resubmit the charge with the updated amount." The engineer
assumes the gateway will apply the new amount, or reject it. Against this gateway it does neither: the
original amount stands and the customer is charged the wrong figure. The consumer's own tests pass,
because they run against the engineer's mental model of the gateway, not its real contract.

## The catch, at design time, without running the gateway

```
allium analyse consumer_ok.allium    # SATISFIES: its actions maintain amount_matches_key on every submit
allium analyse consumer_bug.allium   # does NOT satisfy: action `resubmit_with_new_amount` does not
                                     # preserve expectation `amount_stable_per_key` — named, refused, exit 1
```

`./check.sh` runs both. The correct consumer satisfies the contract; the buggy one is refused, naming
the exact action that breaks the obligation. The check is deterministic and needs nothing but the two
specs, no gateway, no network, no integration environment.

## Why this is the case that survives a capable model

On a system you build whole, a capable model already knows everything and its own tests are enough. Here
the load-bearing fact lives in a system you do not own and cannot fully test, and it is not obvious, you
would not write a test for it because you do not know it is there. That is exactly where a shared,
checkable specification of the other side earns its place: it transfers the obligation you lack the depth
to derive, and holds your code to it under change.

## The drift variant

The same mechanism guards against drift over time. If the gateway team tightens the contract in a new
version of `payment_gateway.allium`, re-running `analyse` tells you immediately whether your consumer
still satisfies it. And if your consumer drifts, a later change that quietly violates the obligation is
refused the moment it is made, not discovered in production.

## Files

```
payment_gateway.allium   the external API's published contract (the library spec you import)
consumer_ok.allium       a consumer whose actions honour the obligation — SATISFIES
consumer_bug.allium      a consumer whose new action violates it — REFUSED, action named
check.sh                 run analyse on both and show the verdicts
```

Needs a v4-capable `allium` with cross-module checking (the merged `v4` build). If it is not on your
PATH, set `ALLIUM=/path/to/allium`.
