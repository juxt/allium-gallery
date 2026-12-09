# Demo 15 — the checker catches a new feature that unbalances the books, before it ships

The most accessible version of the library-spec story, on the oldest correctness rule in banking:
**every transaction must balance.** Money debited from one account has to be credited to another, so no
transaction ever creates or destroys money. It is the conservation law every engineer recognises the
moment they see it, and it is the classic way a payments feature goes wrong: you post one leg and forget
the other.

Like demo 14, this is not about hidden requirements. The ledger's contract is published; a plain engineer
and an Allium-grounded one both have it. The point is that as you add features on top of a dependency, a
new one can quietly break an obligation you were not thinking about, and the design-time check catches it
the moment you write it.

## The setup

`ledger_contract.allium` is the ledger service's published library spec. One obligation, the whole of
double-entry:

```
contract Ledger
  entity Transaction
  observable state debits(Transaction) : Money
  observable state credits(Transaction) : Money
  expects balanced means debits(t) = credits(t)
end
```

`consumer_v1.allium` is a posting service that satisfies it. Its `transfer` records equal debit and
credit, so the books balance by construction:

```
$ allium analyse consumer_v1.allium
PostingService SATISFIES contract `ledger/Ledger`.
```

## The feature that unbalances

Now add a feature: **charge a fee.** The natural way to write it is to debit the customer's account for
the fee amount and move on. But a fee has two legs, like everything in a ledger: the customer is debited
*and* the bank's fee-income account is credited. Forget the credit and the transaction no longer balances,
money leaves an account and lands nowhere. `consumer_v2_bug.allium` adds the feature that way, and the
checker refuses it at design time:

```
$ allium analyse consumer_v2_bug.allium
FeeService does NOT satisfy contract `ledger/Ledger`:
action `charge_fee` does not preserve expectation `balanced`, it can reach a state that
violates it. Obligation: `debits(t) = credits(t)`.
```

It names the new action, the obligation it breaks, and the exact rule it broke. You did not have to hold
double-entry in your head while writing the fee path; the check held it for you. This is the bug that in
production is a slow leak: books that do not reconcile, an off-by-a-fee discrepancy that a controller finds
weeks later, not a crash.

## The fix

Record both legs, debit the customer and credit fee-income for the same amount, and the transaction
balances again (`consumer_v2_fixed.allium`):

```
$ allium analyse consumer_v2_fixed.allium
FeeServiceFixed SATISFIES contract `ledger/Ledger`.
```

That is the design-time loop: each feature you add is checked against the whole of the dependency's
contract, and any place the new one violates an obligation is surfaced by name, deterministically, before
a line of production code exists.

## Why this is the honest claim

- **No hidden requirements.** Both engineers have the full contract. This is not about the model not
  knowing that ledgers balance.
- **The value is the continuous check, not the knowledge.** An engineer who knows double-entry perfectly
  can still ship a fee path that posts one leg, single-path tests stay green because one transaction in
  isolation looks fine. `analyse` says the obligation is broken the moment the action is written, and keeps
  saying so until it is fixed.
- **It is the same mechanism as our clean prior result.** The same-turn hook moved promise-preservation
  from 0 of 4 to 4 of 4 by confronting a change that weakened a promise. This is that, pointed across the
  boundary to a dependency's contract.

Run `./check.sh` to see all three verdicts.

## Files

```
ledger_contract.allium   the ledger's published library spec (transactions must balance)
consumer_v1.allium       a posting service                  -> SATISFIES
consumer_v2_bug.allium   + a fee that posts one leg          -> REFUSED (charge_fee vs balanced)
consumer_v2_fixed.allium + a fee that posts both legs        -> SATISFIES
check.sh                 show the three verdicts
```

Needs a v4-capable `allium` with behavioural cross-module checking (the current `v4` build). Set
`ALLIUM=/path` if it is not on your PATH.
