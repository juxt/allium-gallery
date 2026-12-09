# demo17 — the funds check that lives on one money path of four

**The story.** Distilling one obligation from the real IBM Bank of Z source — *a committed debit must
not leave an account's available balance below zero* — shows that the code enforces it on **one of its
four money-moving paths**. A modernisation to Java that unifies these into a single `withdraw()` either
adds the guard everywhere (rejecting transactions the mainframe allows) or drops it from the one path
that has it (an overdraft hole). Either way behaviour changes silently. The spec makes the decision
explicit before a line is rewritten.

## What the demo shows, in two beats

1. **Design time — `allium analyse spec/overdraft.allium`.** The checker reports that `no_overdraft`
   is **NOT entailed** by the money-movement invariant (`debit_applied`): the arithmetic of moving money
   does not imply the floor, so the floor must be *separately guarded*. That is the finding — the floor
   is an independent obligation, not a consequence of the posting logic.
2. **Runtime — `allium monitor spec/overdraft.allium traces/<route>.trace`.** The same one obligation,
   checked against each path's trace: it **holds on `payment`** and **fails on `teller`, `transfer`,
   `ims`**, each with a named witness row (`avail_after = -300`). `debit_applied` holds on *all four*, so
   the money arithmetic is correct everywhere; it is specifically the floor that three paths breach.

Run it:

```
python3 generate_traces.py      # produce the four route traces
./check.sh                      # analyse (beat 1) + monitor each route (beat 2)
```

## Where this is in the real code (verified)

| path | program | funds check? | evidence |
|------|---------|--------------|----------|
| payment | CICS `DBCRFUN` (FACILTYPE=496) | yes — reject if available would go < 0 | `DBCRFUN.cbl:344` `IF WS-DIFFERENCE < 0 AND COMM-FACILTYPE = 496` |
| teller | CICS `DBCRFUN` (FACILTYPE ≠ 496) | no | same program, guard gated off |
| transfer | CICS `XFRFUN` FROM-leg | no | `XFRFUN.cbl:986` unconditional `COMPUTE avail = avail - amount` |
| ims | IMS `IBTRAN` withdrawal | no | `IBTRAN.cbl:341` unconditional `COMPUTE balance = balance - amount` |

The real rule is not "withdrawals check funds"; it is "API-originated payments check funds, everything
else can go arbitrarily negative", encoded in an undocumented magic `496` plus the customer-ID routing
fork. Note also: the floor the payment path enforces is **zero**; `ACCOUNT-OVERDRAFT-LIMIT` is read and
written but never used in the check — a moderniser would plausibly wire it up and change behaviour again.
The excerpts are in `source/evidence.cbl`.

## Honest scope

`generate_traces.py` is a **faithful model** of the four paths, not the CICS/DB2 binary (Bank of Z runs
only on z/OS — see demo9). So the *traces* demonstrate the behaviour the source structure implies; they
do not independently prove the CICS binary. What carries the real-code weight here is beat 1 and the
source verification above: the guard genuinely exists on only the `496` path. Beat 2 makes it tangible and
is exactly the check you would run against real `PROCTRAN` traces (with a `route`/`facility` field) if a
z/OS or ZD&T environment were available — swap the trace source, keep the spec and the monitor.

The spec is a **floor, not a ceiling**: it pins the money movement and the overdraft floor, and is silent
about the rest (routing, atomicity, abend handling). The sibling findings are demos 18 and 19
(the penny bug, the credit-score window).
