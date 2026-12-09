# Fineract savings — one database setting silently loses money

**Capability: monitoring.** A spec watches a running system's ledger trace and flags the exact
row where an invariant breaks.

Fineract is an open-source core banking platform. A savings account keeps a running balance: each
posting reads the balance, checks the floor, writes the new balance, and records it against the
transaction. The posting code is correct and never changes in this demo. The only thing that
changes is one PostgreSQL setting, `default_transaction_isolation`. Under `serializable` the
database makes conflicting concurrent postings retry, and the ledger stays correct. Under `read
committed`, two concurrent postings can both read the same stale balance and write back over each
other, so one posting's effect is silently lost. The recorded running balance stops reconciling
to opening balance plus cumulative postings. No code review finds this, because the code is right;
the fault lives entirely in the database configuration and only appears under concurrent load.
Allium catches it by monitoring the ledger: the invariant `reconciles` fails on the first
corrupted row with a witness, `running_balance(p) = opening_balance(p) + cumulative_posted(p)
(990 vs 1000)`. The sharp point for a monitoring argument: the per-row invariant catches it while
the closing-total check can still pass, because lost updates sometimes net back to the right total
at the end while corrupting the balance in between. Watch every state, not just the last one.

```mermaid
graph TB
    OB["opening balance = 980"]
    OB --> RA["Posting A reads 980"]
    OB --> RB["Posting B reads 980<br/>read committed: B reads before A's write lands"]
    RA --> WA["Posting A writes 980 + 10 = 990"]
    RB --> WB["Posting B writes 980 + 10 = 990"]
    WA --> LOST["B overwrites A, so one +10 posting is lost"]
    WB --> LOST
    LOST --> OUT["recorded balance 990, but opening + cumulative = 1000<br/>monitor: reconciles FAILS, witness 990 vs 1000"]

    classDef bad fill:#fce8e6,stroke:#c5221f,color:#5f1512;
    classDef neutral fill:#eef1f5,stroke:#5f6368,color:#202124;
    class LOST,OUT bad;
    class OB,RA,RB,WA,WB neutral;
```

Under `serializable`, B's write conflicts with A's and retries from 990, landing the correct 1000.
Same application code, same workload, different database setting. The monitor reads the ledger and
reports:

- `./run.sh correct` (serializable) — all five invariants hold
- `./run.sh broken` (read committed) — `reconciles` and `per_row_move` fail;
  `total_reconciles` can still pass, which is exactly why a closing-balance check would miss it
