# A Fineract spec, monitored live, broken by a database config change

This demo distils a behavioural specification from real Apache Fineract code, shows it holding against a
running system's execution traces, then changes one PostgreSQL setting and shows the same spec catching
the system silently losing money under concurrent load.

Three moves:

1. **A spec distilled from real Fineract.** Five invariants for a savings account's running-balance
   ledger, distilled from `SavingsAccount.recalculateDailyBalances` and the balance-floor guard.
2. **It holds on a correctly configured system.** Real Postgres, real concurrent transactions, the
   monitor passes.
3. **One database setting breaks it.** Weaken the transaction isolation level and rerun: concurrent
   transactions lose updates, and the monitor catches the ledger no longer reconciling.

## What is real, and what is not

- `source/SavingsAccount.java` is the genuine Fineract source we distilled from (`github.com/apache/fineract`).
- `spec/savings.allium` was distilled from it, with each invariant tied to a line in that file.
- The live demo runs a **faithful reproduction** of the savings read-check-write posting logic (read
  balance, check the floor, write the new balance, record the running balance) under real concurrency
  against a real PostgreSQL database. It is not the full Fineract application. The monitor is
  platform-agnostic: it reads execution traces, so against the real system you would feed it the ledger
  Fineract already records and run the identical check.

## Prerequisites

- A v4-capable `allium` (`allium --version` lists language version 4). If not on your PATH,
  `export ALLIUM=/path/to/allium`.
- A running Docker runtime (OrbStack is fine) and Python 3. The scripts handle the container and venv.

## Move 1 — the distilled spec

```sh
less source/SavingsAccount.java     # the real Fineract source
less spec/savings.allium            # the spec distilled from it (5 invariants, each cites a code line)
allium analyse spec/savings.allium  # the checker verifies them
```

`analyse` reports all five invariants checked in the linear-arithmetic tier, jointly satisfiable. They
are: each posting moves the recorded balance by exactly the posted amount; the independent cumulative
total rolls forward; the recorded running balance reconciles to opening plus cumulative (the headline);
the balance never breaches its floor; and the closing balance reconciles to the total posted.

## Moves 2 and 3 — the spec against a live system, before and after a config change

```sh
./start-demo.sh          # Postgres via Docker, a Python venv, a v4 allium

./run.sh correct         # isolation = serializable: the workload runs, the monitor PASSES
cat demo/traces/correct.trace     # this is exactly what the monitor read

./run.sh broken          # isolation = read committed: rerun; the monitor now FAILS
cat demo/traces/broken.trace      # the ledger no longer reconciles

./stop-demo.sh           # tear everything down
```

`run.sh` changes exactly one thing between the two runs, a database setting:

```
ALTER DATABASE bank SET default_transaction_isolation = 'serializable';   # correct
ALTER DATABASE bank SET default_transaction_isolation = 'read committed'; # broken
```

The application code is identical in both. Under `serializable` the standard retry-on-conflict keeps
the ledger correct and all five invariants hold. Under `read committed`, concurrent postings read stale
balances and overwrite one another, so the recorded running balance stops reconciling to opening plus
cumulative, and the monitor flags the first corrupted row with a witness, for example
`[p=p1] running_balance(p) = opening_balance(p) + cumulative_posted(p) (990 vs 1000)`.

Note which invariants fire. `reconciles` and `per_row_move` catch it; `total_reconciles`, the
whole-ledger closing check, can still pass, because lost updates sometimes net back to the right total
at the end while corrupting the balance in between. That is the point of monitoring every state, not
just the final one: a closing-balance reconciliation would have missed it.

## Why this matters

No code review finds this. The application code is correct and unchanged across both runs; the fault is
purely in the database configuration, and it only appears under concurrent load. Only a monitor watching
the running system's ledger catches it. One database setting is the whole difference between a
reconciling account and a silently corrupt one, and a small distilled spec, checked against the live
system, is what makes that visible.

## Honest scope

This shows a configuration-induced consistency break caught by monitoring, on a faithful reproduction of
Fineract's savings posting logic. It is not a claim that shipped Fineract loses money; Fineract runs its
account writes correctly under a sound configuration. What the demo proves is precise: a spec distilled
from real Fineract, monitored against a running system, holds under a correct database config and
catches lost updates the moment the config is weakened, and the account writes only stay correct because
of a database setting that is easy to get wrong.

## Files

```
source/SavingsAccount.java   the real Fineract source the spec was distilled from
spec/savings.allium          the distilled spec: 5 invariants, each citing a code line
start-demo.sh                bring up Postgres + venv + resolve a v4 allium
run.sh correct | broken      set the DB isolation level, run the workload, monitor the ledger
stop-demo.sh                 tear it down (add --clean to remove the venv)
demo/savings_ledger.py       faithful savings posting logic + real concurrency + trace capture
demo/traces/*.trace          the captured ledgers the monitor reads (written by run.sh)
```
