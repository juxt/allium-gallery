# The offending code (Apache Fineract 1.15.0)

All excerpts are from the Apache Fineract 1.15.0 source, non-progressive processor:

`fineract-loan/src/main/java/org/apache/fineract/portfolio/loanaccount/domain/transactionprocessor/AbstractLoanRepaymentScheduleTransactionProcessor.java`

The method `reprocessTransactions(...)` is the replay path. It walks the loan's whole
transaction history in one pass, carrying a single `overpaymentHolder` across all of it.

> **Note on the developer comment.** The README attributes a `// TODO: analyze and remove this`
> to the zero-seed on line 172. In the actual source that TODO is on line **174** and refers to
> the installment-sort block just beneath it, not to the seed. The zero-seed on line 172 carries
> **no** comment. Both are shown below so you can see exactly what the developer left.

## 1. The replay seeds the running holder to zero (line 172)

```java
172	        MoneyHolder overpaymentHolder = new MoneyHolder(Money.zero(currency));
173	        for (final LoanTransaction loanTransaction : transactionsToBeProcessed) {
174	            // TODO: analyze and remove this
175	            if (!loanTransaction.getTypeOf().equals(LoanTransactionType.REFUND_FOR_ACTIVE_LOAN)) {
176	                final Comparator<LoanRepaymentScheduleInstallment> byDate = Comparator
177	                        .comparing(LoanRepaymentScheduleInstallment::getDueDate);
178	                installments.sort(byDate);
179	            }
```

The holder starts at `Money.zero(currency)`, not at the loan's true overpaid balance. Credit is
meant to be rebuilt from scratch as the loop walks the history. The developer's `// TODO` on 174
is about the sort, but it is a fair signal that this block was known to be unsettled.

The same loop dispatches chargebacks and credit-balance refunds through the shared credit path,
passing that single holder along (lines 221-225):

```java
221	            } else if (loanTransaction.isCreditBalanceRefund()) {
222	                recalculateCreditTransaction(changedTransactionDetail, loanTransaction, currency, installments, overpaymentHolder);
223	            } else if (loanTransaction.isChargeback()) {
224	                recalculateCreditTransaction(changedTransactionDetail, loanTransaction, currency, installments, overpaymentHolder);
225	                reprocessChargebackTransactionRelation(changedTransactionDetail, transactionsToBeProcessed);
```

## 2. A fully-consumed repayment resets the running holder to zero (lines 252-256)

This is the load-bearing defect. In `processLatestTransaction`, after a repayment is applied:

```java
244	                if (transactionAmountUnprocessed.isGreaterThanZero()) {
245	                    if (loanTransaction.isWaiver()) {
246	                        loanTransaction.updateComponentsAndTotal(transactionAmountUnprocessed.zero(), transactionAmountUnprocessed.zero(),
247	                                transactionAmountUnprocessed.zero(), transactionAmountUnprocessed.zero());
248	                    } else {
249	                        onLoanOverpayment(loanTransaction, transactionAmountUnprocessed);
250	                        loanTransaction.setOverPayments(transactionAmountUnprocessed);
251	                    }
252	                    ctx.getOverpaymentHolder()
253	                            .setMoneyObject(ctx.getOverpaymentHolder().getMoneyObject().add(transactionAmountUnprocessed));
254	                } else {
255	                    ctx.getOverpaymentHolder().setMoneyObject(Money.zero(ctx.getCurrency()));
256	                }
```

If a repayment leaves an unprocessed surplus, that surplus is **added** to the holder (252-253).
But if it is fully consumed with nothing left over (`else`, 254-255), the holder is **set to
zero**, not left alone. The code treats "this repayment produced no surplus" as "the loan has no
overpaid credit", wiping any credit the earlier transactions in the same pass had accumulated.

## 3. The credit split reads that holder (lines 517-522)

```java
517	        Money transactionAmount = loanTransaction.getAmount(currency);
518	        Money principalPortion = MathUtil.negativeToZero(loanTransaction.getAmount(currency).minus(overpaymentHolder.getMoneyObject()));
519	        Money repaidAmount = MathUtil.negativeToZero(transactionAmount.minus(principalPortion));
520	        loanTransaction.setOverPayments(repaidAmount);
521	        overpaymentHolder.setMoneyObject(overpaymentHolder.getMoneyObject().minus(repaidAmount));
522	        loanTransaction.updateComponents(principalPortion, zeroMoney, zeroMoney, zeroMoney);
```

Line 518 is `principal_created = max(amount − holder, 0)`. With `holder = 300` the reversed
repayment creates no new principal; with `holder = 0` the whole amount becomes new principal.
Everything downstream (lines 524+) books that `principalPortion` onto the schedule as debt.

## 4. For contrast — every live path seeds the holder from the true balance

The live call sites never trust a running accumulator across transactions; they build a fresh
holder from `loan.getTotalOverpaidAsMoney()` for each operation. A few of the 14+ sites:

```
fineract-provider/.../LoanTransactionProcessingServiceImpl.java:213
    ... new MoneyHolder(loan.getTotalOverpaidAsMoney()), ...
fineract-provider/.../ReprocessLoanTransactionsServiceImpl.java:102
    ... new MoneyHolder(loan.getTotalOverpaidAsMoney()), ...
fineract-loan/.../service/LoanRefundService.java:86
    ... new MoneyHolder(loan.getTotalOverpaidAsMoney()), ...
fineract-provider/.../LoanWritePlatformServiceJpaRepositoryImpl.java:1008, 3042, 3102, 3302, 3374
    ... new MoneyHolder(loan.getTotalOverpaidAsMoney()), ...
```

Because live re-seeds from the truth every time, the zero-seed (§1) and the reset (§2) never
bite there. The replay loop in §1 is the only place that carries one holder across the whole
history, so it is the only place the lossy accumulation shows up — and only when the history
contains a fully-consumed repayment ahead of a chargeback or credit-balance refund.
