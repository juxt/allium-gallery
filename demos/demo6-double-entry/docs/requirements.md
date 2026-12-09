# Requirements — Payment Allocation

## Overview

This catalog specifies `allocate_payment(payment, loan)` for the loan servicing system. When a
borrower pays, the function applies the money across what the borrower currently owes on the loan
and returns how the payment was applied together with the loan's updated balances.

A loan can have several instalments outstanding. Each instalment has four components: penalties,
fees, interest and principal. All policy decisions below were confirmed with the stakeholder, as
the source brief left them unspecified.

Source note: no `docs/vision.md` exists. The catalog is derived from the feature brief plus five
stakeholder clarifications covering allocation order, partial payments, overpayment, monetary
precision and interaction with existing credit.

## Functional Requirements

| ID     | Title                          | User Story                                                                                                                                                            | Priority | Status |
|--------|--------------------------------|----------------------------------------------------------------------------------------------------------------------------------------------------------------------|----------|--------|
| FR-001 | Allocate payment across instalments oldest first | As a loan servicer, I want a payment applied to the oldest outstanding instalment first and only moved to the next once the oldest is fully cleared, so that arrears are settled in age order. | High     | Open   |
| FR-002 | Apply components in fixed order | As a loan servicer, I want each instalment's money applied in the order fees, then penalties, then interest, then principal, so that charges are recovered before principal. | High     | Open   |
| FR-003 | Apply partial payment to current bucket | As a loan servicer, I want a payment that cannot clear the bucket it reaches to reduce that bucket and stop, leaving the remainder outstanding, so that funds are never held or rejected for being partial. | High     | Open   |
| FR-004 | Hold overpayment as unallocated credit | As a loan servicer, I want any amount left after all outstanding instalments are cleared held as an unallocated credit balance on the loan, so that excess is retained rather than refunded or applied to principal early. | High     | Open   |
| FR-005 | Reject negative payment | As a loan servicer, I want a negative payment amount rejected with an error, so that invalid inputs cannot corrupt loan balances. | High     | Open   |
| FR-006 | Record zero payment as no-op transaction | As a loan servicer, I want a zero payment to change no balances yet still record a zero-value allocation transaction, so that the event is auditable and not silently dropped. | Medium   | Open   |
| FR-007 | Return allocation breakdown and updated balances | As a loan servicer, I want the function to return how the payment was applied per instalment and component plus the loan's updated balances, so that the outcome can be posted and audited. | High     | Open   |
| FR-008 | Leave existing credit untouched | As a loan servicer, I want an incoming payment allocated on its own amount without merging any pre-existing unallocated credit, so that the two mechanisms stay separate. | Medium   | Open   |

## Non-Functional Requirements

| ID      | Title                     | Requirement                                                                                                                                  | Category    | Priority | Status |
|---------|---------------------------|----------------------------------------------------------------------------------------------------------------------------------------------|-------------|----------|--------|
| NFR-001 | Monetary precision        | All amounts must be held and returned to exactly 3 decimal places (BHD fils).                                                                 | Correctness | High     | Open   |
| NFR-002 | Rounding method           | Any rounding to the 3-decimal-place minor unit must use round-half-up.                                                                        | Correctness | High     | Open   |
| NFR-003 | Conservation of value     | The sum of all amounts allocated to components plus any unallocated credit created must equal the input payment amount, to 3 decimal places.  | Correctness | High     | Open   |
| NFR-004 | No proportional splitting | A single component bucket must be filled strictly in sequence and never split proportionally across buckets or across instalments.            | Correctness | High     | Open   |

## Constraints

| ID    | Title                        | Constraint                                                                                                                               | Category  | Priority | Status |
|-------|------------------------------|-----------------------------------------------------------------------------------------------------------------------------------------|-----------|----------|--------|
| C-001 | Currency denomination        | The loan is denominated in Bahraini dinar (BHD), a 3-decimal-place currency; allocation must operate in this unit.                       | Technical | High     | Open   |
| C-002 | Fixed component order        | The within-instalment priority order is fixed as fees, penalties, interest, principal, and is not configurable per loan.                 | Business  | High     | Open   |
| C-003 | No early principal reduction | Overpayment must not reduce outstanding principal early and must not be auto-refunded; it is held as unallocated credit only.            | Business  | High     | Open   |
| C-004 | Credit discharge trigger     | Existing unallocated credit is applied automatically only when the next instalment falls due, not during an ad-hoc `allocate_payment` call. | Business  | High     | Open   |
| C-005 | Concurrent credit and payment ordering | If a credit discharge coincides with an incoming payment, the incoming payment is allocated first, then credit is applied to whatever remains due. | Technical | Low      | Open   |

## Notes

- C-005 records the stakeholder's stated default for the rare case where a same-moment credit
  discharge and an incoming payment coincide. It was flagged as a default rather than firm policy;
  confirm before implementation if that path is exercised.
- No conflicts were found between requirements during validation.
