# Demo 6 — double-entry: a rule the codebase checks nowhere

Part 3, verification. Talk line: "A rule this fundamental is unpinned across the whole stack of a mature bank system, and one line of specification catches what the codebase catches nowhere."

The rule: every accounting transaction must balance, debits equal credits. In Allium it is one line, in `double-entry.v4.allium`:

```
invariant balanced means sum p :: debit(p) = sum p :: credit(p)
```

`traces/` holds 15 real journal-entry traces dumped from Fineract's own execution, one per transaction type, across accrual and cash: repayment, charge-off, write-off, disbursement, transfer, refund and multi-transaction. One posted leg per row.

## Run

The spec is well-formed:

```
allium check double-entry.v4.allium        # no diagnostics
```

A real balanced transaction passes at residual zero:

```
allium monitor double-entry.v4.allium \
  traces/accrual-repayment--principal-interest-fees-penalties-__accr-repay.trace --tol 0.005
# holds:true  max_residual:0.0
```

All 15 baseline traces pass. Now inject one cent into a credit leg:

```
sed 's/credit=100.00/credit=100.01/' \
  traces/accrual-repayment--principal-interest-fees-penalties-__accr-repay.trace > /tmp/imbalanced.trace
allium monitor double-entry.v4.allium /tmp/imbalanced.trace --tol 0.005
# holds:false  max_residual:0.01  witness: sum(debit) = sum(credit) (340.0000 vs 340.0100)  exit 1
```

## The finding behind it

Inject a one-cent error into a single credit leg of a Fineract loan posting method, the interest leg in `createJournalEntriesForCapitalizedIncomeAdjustment`. Three checks, in order:

- Fineract's own 16 shipped unit tests for that code pass. No unit test pins those leg amounts.
- Trace the code from posting to database: nothing sums the debits and credits and checks they are equal before saving, each leg is persisted on its own via `saveAndFlush`. The manual journal-entry API runs that check, `checkDebitAndCreditAmounts`, but the loan posting path never calls it.
- The one integration test that asserts a transaction balances runs on a no-interest product, so the interest leg never fires and it would not catch this.

So the penny imbalance is caught by no unit test, no runtime guard and no integration test. On the code as traced it reaches the persisted ledger. One line of specification gives a runtime check the codebase does not have.

## What this is not

Four boundaries that travel with the result.

- The error is one we injected, not a bug in Fineract's shipped code. Fineract's real postings balance.
- "Reaches the persisted ledger" is established by reading the code with file and line, not by running the server.
- `monitor` checks recorded traces, so it catches an imbalance that ran. It is not a proof over all inputs.
- `weed`, the static spec-vs-code check that also flagged this, is a model reading code, a review aid, not a proof. The deterministic checks are the monitor here and `analyse`.

The step from Fineract to ordinary enterprise code is an inference, not a measurement: a codebase built in a hurry is likely to leave more of these rules unchecked than Fineract does.
