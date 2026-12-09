# 40 — invariant-confluence (does concurrency actually break this invariant?)

`allium analyse` decides the semantic coordination-avoidance question (Bailis et al., VLDB 2015) as part of its
coordination analysis: given two concurrent instances of actions A and B, **each of which preserves invariant I
on its own**, can the *merge* of their effects violate I? If yes, it emits a `coordination-required` advisory. If
no, A ∥ B is safe to run coordination-free. This is the sharp end of gallery 39: 39 reports that two actions
*conflict*; 40 proves whether a conflict actually *breaks* a given invariant.

Nothing here is hand-written. The verdicts are whatever the Z3-backed binary says (`--features z3-solver`).

## Two accounts are not always independent

The interesting case: the *same* concurrent operation is safe for one invariant and unsafe for another.

```
allium analyse overdraft-coupled.allium
  [coordination-required] concurrent `draw` ∥ `draw` can break invariant `within_limit` … coupled by parent(a)=parent(a__b)
  [schedule-independent]  every action pair in `OverdraftPool` commutes; any interleaving converges
```

`within_limit` (the parent's shared headroom) draws a `coordination-required` advisory, while `solvent` (each
account's own balance) draws none — the same pair of draws, safe for one invariant and not the other. And note
the second line: the component is *schedule-independent* (order never matters, gallery 43) yet still needs
coordination, because the two draws race on the same aggregate through their guards, not through ordering.

The witness names the coupling: `parent(a)=parent(a__b)`. The two accounts are distinct, but the model that
breaches the limit is exactly the one where they share a parent. That clause only appears when a rigid `given`
function collapses the two "independent" instances onto one key, so it is the tool telling you *why* they are
not independent, not boilerplate.

Two sub-accounts of one parent share the parent's overdraft headroom, `drawn(parent(a))`. Two draws on
*different* accounts that share a parent both read the headroom and both consume it, so the merge can push the
parent past its limit even though each draw alone stayed inside it. Their own balances never touch each other,
so for `solvent` the very same pair of draws is safe. The tool tells you exactly which invariant forces you to
coordinate, and which does not.

## The parameter does not couple them — the shared aggregate does

A fair question about this spec: does `draw(a : Account)` taking an account argument make the accounts "linked"?
It does not. The coupling is entirely `drawn(parent(a))` — the parent's running total that every sibling draw
moves. The account parameter only ever reaches its *own* `balance(a)`, which is why `solvent` is confluent.

`overdraft-independent.allium` is the control that proves this. It is the same actions and the same
`within_limit` invariant, plus one axiom: each parent has at most one account. That forbids the *sharing* while
changing nothing else, and the verdict flips:

```
allium analyse overdraft-independent.allium
  (no coordination-required advisory — safe coordination-free)
```

Remove the ability for two accounts to land on the same parent, and the coordination requirement disappears.
So it was never the parameter; it was two accounts reaching the same `drawn(parent(a))`.

## What the check actually does, and its boundary

Per (A, B, I) where both actions write state I reads, over a common pre-state S0 satisfying I and the axioms,
with **both guards evaluated at S0** (both concurrently enabled):

- `preserves(A, I)` and `preserves(B, I)` — each action alone keeps I. If one already breaks I on its own, that
  is a preservation bug, not a coordination question, and it is reported as such rather than as a merge result.
- `merge` — apply the effects **sequentially** (each step's post becomes the next step's pre) and ask whether I
  can fail at the end. The sequential fold is what makes two read-modify-writes of a *shared* location compose
  (two `+1`s on `drawn(p)` land as `+2`, not last-write-wins `+1`) while disjoint-key writes stay independent.

A `coordination-required` advisory is emitted only when both singles preserve I and the merge can break it, so
the finding is genuinely about concurrency. A SAT model is a sound counterexample regardless of fragment; a
definite UNSAT from Z3 is a real proof; anything Z3 cannot decide within the fragment/timeout is reported
honestly as UNKNOWN, never as safe.

Boundary worth stating plainly. The *faithful in-fragment* way to say "the parent's limit constrains its
sub-accounts" is to materialise the aggregate as `drawn(parent(a))` and maintain it incrementally, which is what
these specs do. Writing the constraint directly as an unbounded aggregate — `sum a : Account :: balance(a) >=
-limit` — is outside the decidable fragment the checker uses, and would come back UNKNOWN rather than proved.
