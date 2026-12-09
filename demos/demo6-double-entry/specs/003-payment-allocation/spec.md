# Feature Specification: Payment Allocation

**Feature Branch**: `003-payment-allocation`

**Created**: 2026-09-15

**Status**: Draft

**Input**: User description: "We're adding payment allocation to our loan servicing system. When a borrower pays, the money has to be applied across what they currently owe on the loan. Build a function `allocate_payment(payment, loan)` that returns how the payment is applied and the loan's updated balances. The loan can have several instalments outstanding, each with penalties, fees, interest and principal components."

## Clarifications

### Session 2026-09-15

- Q: Across instalments, do you clear one whole instalment before the next, or sweep one component across all instalments; and within an instalment, what is the component priority? → A: Clear one whole instalment at a time (all four components) before moving on. Pick the instalment with the **largest total outstanding first**, not oldest-to-newest. Within an instalment the order is interest, then fees, then penalties, then principal.
- Q: How are underpayment and overpayment handled? → A: Underpayment runs through the ordering and stops when the money runs out, leaving the reached component partially paid and everything after it untouched. Overpayment surplus above full payoff is **refunded to the borrower** (never held as advance/credit), automatically within one business day.
- Q: Which balance ranks instalments, what is the tie-break, and does the function accrue components itself? → A: Rank by the instalment's **total** outstanding (penalties + fees + interest + principal), largest first. Tie-break is a default (not fixed policy): oldest due date first. The function consumes the outstanding component amounts **as given** on the loan; it does not accrue or recompute penalties or interest to the payment date.

## User Scenarios & Testing *(mandatory)*

### User Story 1 - Allocate a borrower's payment across outstanding instalments (Priority: P1)

A loan servicing user receives a payment from a borrower whose loan has one or more outstanding instalments, each carrying penalty, fee, interest and principal amounts still owed. They call `allocate_payment(payment, loan)` and expect back a breakdown of how the money was applied to each instalment component, together with the loan's updated outstanding balances after the payment.

**Why this priority**: This is the entire purpose of the feature. Without correct allocation the institution cannot record what a borrower has settled, cannot reduce balances accurately, and cannot reconcile receipts. It is the minimum viable product on its own.

**Independent Test**: Call `allocate_payment(payment, loan)` for a loan with several outstanding instalments and confirm the returned breakdown applies the money to the largest-outstanding instalment first, in the component order interest, fees, penalties, principal, before moving to the next-largest instalment, and that the updated balances equal the original outstanding figures less the amounts applied.

**Acceptance Scenarios**:

1. **Given** a loan with several outstanding instalments and a payment large enough to clear the highest-balance instalment but not all of them, **When** `allocate_payment(payment, loan)` is called, **Then** the instalment with the largest total outstanding is fully cleared first (all four components), the next-largest instalment receives whatever remains, and the updated balances reflect exactly the amounts applied.
2. **Given** any outstanding instalment being paid, **When** money is applied to it, **Then** it reduces interest first, then fees, then penalties, then principal, and no later component receives money while an earlier one on the same instalment is still outstanding.
3. **Given** a payment that exactly equals the total outstanding across all instalments, **When** allocation runs, **Then** every component on every instalment is reduced to zero, no surplus is reported, and the loan's updated outstanding balances are all zero.

---

### User Story 2 - Handle a payment that does not cover everything owed (Priority: P2)

When a borrower pays less than the full amount outstanding, the payment must be applied in priority order until the money runs out, leaving the component it reaches partially paid and everything after it untouched.

**Why this priority**: Partial payments are common in servicing, and getting the stopping behaviour right is a correctness requirement, but it is a variation on the base allocation flow rather than a separate capability.

**Independent Test**: Provide a payment smaller than the total outstanding and confirm allocation proceeds through the instalment and component ordering, stops exactly when the money is exhausted, records a partial application against the component it reaches, and leaves all subsequent components at their original outstanding amounts.

**Acceptance Scenarios**:

1. **Given** a payment smaller than the total outstanding, **When** allocation runs, **Then** the money is applied in the standard instalment-and-component order until exhausted, the component it stops on is partially paid, and every later component is untouched.
2. **Given** a payment that runs out midway through an instalment, **When** allocation runs, **Then** no money reaches later instalments and no surplus is reported.

---

### User Story 3 - Refund the surplus when a borrower overpays (Priority: P2)

When a payment is larger than the full payoff of the loan, everything outstanding is cleared and the surplus above the payoff is refunded to the borrower rather than held on the loan.

**Why this priority**: Overpayment is less frequent than exact or partial payment but must be handled explicitly, because holding surplus on the loan would be the wrong outcome for this institution and would misstate the borrower's position.

**Independent Test**: Provide a payment exceeding the total outstanding across all instalments and confirm every component is cleared to zero, the updated balances are all zero, and the result reports a refund equal to the payment minus the total outstanding.

**Acceptance Scenarios**:

1. **Given** a payment greater than the total outstanding across all instalments, **When** allocation runs, **Then** all components are cleared to zero and the result reports a surplus equal to payment minus total outstanding, flagged for refund to the borrower.
2. **Given** an overpayment, **When** allocation runs, **Then** the surplus is never retained as an advance or unallocated credit on the loan; the loan's updated balances hold no positive credit.

---

### Edge Cases

- Two instalments tied on total outstanding balance: the older instalment (earliest due date) is taken first. This tie-break is a default, not fixed policy, and may be revised.
- An instalment with some components already zero: allocation skips straight to the next non-zero component in priority order on that instalment.
- Payment of exactly zero: nothing is applied, no surplus is reported, and the updated balances equal the original outstanding figures.
- A loan with a single outstanding instalment: the largest-balance rule is trivial and allocation follows the component order on that one instalment.
- Payment exactly equal to a single instalment's total: that instalment is fully cleared and no money reaches any other instalment.
- Surplus that arises exactly at payoff (payment equals payoff plus a positive amount): the amount above payoff is the refund; the payoff portion clears all components.

## Requirements *(mandatory)*

### Functional Requirements

- **FR-001**: The engine MUST accept a payment amount and a loan carrying one or more outstanding instalments, each with outstanding penalty, fee, interest and principal amounts, and MUST return both how the payment was applied and the loan's updated outstanding balances.
- **FR-002**: The engine MUST allocate the payment one whole instalment at a time, fully working through an instalment's components before applying any money to another instalment.
- **FR-003**: The engine MUST select instalments in order of largest total outstanding first, where an instalment's total outstanding is the sum of its outstanding penalty, fee, interest and principal amounts.
- **FR-004**: When two or more instalments share the same total outstanding, the engine MUST take the instalment with the earliest due date first. This tie-break is a default rather than fixed policy and may be revised.
- **FR-005**: Within a single instalment, the engine MUST apply money in the component priority order interest first, then fees, then penalties, then principal. No component MUST receive money while a higher-priority component on the same instalment remains outstanding.
- **FR-006**: When the payment is insufficient to clear all outstanding amounts, the engine MUST apply money in the instalment-and-component order until the payment is exhausted, leave the component it reaches partially paid, and leave every subsequent component at its original outstanding amount.
- **FR-007**: When the payment exactly equals the total outstanding across all instalments, the engine MUST reduce every component on every instalment to zero and report no surplus.
- **FR-008**: When the payment exceeds the total outstanding across all instalments, the engine MUST clear every component to zero and report the surplus (payment minus total outstanding) as an amount to be refunded to the borrower.
- **FR-009**: The engine MUST NOT retain any surplus as an advance, prepayment or unallocated credit on the loan; overpayment is refunded, not held.
- **FR-010**: The engine MUST consume the outstanding penalty, fee, interest and principal amounts as they are given on the loan at call time. It MUST NOT accrue or recompute penalties or interest to the payment date, and MUST NOT re-value a back-dated payment to an earlier date.
- **FR-011**: The returned result MUST show, per instalment, how much was applied to each of the four components, and MUST report the loan's updated outstanding balances such that each component's updated balance equals its original outstanding amount less the amount applied.
- **FR-012**: The sum of all amounts applied across all instalments and components, plus any reported refund surplus, MUST equal the original payment amount exactly.

### Key Entities *(include if feature involves data)*

- **Payment**: The amount received from the borrower to be allocated. Currency is KES.
- **Loan**: The loan supplied to `allocate_payment`, carrying a set of outstanding instalments. Its updated outstanding balances are part of the returned result.
- **Instalment**: A single outstanding instalment on the loan. Key attributes: due date, and the outstanding penalty, fee, interest and principal amounts. Its total outstanding is the sum of the four component amounts and drives allocation ordering.
- **Allocation result**: What `allocate_payment` returns. It reports, per instalment, the amount applied to each component, the loan's updated outstanding balances, and any surplus to be refunded to the borrower.

## Success Criteria *(mandatory)*

### Measurable Outcomes

- **SC-001**: For every payment and loan, the total applied across all components plus any refund surplus equals the payment amount exactly.
- **SC-002**: For every allocation, instalments receive money strictly in order of largest total outstanding first (earliest due date breaking ties), and no instalment receives money while a larger-balance instalment still has any outstanding amount.
- **SC-003**: For every instalment that receives money, the four components are settled strictly in the order interest, fees, penalties, principal.
- **SC-004**: For any payment smaller than the total outstanding, allocation stops exactly when the payment is exhausted, exactly one component is left partially paid, and every later component retains its original outstanding amount.
- **SC-005**: For any payment greater than the total outstanding, every component is reduced to zero, the reported refund equals payment minus total outstanding, and no positive credit remains on the loan.
- **SC-006**: For every allocation, each component's updated outstanding balance equals its original outstanding amount less the amount applied to it.

## Assumptions

- The tie-break between instalments of equal total outstanding is oldest due date first. The stakeholder marked this as a sensible default rather than fixed policy, so it may be revised without reworking the core allocation logic.
- The outstanding component amounts are taken as given on the loan at call time. Penalties are frozen at the last statement date and are not accrued to the payment date; interest is not recomputed for a back-valued payment. Accrual and statement generation are out of scope for this specification.
- The currency is Kenyan shilling (KES). Consistent with the wider loan servicing system, outstanding component amounts and applied amounts are whole shillings with no cents.
- Inputs are already validated: the payment amount is non-negative, and each instalment's outstanding component amounts are non-negative. Input validation and error handling for malformed loans or payments are out of scope.
- The refund of an overpayment surplus is reported by `allocate_payment` for downstream processing; the stakeholder's policy is that it is refunded to the borrower automatically within one business day. The mechanics of issuing the refund are out of scope for this function.
- The interface is a single function `allocate_payment(payment, loan)` that returns the allocation breakdown and updated balances; persistence, presentation and the downstream refund disbursement are out of scope.
