# Replay overpayment bug — what actually happens

> **"Chargeback" here is not a card dispute.** In Fineract a chargeback is a *reversed
> repayment*: money the borrower had paid into the loan is clawed back (a bounced cheque, an
> ACH return, a reversed payment), so that amount lands back on the loan as owed again. Read
> "chargeback" below as "a 300 repayment being reversed".

The confusing part is that the reversed repayment is not recalculated out of nowhere. It is
processed **twice**, and the two passes disagree.

1. A customer's loan is in credit: they have overpaid by **300**, so the bank owes them 300.
2. A **300 reversed repayment (chargeback)** is processed **live**. The split rule is
   `new principal = max(amount − holder, 0)`, where `holder` is the overpaid credit available
   to absorb it. Live, `holder = 300`, so `max(300 − 300, 0) = 0`. The reversal just cancels
   the credit (300 owed to them, 300 clawed back, nets to zero) and no new debt is created.
3. Later, an operator edits something **unrelated** (reverses a payment from last month,
   backdates a disbursement). Fineract's reaction to *any* such edit is to discard the schedule
   and **replay the loan's whole transaction history from scratch** — including that same
   reversed repayment.
4. On the replay pass the holder reads **0**, so the same reversal now runs as
   `max(300 − 0, 0) = 300` and creates **300 of brand-new principal**.

Same loan, same history, two different answers. Replay is not idempotent, and the customer now
owes 300 they never borrowed.

## Root cause — why a from-scratch replay doesn't just rebuild the credit

The obvious objection is that a faithful replay should reconstruct the overpaid balance exactly,
because it is a pure function of the transaction history. The transactions *do* replay fine.
What doesn't survive is a **separate** piece of state.

Overpaid credit lives in two places:

- the authoritative, persisted balance on the loan, `loan.getTotalOverpaidAsMoney()` — the
  source of truth; and
- a transient `MoneyHolder` accumulator, built up during a single processing pass, used only to
  decide how credit transactions are split.

Every **live** path does `new MoneyHolder(loan.getTotalOverpaidAsMoney())` fresh for each
operation, re-seeding the holder from the truth every time, so the accumulator never has to be
correct on its own. **Replay** is the one path that must carry the accumulator across the whole
history in a single pass, and its re-accumulation is lossy: it seeds the holder to 0
(`AbstractLoanRepaymentScheduleTransactionProcessor:172`, with a literal
`// TODO: analyze and remove this`), and when it reaches a repayment that is **fully consumed**
with no surplus left over, lines 254–255 reset the running holder back to zero. That reset
conflates "this repayment produced no new overpayment" with "the loan has no overpayment at
all", discarding the credit the earlier transactions in the same pass had legitimately built up.

So nothing about the transactions is lost or mis-posted. What's discarded is the accumulated
overpaid credit inside the per-pass holder. The bug is latent on every path and only bites on
replay, because replay is the only path that trusts that accumulator.

```mermaid
graph TB
    A["Loan carries 300 overpaid credit; a 300 repayment is reversed, which Fineract calls a chargeback<br/>Split rule: new principal = max(amount - holder, 0)<br/>holder = overpaid credit currently available to absorb it"]

    A --> L1
    subgraph FIRST["First pass - live"]
      L1["holder re-seeded from the loan's true overpaid balance = 300"]
      L1 --> L2["max(300 - 300, 0) = 0 new principal<br/>the reversal nets against the credit"]
    end

    L2 --> TRIG["Later: an operator reverses or backdates an unrelated earlier transaction"]
    TRIG --> REP["Fineract discards the schedule and replays the loan's entire history in one pass,<br/>rebuilding the overpaid credit in a running holder"]

    REP --> R1
    subgraph SECOND["Replay - the running holder is lossy"]
      R1["disburse, then overpay, so the holder climbs to 300"]
      R1 --> R2["a fully-consumed repayment resets the running holder to 0, lines 254-255,<br/>discarding credit that genuinely exists"]
      R2 --> R3["the reversed repayment now sees holder = 0:<br/>max(300 - 0, 0) = 300 new principal<br/>credit silently converted to debt"]
    end

    R3 --> OUT["Same history, two different results: replay is not idempotent.<br/>The customer now owes 300 they never borrowed."]

    classDef good fill:#e6f4ea,stroke:#137333,color:#0b3d1a;
    classDef bad fill:#fce8e6,stroke:#c5221f,color:#5f1512;
    classDef neutral fill:#eef1f5,stroke:#5f6368,color:#202124;
    class L1,L2 good;
    class R1,R2,R3,TRIG,REP bad;
    class A,OUT neutral;
```

## What Allium pins down

The invariant (`spec/replay-conservation.allium`) is **`credit_absorbs_chargeback`**: a chargeback
with enough overpaid credit before it must create zero new principal.

```
(is_chargeback(t) and (overpaid_before(t) >= amount(t))) implies (principal_created(t) = 0)
```

Monitored over the two real-code traces:

- `traces/live-from-real-code.trace` — `principal_created = 0` → **holds**
- `traces/replay-from-real-code.trace` — `principal_created = 300` → **violated**,
  witness `[t=p0] principal_created(t) = 0 (300.0000 vs 0.0000)`

The bug is invisible to a single processing pass; it only shows up as a difference between two
runs of the same history, which is exactly what the conservation invariant watches for.
