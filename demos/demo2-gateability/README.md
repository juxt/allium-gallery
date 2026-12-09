# Demo 2 — the checker sees structure, not comments

Part 2, encoding. Talk line: "You cannot put a paragraph in CI. You can put an invariant in CI."

One rule, written three ways. A $5 operating reserve must always remain, so a $15 charge is only allowed at a balance of $20 or more, never at $15. The three files read the same to a person. They do not read the same to the checker.

- `v3-guidance.allium` puts the rule in an `@guidance` prose comment.
- `v3-structured.allium` and `v4-structured.allium` write it as a `requires` guard and an `invariant`.

## Run

Show the three forms, then check the structured one.

```
cat v3-guidance.allium v4-structured.allium
allium analyse v4-structured.allium
```

No `can break` line. The guard `requires balance >= 20` keeps the balance at or above $5 after any charge.

Now weaken the guard from 20 to 10 and re-run, in a scratch copy so the repo stays clean.

```
sed 's/balance >= 20/balance >= 10/' v4-structured.allium > /tmp/reserve-broken.allium
allium analyse /tmp/reserve-broken.allium
```

```
action `charge` in `Account` can break arithmetic invariant `reserve`:
from a state satisfying it (e.g. balance=15, balance'=0), the action reaches
a state that violates it. To fix, guard it: `requires balance - 15 >= 5`.
```

At $15 the charge lands the account at zero, below the $5 reserve. `analyse` gives you the state and the guard. Same output every run.

Then point at the prose form:

```
grep -nE "requires|invariant" v3-guidance.allium   # nothing, the rule is a comment
```

The reserve rule is there and a model follows it, but there is no `requires` and no `invariant` for `analyse` to reason about. A rule left in a comment cannot be checked. That is why v4 dropped the guidance escape hatch.

## Why this is useful

The form of the spec does not change the code a model writes. What it changes is whether the rule can be checked. The share of runs that correctly reject the illegal $15 to $20 band, from `RESULT.md` in the source task:

| arm | opus | sonnet |
|---|---|---|
| no-spec | 33 | 0 |
| v3 @guidance (prose) | 100 | 100 |
| v3 structured | 100 | 100 |
| v4 structured | 100 | 100 |

A model reads clean guidance and implements the rule every time. Only no-spec fails, which confirms the rule cannot be inferred from the brief. So spec form is neutral for the code. Structure is what lets you check it.
