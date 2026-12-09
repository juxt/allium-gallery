# Meridian loan schedule — requirements (prose)

The same policy as `meridian-schedule.allium`, written the way an engineer would after a good
interview. It is complete and clear. There is no command in this directory, or anywhere, that can
run against it. To check whether an implementation obeys it, a person re-reads both.

## Interest and amortisation

The loan uses **equal principal** amortisation. Each period repays the same principal amount, the
disbursed amount divided by the number of periods. Interest is charged on the **declining balance**:
each period's interest is the opening balance for that period times the monthly rate. Because the
principal is constant and the balance falls, the total instalment decreases over the term. This is
deliberately not the equal-instalment (EMI) method, where the instalment is constant and the
principal grows.

## Day-count

Interest uses the **30/360** convention: every month is treated as 30 days and the year as 360, so
the monthly rate is the annual rate times 30/360. This is not actual/365.

## Schedule mechanics

Each period's instalment is its principal plus its interest. The opening balance of the next period
is the opening balance of this one less the principal repaid. Over the whole schedule the principal
repaid sums to exactly the disbursed amount, and the final period closes the balance to exactly zero.

## Why this file cannot be a gate

Every statement above is a decision the interview surfaced. A capable model will read this and build
from it. But nothing downstream can act on it: there is no `check`, no `analyse`, no `monitor` that
takes this file. If a later change quietly switches to EMI, or to actual/365, or leaves a rounding
residual so the loan does not close, this document does not object. It cannot. That is the difference
the structured spec buys, and it is the whole of demo 7.
