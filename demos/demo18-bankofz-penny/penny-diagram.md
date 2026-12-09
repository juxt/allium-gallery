# Bank of Z — a penny lost in the plumbing

**Capability: monitoring.** A spec watches the posting trace and flags every amount that was
stored wrong, in production and in a candidate rewrite.

Bank of Z is a mainframe core banking system. When a teller keys a deposit or withdrawal into its
green-screen interface, it takes the amount as a typed string and has to store it in a fixed
two-decimal money field. The core arithmetic, adding the amount to the balance, is exact. The defect
is entirely in the input plumbing on that screen path: the string is converted to an IEEE binary
double (`COMP-2`), then moved into the decimal field with a plain truncating `MOVE` and no `ROUNDED`
clause. (The same amount coming in through the REST API or IMS stays a fixed decimal and is fine.)
Many ordinary two-decimal
values have no exact binary form, so the double sits just below the intended value and the
truncation drops a penny. It is deterministic, not random: of 5,000 values from 0.01 to 50.00,
exactly 287 lose a penny. A customer who enters 0.29 has 0.28 stored. The twist that makes this a
genuine trap: the stored value is the system of record, so a faithful modern port that reproduces
the truncation stays reconciled but keeps shortchanging customers, while a correct port that rounds
properly matches what the customer typed and therefore diverges from production on those same
inputs. Allium pins both halves by monitoring the posting trace: `record_matches_entered` fails on
the production trace (proving the latent defect), and `port_matches_record` fails on the correctly
rounded port (proving the reconciliation barrier any rewrite has to confront).

```mermaid
graph TB
    IN["customer types 0.29"]
    IN --> F["NUMVAL converts to an IEEE double, COMP-2<br/>0.28999... has no exact binary form"]
    F --> T["MOVE into S9(10)V99, truncated, no ROUNDED clause"]
    T --> ST["stored 0.28, the system of record<br/>loses 1 penny on 287 of 5000 two-decimal values"]
    ST --> FP["faithful port gives 0.28<br/>matches production, but wrong for the customer"]
    ST --> CP["correct port rounds to 0.29<br/>right for the customer, but diverges from the record"]

    classDef bad fill:#fce8e6,stroke:#c5221f,color:#5f1512;
    classDef neutral fill:#eef1f5,stroke:#5f6368,color:#202124;
    class T,ST bad;
    class IN,F,FP,CP neutral;
```

The core arithmetic is perfect; the money is corrupted on the way in. The monitor reads the ledger
and names every row where the stored value and the entered value disagree.
