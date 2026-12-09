# Demo 3 — a fixed verdict at design time

Part 2, encoding. Talk line: "The model gives you an opinion, this time. The checker gives you a named verdict, every time, one you can sign."

A clean base spec, an edit that breaks it, caught before any code is written, over every value rather than a sample.

- `base.v4.allium`: `accrue` raises assets and equity together, so the sheet balances.
- `edited.v4.allium`: `accrue` raises them unequally, which is the two-half-entries defect.

## Run

```
cat base.v4.allium
cat edited.v4.allium
allium analyse base.v4.allium      # clean
allium analyse edited.v4.allium    # flagged
```

The base is silent apart from the two advisory lines. The edit flags:

```
action `accrue` in `BalanceSheet` can break arithmetic invariant `balanced`:
from a state satisfying it (e.g. assets=-1, assets'=1, equity=-1), the action
reaches a state that violates it.
```

Narrate it as a change that breaks an invariant already in place, proved over every amount.

Do not read out the suggested guard here. For this abstract pair it is `requires assets + 2 = liabilities + equity + 1`, correct algebra but domain nonsense. The point is that the edit breaks the identity. Save the "analyse hands you the right guard" beat for demo 4, where the guard means something.

## Why this is useful

The verdict is named and identical every run, so you can put it in CI and sign off against it. A model review gives an opinion that changes run to run. This is a proof over all values that does not.
