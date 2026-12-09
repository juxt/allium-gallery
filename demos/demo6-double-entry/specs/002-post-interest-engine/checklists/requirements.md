# Specification Quality Checklist: Savings Interest Posting Engine

**Purpose**: Validate specification completeness and quality before proceeding to planning
**Created**: 2026-09-15
**Feature**: [spec.md](../spec.md)

## Content Quality

- [x] No implementation details (languages, frameworks, APIs)
- [x] Focused on user value and business needs
- [x] Written for non-technical stakeholders
- [x] All mandatory sections completed

## Requirement Completeness

- [x] No [NEEDS CLARIFICATION] markers remain
- [x] Requirements are testable and unambiguous
- [x] Success criteria are measurable
- [x] Success criteria are technology-agnostic (no implementation details)
- [x] All acceptance scenarios are defined
- [x] Edge cases are identified
- [x] Scope is clearly bounded
- [x] Dependencies and assumptions identified

## Feature Readiness

- [x] All functional requirements have clear acceptance criteria
- [x] User scenarios cover primary flows
- [x] Feature meets measurable outcomes defined in Success Criteria
- [x] No implementation details leak into specification

## Notes

- Five material policy decisions were resolved directly with the stakeholder because none could be reliably inferred and each had several plausible answers: (1) interest method (average daily balance held fixed, not per-day simple accrual); (2) exact formula and day-count (`A × ((1 + annual_rate/360)^N − 1)`, actual/360, daily compounding of the rate over N days against the fixed average); (3) rounding (two decimal places, floor/truncate, applied only to final amounts); (4) posting semantics (net capitalises into the account, quarterly on the account-opening anniversary, half-open periods `[start, end)`, a 0.00 posting still recorded); (5) withholding tax and return shape (15% tax, floor gross then floor tax then net by subtraction so `net + tax == gross`, and the result exposes gross/tax/net plus average balance and qualifying days).
- The prior draft of this spec described a different (incorrect) computation method (per-day compounding on each day's balance). It has been replaced with the average-daily-balance method the stakeholder specified, and the quarterly-anniversary cadence, exact tax rounding order, recorded 0.00 posting, and full return shape have been added.
- The currency denomination (shillings) is a stakeholder-marked default rather than fixed policy; the two-decimal precision and floor rounding are fixed policy. Recorded in Assumptions.
- Items marked incomplete require spec updates before /clarify or /plan. All items currently pass.
