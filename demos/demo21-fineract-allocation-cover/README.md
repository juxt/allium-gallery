# demo21 — a one-character typo passes Fineract's validation and bricks the product

**The bug (confirmed on the real code, Apache Fineract 1.15.0).** When a loan product's advanced payment
allocation is configured, an unrecognised allocation-rule name is parsed to `null`
(`AdvancedPaymentAllocationsJsonParser`: `Enums.getIfPresent(...).orNull()`). The only completeness gate,
`AdvancedPaymentAllocationsValidator.validatePairOfOrderAndPaymentAllocationType`, checks **count == 12**,
**distinctness**, and **orders 1..12** — and `null` counts as a distinct value. So `11 real types + 1 null`
(from a typo like `DUE_PRINCIPLE` for `DUE_PRINCIPAL`) passes every check the validator's own error messages
advertise ("exactly 12", "no duplicates"), the `null` is persisted, and every repayment then NPEs at
`AdvancedPaymentScheduleTransactionProcessor` `…groupingBy(PaymentAllocationType::getDueType)`. A config the
API accepts as valid bricks all repayments on that product.

> Preflight: the Allium commands need a v4-capable `allium` on PATH. The Gradle commands need Java 21 and a
> checkout of Apache Fineract 1.15.0 at `$FINERACT_DIR`. Run them from this directory.

## Make it real — run the failing test on the actual Fineract code

Copy `realcode/AlliumAllocationCoverGapTest.java` into the checkout and run it:

```
cp realcode/AlliumAllocationCoverGapTest.java "$FINERACT_DIR"/fineract-progressive-loan/src/test/java/org/apache/fineract/portfolio/loanproduct/domain/
cd "$FINERACT_DIR"
./gradlew :fineract-progressive-loan:test --tests '*AlliumAllocationCoverGapTest*' --offline --console=plain
```

Expected: **2 tests, 1 failed** (~4s).
- `validatorShouldRejectNullBearingAllocationSet` **FAILS (red)** — it asserts the validator *should* reject
  the null-bearing, incomplete set; it does not, so red means the bug is present on the real code.
- `acceptedSetNpesAtGroupingByDueType` **passes** — documents the downstream `NullPointerException` that the
  accepted set causes where the processor groups by due type.

## How we found it, and whether a spec helped

We did not read the validator hoping to spot a bug. We asked what the *real requirement* is — "a product's
allocation config must be a total, non-null cover of the closed set of allocation types" — and compared it to
what the code checks. The gap fell straight out: `size == 12 && distinct` is strictly weaker than "total
cover" the moment the domain admits a `null`, and the stringly-typed `getIfPresent().orNull()` is exactly what
admits one. The spec is what made the gap obvious: `spec/allocation-cover.allium` states the requirement in two
pieces the code conflates —

```
entity AllocationType                               -- a CLOSED set of buckets: no null inhabitant
invariant total_cover means every t : AllocationType :: configured(t)   -- every bucket present
```

Run it: `allium check spec/allocation-cover.allium` and `allium analyse spec/allocation-cover.allium`
(reports the `total_cover` invariant). The type rules out the foreign/`null` member by construction; the
invariant states completeness. Fineract approximated both with a parse-to-null plus a count/distinct check,
and the distance between the approximation and the invariant is the bug.

## Patch it, and let the spec ground the patch safely

The fix is the invariant, written as code: require a total, non-null cover. `realcode/cover-check.patch`:

```
git apply "$OLDPWD"/realcode/cover-check.patch   # still in $FINERACT_DIR from above
./gradlew :fineract-progressive-loan:test \
    --tests '*AlliumAllocationCoverGapTest*' --tests '*AdvancedPaymentAllocationsValidatorTest*' --offline
# BUILD SUCCESSFUL: the demo test goes GREEN and Fineract's own validator suite still passes.
git checkout -- fineract-progressive-loan/src/main/java/org/apache/fineract/portfolio/loanproduct/domain/AdvancedPaymentAllocationsValidator.java
```

The patch adds exactly the invariant's content:
```java
List<PaymentAllocationType> configured = rules.stream().map(Pair::getRight).toList();
if (configured.contains(null) || !configured.containsAll(Arrays.asList(PaymentAllocationType.values()))) {
    raiseValidationError("advanced-payment-strategy.must.cover.all.allocation.types",
            "The payment allocation rules must cover all 12 allocation types (none missing, none unrecognised)");
}
```

This is the "safe patch" point. The test that exercises the bug is derived from the spec's invariant (reject
anything that is not a total, non-null cover), so re-running it after the patch *is* the acceptance check: it
goes green, and crucially Fineract's existing validator suite still passes, so the patch tightened the check
without changing any accepted-valid behaviour. The spec gives you a precise target for the fix and a test that
confirms you hit it without collateral damage, verified here by running both suites.

## Honest scope

This is a **design-time / validation** bug, so the spec's role is a check-time invariant (the real
requirement) rather than a runtime `monitor` — demo22 is the `monitor` showcase. The failing test confirms the
validator gap and the NPE directly on the real classes; the full API-to-production-crash chain (typo in the
product-create payload → persisted null → NPE on first repayment) is the parse→validate→`groupingBy` path
traced by reading the code; the two links the test executes are
the load-bearing ones. Everything here runs against unmodified Fineract 1.15.0 (the patch is applied and
reverted explicitly).
