# Feature Specification: Savings Interest Engine

**Feature Branch**: `002-savings-interest-engine`

**Created**: 2026-09-15

**Status**: Draft

**Input**: User description: "We're building the interest engine for our savings accounts. Given an account with a daily balance history over a period and an annual interest rate, work out the interest the account earns and post it. Build a function `post_interest(account, period)` that returns the interest posted and the account's updated balance."

## Clarifications

### Session 2026-09-15

- Q: Which day-count convention converts the annual rate to a daily rate, and is interest simple or compound over the period? → A: actual/360 (daily rate = annual_rate / 360); interest compounds daily, each day's interest joining the base for the next day's accrual within the period.
- Q: What precision, rounding mode, and rounding timing apply to the posted interest? → A: posted to 2 decimal places (shillings and cents); rounded down (floor/truncate), never half-up or half-to-even; accrued at full precision across the whole period and floored to 2dp once, at posting (daily compounding runs at full precision, not rounded each day).
- Q: Does the function post gross interest or net of withholding tax? → A: withholding tax is in scope; deduct 15% withholding tax from the gross interest at each posting, credit the account the net figure, and report the tax withheld separately alongside the net posted amount.

## User Scenarios & Testing *(mandatory)*

### User Story 1 - Compute and post period interest on a savings account (Priority: P1)

A savings operations user has an account with a recorded daily balance for every day of a posting period, together with the account's annual interest rate. They call the engine to work out the interest the account earned over that period, deduct withholding tax, credit the net interest to the account, and return both the amount posted and the account's updated balance.

**Why this priority**: This is the entire purpose of the feature. Without a correct interest calculation and posting the account cannot pay interest, be reconciled, or be reported on. It is the minimum viable product on its own.

**Independent Test**: Call `post_interest(account, period)` for an account with a full daily balance history over the period and confirm the returned net interest equals the daily-compounded gross accrual (actual/360, full precision) floored to two decimal places less 15% withholding tax, that the tax withheld is reported separately, and that the account's updated balance equals its prior balance plus the net interest posted.

**Acceptance Scenarios**:

1. **Given** an account with a positive daily balance for every day of the period and a positive annual rate, **When** `post_interest(account, period)` is called, **Then** the engine returns the net interest posted, the withholding tax withheld, and an updated balance equal to the prior balance plus the net interest.
2. **Given** any valid account and period, **When** interest is computed, **Then** the gross interest is the result of compounding each day's balance at the daily rate `annual_rate / 360` at full precision across the period, floored to two decimal places, and the net interest is that gross figure less 15% withholding tax.
3. **Given** any valid account and period, **When** interest is posted, **Then** the account balance is credited with the net interest only (not the gross), and the tax withheld is reported as a separate amount alongside the net.

---

### User Story 2 - Report withholding tax separately from the credited interest (Priority: P2)

The institution must account for the withholding tax it deducts. Each posting must expose the tax withheld as its own figure so it can be remitted and reconciled, distinct from the net interest credited to the customer.

**Why this priority**: Correct tax reporting is a compliance and reconciliation requirement, but it depends on the interest calculation in User Story 1 and so is secondary to producing the posted figure.

**Independent Test**: For an account whose gross interest for the period is known, confirm the returned tax withheld equals 15% of the gross interest and that net interest plus tax withheld reconciles to the gross interest under the stated rounding.

**Acceptance Scenarios**:

1. **Given** a period with non-zero gross interest, **When** `post_interest(account, period)` is called, **Then** the returned tax withheld equals 15% of the gross interest and the net credited equals gross less tax.
2. **Given** a period with zero gross interest (for example a zero rate or zero balances throughout), **When** the function is called, **Then** both the net interest posted and the tax withheld are zero and the balance is unchanged.

---

### Edge Cases

- Zero annual rate: gross interest is zero, tax withheld is zero, net posted is zero, and the balance is unchanged.
- Zero balance on every day of the period: gross interest is zero and nothing is posted.
- Single-day period: the engine accrues one day of interest at the daily rate on that day's balance.
- Very small gross interest that floors to zero at two decimal places: net posted and tax withheld are zero because the floored gross is zero, and the balance is unchanged.
- Fractional remainder from flooring: the bank keeps the fractional remainder that the floor-to-two-decimal-places discards; it is not carried forward to the next period.

## Requirements *(mandatory)*

### Functional Requirements

- **FR-001**: The engine MUST accept a savings account carrying a daily balance for every day of the posting period, together with the account's annual interest rate, and a period, and MUST return the interest posted and the account's updated balance.
- **FR-002**: The engine MUST derive a daily interest rate from the annual rate using the actual/360 day-count convention, so the daily rate is `annual_rate / 360`.
- **FR-003**: The engine MUST accrue interest by compounding daily: each day's interest is computed on that day's accrual base, and each day's accrued interest joins the base for the following day's accrual within the same period.
- **FR-004**: Daily compounding MUST run at full precision; interest MUST NOT be rounded on a per-day basis.
- **FR-005**: The gross interest for the period MUST be the full-precision compounded accrual floored (truncated toward zero) to two decimal places. Rounding is applied once, at posting, not per day.
- **FR-006**: The engine MUST deduct withholding tax at 15% of the gross interest at each posting.
- **FR-007**: The engine MUST credit the account with the net interest (gross interest less withholding tax) only; the account balance MUST NOT be credited with the gross interest.
- **FR-008**: The engine MUST report the withholding tax withheld as a separate amount alongside the net interest posted.
- **FR-009**: The engine MUST return the net interest posted and the account's updated balance, where the updated balance equals the prior balance plus the net interest posted.
- **FR-010**: Where the gross interest floors to zero, the engine MUST post zero net interest and zero withholding tax and leave the balance unchanged.

### Key Entities *(include if feature involves data)*

- **Savings Account**: The account supplied to `post_interest`. Key attributes: a daily balance history covering every day of the posting period, the annual interest rate, and the current (prior) balance to be credited. Currency is KES.
- **Period**: The posting period over which interest is worked out, spanning a contiguous run of days each with a recorded balance.
- **Posting Result**: The value returned by `post_interest`. Key attributes: net interest posted, withholding tax withheld (reported separately), and the account's updated balance. Monetary amounts are held to two decimal places.

## Success Criteria *(mandatory)*

### Measurable Outcomes

- **SC-001**: For every valid account and period, the gross interest equals the daily-compounded accrual at `annual_rate / 360` computed at full precision and floored to two decimal places.
- **SC-002**: For every posting, the withholding tax withheld equals 15% of the gross interest.
- **SC-003**: For every posting, the net interest credited equals the gross interest less the withholding tax, and the account's updated balance equals its prior balance plus that net interest.
- **SC-004**: The account balance is never credited with the gross interest; only the net interest is credited.
- **SC-005**: The withholding tax is reported as a distinct amount alongside the net interest on every posting.
- **SC-006**: For a zero rate, all-zero balances, or a gross interest that floors to zero, the net posted and tax withheld are both zero and the balance is unchanged.

## Assumptions

- The daily rate is `annual_rate / 360` (actual/360), and each calendar day in the period accrues one day of interest.
- The daily compounding base on the first day of the period is the account's balance on that day; interest earned within the period compounds on subsequent days but is not credited to the account until posting. The credited net interest is added to the balance in a single posting at the end.
- Withholding tax is computed on the gross interest after the gross figure has been floored to two decimal places; the net credited is gross-less-tax. The tax amount itself is held to two decimal places. This ordering (floor gross, then apply 15%) is a reasonable default derived from the stakeholder's statement that the floored two-decimal figure is the gross and the net is gross less tax; it may be revised if the institution requires tax to be computed on the unfloored accrual.
- The withholding tax rate is fixed at 15%. Rate configuration or exemptions (for example tax-exempt account types) are out of scope for this specification.
- All days in the period carry a non-negative balance. Treatment of negative daily balances (for example an overdrawn savings account) is out of scope; the engine assumes a savings account that does not go negative.
- The fractional remainder discarded by flooring is retained by the bank and is not carried forward into the next period's accrual.
- The currency is Kenyan shilling (KES); monetary figures are held to two decimal places (shillings and cents).
- Inputs are already validated: the account carries a balance for every day of the period, the annual rate is non-negative, and the period is a valid contiguous range of days. Input validation and error handling for malformed inputs are out of scope.
- The interface is a single function `post_interest(account, period)` that returns the net interest posted and the updated balance (with the withholding tax reported alongside); persistence, presentation, tax remittance and downstream ledger entries are out of scope.
