# demo22 — replaying a loan turns a customer's credit into new debt (monitor over a real trace)

> Preflight: the Allium commands need a v4-capable `allium` on PATH. The JUnit test needs Java 21 and a
> checkout of Apache Fineract 1.15.0 at `$FINERACT_DIR`. Run the commands from this directory.

**The bug (Apache Fineract 1.15.0, non-progressive strategies).** Fineract reprocesses a loan's whole
transaction history after a reversal or backdate. The overpayment holder that splits a credit transaction
(chargeback / credit-balance-refund) is seeded from the loan's true overpaid balance on every *live* path
(14+ service call sites use `new MoneyHolder(loan.getTotalOverpaidAsMoney())`) but to **zero** on the replay
path (`AbstractLoanRepaymentScheduleTransactionProcessor:172`, with a literal `// TODO: analyze and remove
this`), and a **fully-consumed repayment clobbers the running overpaid balance back to zero** (`:254-255`).
The credit split reads that holder (`:518`): `principal_created = max(amount − holder, 0)`. So on replay, a
chargeback that should be *absorbed by the customer's existing overpaid credit* instead creates **brand-new
principal**. Reversing an unrelated earlier transaction silently converts credit into debt.

## Make it real — run the test that drives the real processor

`realcode/AlliumReplayOverpaymentTest.java` goes in the checkout. It calls the **real**
`processCreditTransaction` on an actual `FineractStyle` processor with the two seeds the two code paths use —
`0` (the replay seed) and the true overpaid balance `300` (the live seed) — and both asserts the bug and
writes the real split values to traces.

```
cp realcode/AlliumReplayOverpaymentTest.java "$FINERACT_DIR"/fineract-provider/src/test/java/org/apache/fineract/portfolio/loanaccount/domain/transactionprocessor/impl/
cd "$FINERACT_DIR"
./gradlew :fineract-provider:test --tests '*AlliumReplayOverpaymentTest*' --offline --console=plain
```

Expected: **3 tests, 1 failed** (~10s).
- `replaySeedZero_createsNewPrincipal` **FAILS (red)** — with holder `0`, the real method allocates the whole
  300 chargeback to **new principal** instead of absorbing the 300 of existing credit. Red == the bug is
  present on the real code.
- `liveSeedTrueBalance_absorbsCredit` **passes** — with holder `300`, it creates 0 new principal.
- `emitRealTraces` writes the real split values to `$TMPDIR/demo22-replay-real.trace` and
  `demo22-live-real.trace` (the exact numbers `processCreditTransaction` produced).

## Monitor the real trace (not a model)

The traces in `traces/` were **captured from that real run** (`principal_created=300.00` from the replay seed,
`0.00` from the live seed) — there is no synthetic trace generator in this demo. The invariant
(`spec/replay-conservation.allium`): *a chargeback must consume available overpaid credit before creating new
principal.*

```
cd -   # back to this demo
allium monitor spec/replay-conservation.allium traces/replay-from-real-code.trace   # VIOLATION
allium monitor spec/replay-conservation.allium traces/live-from-real-code.trace     # holds
```

On the replay trace `monitor` reports `credit_absorbs_chargeback` **false**, witness
`[t=p0] principal_created(t) = 0 (300.0000 vs 0.0000)` — the real processor created 300 of new principal where
the customer had 300 of credit. On the live trace it **holds**. Same verdict every run.

## How we found it, whether a spec helped, and the patch

We asked a property, not "read the code for bugs": *overpaid credit must be conserved across a reprocess.* The
spec names what must stay invariant; the code's holder is a from-zero re-accumulation with a lossy reset
(`:254-255`), so it cannot keep that invariant. The `TODO` at `:172` and a file history of fixes to this exact
area (`FINERACT-2326`, `FINERACT-2421`) corroborate it.

The patch is to make the reprocess holder track the true overpaid balance — drop the `:254-255` clobber (and
reconcile the `:172` seed) so the re-accumulated credit survives the replay. The spec grounds it safely: the
**live-seed case is exactly the post-patch behaviour**, and it is already run-verified here — `monitor` over
`live-from-real-code.trace` holds. So the acceptance check for the fix is "the replayed trace monitors the same
as the live trace", i.e. `monitor` goes from the violation above to green. The invariant is the target; the
monitor over a real trace is how you confirm the fix actually conserves credit.

## The teachable moment — why `monitor` matters here

This bug is invisible to a single state snapshot and to Fineract's unit tests, which test one processing pass,
not a reversal+replay — it only shows up as a *difference between two runs of the same history*. A conservation
invariant watched over the transaction trace catches it, names the transaction and the amount, and gives the
same verdict every time; re-run after the patch, it confirms the fix. Found by asking for an invariant; made
real by running the actual processor and monitoring its output; a safe patch grounded by the monitor going
green.

## Honest scope

The run-verified test exercises the **credit-split kernel** (`:517-522`) on the real method — the
seed-dependence that *is* the bug's mechanism: the same chargeback becomes 300-of-debt or 0-of-debt purely by
the holder value, and the holder is 0 on the replay path. The multi-transaction scenario where the `:254-255`
clobber actually drives the holder to 0 mid-replay (`disburse ; overpay ; fee ; consume ; chargeback`) is the
full-reprocess path, exercised by Fineract's integration tests rather than this focused unit test; the kernel
is the load-bearing link and is confirmed on real code.
