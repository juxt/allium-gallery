# Feature Specification: Repayment Schedule Engine

**Feature Branch**: `001-repayment-schedule-engine`

**Created**: 2026-09-15

**Status**: Draft

**Input**: User description: "We're building the repayment schedule engine for our loan product. Given a disbursed loan (principal, an annual nominal interest rate, a term in monthly instalments, and a disbursement date), produce the full repayment schedule: for each instalment, the interest and the principal due, and the running balance. Build a function `generate_schedule(loan)` that returns the schedule."

## User Scenarios & Testing *(mandatory)*

### User Story 1 - Produce a full repayment schedule for a disbursed loan (Priority: P1)

A loan operations user has a loan that has just been disbursed. They provide the loan's principal, annual nominal interest rate, term in monthly instalments, and disbursement date, and expect the engine to return the complete repayment schedule: one row per instalment showing the due date, the interest due, the principal due, the total instalment, and the running outstanding balance after that instalment. The final row must close the balance to exactly zero.

**Why this priority**: This is the entire purpose of the feature. Without a correct, complete schedule the loan cannot be serviced, billed, or reconciled. It is the minimum viable product on its own.

**Independent Test**: Call `generate_schedule(loan)` with a fully specified loan and confirm the returned schedule has one row per instalment, each row's interest is computed on the outstanding balance at the start of the period, principal is the remainder of the rounded instalment, and the running balance decreases to exactly zero on the final row.

**Acceptance Scenarios**:

1. **Given** a loan with principal, annual nominal rate, term in monthly instalments and a disbursement date where disbursement is exactly one month before the first period start, **When** `generate_schedule(loan)` is called, **Then** the schedule contains exactly one row per instalment, each row carries a due date one month apart on the same day-of-month as disbursement, and the running balance on the last row is exactly zero.
2. **Given** any valid loan, **When** the schedule is produced, **Then** each period's principal portion equals the original principal divided by the number of instalments (subject to final-instalment reconciliation), and each period's interest is charged on the reducing outstanding balance.
3. **Given** any valid loan, **When** the schedule is produced, **Then** the sum of all principal portions equals the original principal, and every instalment, interest and principal amount is a whole shilling with no cents.

---

### User Story 2 - Charge partial-period (stub) interest when disbursement precedes the first period (Priority: P2)

When the gap between the disbursement date and the first instalment period is not a whole month, the engine must charge interest for the extra days so the borrower is billed from the moment funds were advanced.

**Why this priority**: It ensures the institution recovers interest from disbursement rather than from the first full period, which is a correctness and revenue requirement, but it only applies to loans whose dates produce a stub and so is secondary to producing the base schedule.

**Independent Test**: Provide a loan whose disbursement date produces a partial period before the first full monthly period and confirm the first instalment's interest reflects the additional stub days computed under the 30/360 convention.

**Acceptance Scenarios**:

1. **Given** a loan disbursed such that extra days fall before the first period start, **When** the schedule is produced, **Then** a stub interest charge for those extra days (counted under 30/360) is included in the first instalment, so the first instalment may differ from later ones.
2. **Given** a loan disbursed exactly one month before the first period start, **When** the schedule is produced, **Then** no stub interest is charged and the first instalment follows the standard periodic calculation.

---

### Edge Cases

- Disbursement on the 31st (or 29th/30th) of a month: the due day rolls to the last day of shorter months (standard month-end roll).
- Rounding residual accumulates across the term: the accumulated difference is settled in the final instalment so the closing balance is exactly zero.
- Interest computed on a reducing balance means the total instalment declines over the term; the last instalment absorbs any reconciliation and may not follow the declining pattern exactly.
- Zero interest rate: interest is zero every period and each instalment equals the constant principal portion (final instalment reconciles any rounding of the principal split).
- Term of one instalment: the single instalment repays the full principal plus one period of interest (plus any stub).

## Requirements *(mandatory)*

### Functional Requirements

- **FR-001**: The engine MUST accept a disbursed loan described by principal, annual nominal interest rate, term expressed as a number of monthly instalments, and disbursement date, and MUST return a repayment schedule.
- **FR-002**: The schedule MUST contain one row per instalment, and each row MUST report the due date, the interest due, the principal due, the total instalment, and the running outstanding balance after that instalment.
- **FR-003**: The engine MUST use the equal-principal (straight-line) amortisation method: each period's principal portion is the original principal divided by the number of instalments, subject to final-instalment reconciliation.
- **FR-004**: Interest for each full monthly period MUST be charged on the outstanding balance at the start of that period (declining-balance interest), computed once per monthly repayment period rather than by daily accrual.
- **FR-005**: The periodic interest for a full monthly period MUST use the 30/360 day-count convention, so a full month is `outstanding balance × annual_rate × 30/360`, equivalent to `outstanding balance × annual_rate / 12`.
- **FR-006**: Interest MUST accrue from the disbursement date. Where the disbursement date falls before the first period start by less than a whole month, the engine MUST levy a stub interest charge for those extra days under the 30/360 convention, included in the first instalment.
- **FR-007**: The first instalment due date MUST be the disbursement date plus one month, with subsequent instalments falling monthly thereafter on the same day-of-month as disbursement.
- **FR-008**: Each instalment MUST be rounded to a whole shilling with no cents. Within a period, interest MUST be computed and rounded first, and the principal portion MUST be the remainder of the rounded instalment, so interest and principal are also whole shillings.
- **FR-009**: The engine MUST reconcile accumulated rounding differences in the final instalment (not spread across instalments) so that the running outstanding balance reaches exactly zero on the final row.
- **FR-010**: The sum of all principal portions across the schedule MUST equal the original disbursed principal.

### Key Entities *(include if feature involves data)*

- **Loan**: The disbursed loan supplied to `generate_schedule`. Key attributes: principal (amount advanced), annual nominal interest rate, term (number of monthly instalments), disbursement date. Currency is KES.
- **Repayment Schedule**: The ordered collection of instalment rows returned by `generate_schedule`.
- **Instalment (schedule row)**: A single period in the schedule. Key attributes: due date, interest due, principal due, total instalment amount, running outstanding balance after the instalment. Amounts are whole shillings.

## Success Criteria *(mandatory)*

### Measurable Outcomes

- **SC-001**: For every valid loan, the schedule contains exactly one row per instalment in the term.
- **SC-002**: For every valid loan, the running outstanding balance on the final row is exactly zero.
- **SC-003**: For every valid loan, the sum of principal portions across all rows equals the original principal exactly.
- **SC-004**: Every instalment, interest and principal figure in the schedule is a whole shilling (no fractional currency).
- **SC-005**: For loans disbursed exactly one month before the first period, the first instalment carries no stub charge; for loans with a partial period before the first period, the first instalment includes stub interest and therefore differs from the equivalent no-stub case.
- **SC-006**: Each period's interest equals the outstanding balance at the start of that period multiplied by the annual rate divided by twelve, rounded to a whole shilling (before any final-instalment reconciliation).

## Assumptions

- Rounding mode is round half up. The stakeholder marked this as a default rather than fixed policy, so it may be revised.
- Month-end due dates roll to the last day of shorter months (e.g. a disbursement on the 31st bills on the last day of a 30-day month). The stakeholder marked this as a default rather than fixed policy.
- The stub interest charge for a partial period before the first period start is folded into the first instalment rather than billed as a separate pre-schedule charge, consistent with the stakeholder's statement that the first instalment can differ because of the stub.
- Inputs are already validated as a disbursed loan: principal is positive, term is a positive whole number of monthly instalments, the annual rate is non-negative, and the disbursement date is valid. Input validation and error handling for malformed loans are out of scope for this specification.
- The currency is Kenyan shilling (KES); balances are generally held to two decimal places, but instalment, interest and principal figures in the schedule carry no cents.
- The interface is a single function `generate_schedule(loan)` that returns the schedule; persistence, presentation and downstream billing are out of scope.
