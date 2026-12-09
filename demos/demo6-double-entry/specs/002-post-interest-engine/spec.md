# Feature Specification: Savings Interest Posting Engine

**Feature Branch**: `002-post-interest-engine`

**Created**: 2026-09-15

**Status**: Draft

**Input**: User description: "We're building the interest engine for our savings accounts. Given an account with a daily balance history over a period and an annual interest rate, work out the interest the account earns and post it. Build a function `post_interest(account, period)` that returns the interest posted and the account's updated balance."

## Clarifications

### Session 2026-09-15

- Q: How is interest computed from the daily balance history, and on which day-count basis? → A: Average daily balance method. Sum the daily balances over the period, divide by the number of days to get the average balance A; the daily rate is `annual_rate / 360` (actual/360), compounded across the N days of the period against the fixed average A.
- Q: What is the exact interest formula? → A: `A = (Σ daily balances) / N`; `interest = A × ((1 + annual_rate/360)^N − 1)`. The average is taken once; daily compounding lives in the `(1 + daily_rate)^N − 1` factor. It is not simple accrual `A × daily_rate × N`.
- Q: What currency, precision and rounding mode apply, and where? → A: Amounts are held to two decimal places (the minor unit). Rounding mode is round down (floor); the bank keeps the truncated fraction. Rounding is applied only to the final posted amounts, never to the average balance A or other intermediate values. Currency denomination is a default (shillings), not a policy decision.
- Q: Does posted interest capitalise, on what date, and is a zero posting recorded? → A: Posted interest capitalises into the account. Posting is quarterly on the anniversary of account opening (not calendar quarter-ends). The effective posting date is the anniversary/period-end date. Periods are half-open `[start, end)`: the posting day is excluded from the period it closes and included in the next period. A 0.00 posting is still recorded (zero balance or floor-to-zero gross is not skipped).
- Q: What is the withholding-tax rounding order and what does the function return? → A: 15% withholding tax applies. Floor gross to 2dp first; `tax = floor(0.15 × gross)` to 2dp; `net = gross − tax` (do not recompute net independently, so `net + tax == gross` exactly). The account is credited the net; tax withheld is reported separately, not added. The function exposes gross interest, tax withheld, net interest posted, the average daily balance used, the number of qualifying days, and the updated balance.

## User Scenarios & Testing *(mandatory)*

### User Story 1 - Post quarterly interest for a savings account (Priority: P1)

A savings operations user has an account that has reached a quarterly posting date. They provide the account and the posting period covering the quarter, and expect the engine to compute the interest earned over the period from the account's daily balance history, deduct withholding tax, credit the net interest to the account, and return a full breakdown of the posting: gross interest, tax withheld, net interest posted, the average daily balance used, the number of qualifying days, and the updated balance.

**Why this priority**: This is the entire purpose of the feature. Without a correct posting the account does not earn the interest it is owed, tax is not withheld correctly, and the account cannot be reconciled or audited. It is the minimum viable product on its own.

**Independent Test**: Call `post_interest(account, period)` with an account whose daily balance history spans the period and confirm the returned posting reports the average daily balance over the period, applies the average-daily-balance formula with actual/360 daily compounding, floors gross to two decimal places, withholds 15% tax (floored), credits the net, and returns an updated balance equal to the end-of-period balance plus the net interest.

**Acceptance Scenarios**:

1. **Given** an account with a daily balance history spanning the posting period and a positive annual interest rate, **When** `post_interest(account, period)` is called, **Then** the returned gross interest equals `A × ((1 + annual_rate/360)^N − 1)` floored to two decimal places, where `A` is the average of the daily balances over the period and `N` is the number of days in the period.
2. **Given** any posting, **When** interest is computed, **Then** withholding tax equals `0.15 × gross` floored to two decimal places, net equals `gross − tax`, and `net + tax` equals `gross` exactly.
3. **Given** any posting, **When** the posting completes, **Then** the updated balance equals the end-of-period balance plus the net interest, so the net interest capitalises into the account and forms part of the base going forward.
4. **Given** any posting, **When** the result is returned, **Then** it exposes gross interest, tax withheld, net interest posted, the average daily balance used, the number of qualifying days, and the updated balance, each amount held to two decimal places.

---

### User Story 2 - Post at the account-opening anniversary with half-open periods (Priority: P2)

Posting happens quarterly on the anniversary of account opening rather than on calendar quarter-ends, and the posting day must not be counted in two periods. The engine must treat the period as half-open so the boundary day is billed exactly once.

**Why this priority**: It ensures each day earns interest in exactly one period and that posting aligns to the account's own anniversary schedule, which is a correctness requirement, but it governs period boundaries rather than the core interest amount and so is secondary to producing a correct posting.

**Independent Test**: Provide two consecutive posting periods that share a boundary date and confirm the boundary day is included in the later period and excluded from the earlier one, so no day is counted twice and no day is skipped.

**Acceptance Scenarios**:

1. **Given** a posting period `[start, end)`, **When** the average daily balance is computed, **Then** the balances counted run from `start` up to but not including `end`, so the posting day (`end`) is excluded from the period it closes.
2. **Given** two consecutive quarterly periods that meet at a boundary date, **When** both are posted, **Then** the boundary date is included in the later period only, and every calendar day between the account's anniversaries is counted in exactly one period.
3. **Given** an account, **When** posting dates are determined, **Then** they fall on the quarterly anniversaries of the account-opening date, not on calendar quarter-ends.

---

### Edge Cases

- Average daily balance of zero across the whole period: gross, tax and net are all 0.00 and a 0.00 posting is still recorded (not skipped); the updated balance equals the end-of-period balance.
- Gross that floors to 0.00 for a small positive average balance: the posting is still recorded with zero net.
- Zero annual interest rate: the compounding factor is `(1 + 0)^N − 1 = 0`, so gross, tax and net are all 0.00 and a 0.00 posting is recorded.
- Sub-cent fractions on gross and on tax are truncated (floored), and the bank keeps the truncated fraction; the average balance A and the compounding factor are carried at full precision and floored only at the final amounts.
- A single-day period (`N = 1`): the compounding factor reduces to the one-day daily rate `annual_rate/360`, applied to that day's balance as the average.

## Requirements *(mandatory)*

### Functional Requirements

- **FR-001**: The engine MUST accept an account with a daily balance history and an annual interest rate, together with a posting period, and MUST return the interest posted and the account's updated balance.
- **FR-002**: The engine MUST compute the average daily balance `A` as the sum of the account's daily balances over the period divided by `N`, the number of days in the period. `A` MUST NOT be rounded; it is carried at full precision.
- **FR-003**: The engine MUST compute gross interest as `A × ((1 + annual_rate/360)^N − 1)`, using the actual/360 daily rate `annual_rate/360` compounded across the `N` days of the period against the fixed average `A`. It MUST NOT use simple accrual `A × (annual_rate/360) × N`.
- **FR-004**: The engine MUST round gross interest down (floor) to two decimal places. Rounding MUST apply only to the final posted amounts; intermediate values (including `A` and the compounding factor) MUST be carried at full precision.
- **FR-005**: The engine MUST withhold 15% tax on the gross interest. Tax withheld MUST be `0.15 × gross` floored to two decimal places, computed from the already-floored gross.
- **FR-006**: The engine MUST compute net interest as `gross − tax` by subtraction (not by recomputing net independently and not as `floor(gross × 0.85)`), so that `net + tax` equals `gross` exactly at two decimal places.
- **FR-007**: The engine MUST credit the net interest to the account so that it capitalises: the updated balance MUST equal the end-of-period balance plus the net interest posted. Tax withheld MUST be reported separately and MUST NOT be added to the account.
- **FR-008**: The posting effective date MUST be the account-opening anniversary that closes the period. Posting cadence is quarterly on the anniversary of account opening, not on calendar quarter-ends.
- **FR-009**: The posting period MUST be treated as half-open `[start, end)`: the days counted run from `start` up to but not including `end`, so the posting day (`end`) is excluded from the period it closes and included in the next period. No calendar day may be counted in more than one period, and no day between anniversaries may be skipped.
- **FR-010**: The engine MUST record a posting even when the computed amounts are zero. A zero average balance, a zero rate, or a gross that floors to 0.00 MUST produce a 0.00 posting (gross, tax and net all 0.00) rather than being skipped.
- **FR-011**: The returned posting MUST expose, at minimum, the gross interest, the tax withheld, the net interest posted, the average daily balance used, the number of qualifying days `N`, and the updated balance. Each monetary amount MUST be held to two decimal places.

### Key Entities *(include if feature involves data)*

- **Account**: The savings account supplied to `post_interest`. Key attributes: daily balance history (the balance held on each day), annual interest rate, account-opening date (which anchors the quarterly posting anniversaries), and the current balance. Amounts are held to two decimal places.
- **Period**: The posting period supplied to `post_interest`. A half-open range `[start, end)` whose `end` is the account-opening anniversary that closes the quarter. `N` is the number of days in the period.
- **Posting (result)**: The record returned by `post_interest`. Key attributes: gross interest, tax withheld, net interest posted, average daily balance used, number of qualifying days `N`, and the updated balance. Monetary amounts are held to two decimal places.

## Success Criteria *(mandatory)*

### Measurable Outcomes

- **SC-001**: For every posting, gross interest equals `A × ((1 + annual_rate/360)^N − 1)` floored to two decimal places, where `A` is the average of the daily balances over the half-open period and `N` is the number of days.
- **SC-002**: For every posting, tax withheld equals `0.15 × gross` floored to two decimal places, and net equals `gross − tax`, with `net + tax` equal to `gross` exactly.
- **SC-003**: For every posting, the updated balance equals the end-of-period balance plus the net interest posted (net interest capitalises; tax withheld is not added).
- **SC-004**: Every monetary figure returned is held to two decimal places, with sub-cent fractions truncated (floored), never rounded half-up or half-to-even.
- **SC-005**: Each calendar day between two consecutive account-opening anniversaries is counted in exactly one posting period, with the boundary day included in the later period only.
- **SC-006**: A posting is recorded for every period, including periods whose gross, tax and net all floor to 0.00 (zero balance or zero rate produces a recorded 0.00 posting, not a skipped one).
- **SC-007**: Every returned posting exposes the gross interest, tax withheld, net interest posted, average daily balance used, number of qualifying days, and updated balance.

## Assumptions

- The currency denomination is shillings, held at two decimal places (the minor unit). The stakeholder marked the denomination as a default rather than fixed policy; the two-decimal precision and floor rounding rule are fixed policy.
- The daily balance history supplied covers every day of the half-open period `[start, end)`, so `N` equals the count of those days and the average is well defined.
- Inputs are already validated: the account carries a complete daily balance history for the period, a non-negative annual rate, and a valid account-opening date; the period is a valid half-open range ending on the account-opening anniversary. Input validation and error handling for malformed accounts or periods are out of scope for this specification.
- The withholding-tax rate is fixed at 15% for this specification. If the statutory rate changes, the rate is a parameter to revise rather than a change to the posting logic.
- The interface is a single function `post_interest(account, period)` that returns the posting breakdown and updated balance; persistence, the general-ledger double-entry postings, presentation, and remittance of withheld tax to the authority are out of scope. (The double-entry balancing of the resulting ledger legs is governed separately by the JournalTransaction invariant.)
- "Qualifying days" is `N`, the number of days in the half-open posting period; all days in the period qualify unless a future policy excludes specific days.
