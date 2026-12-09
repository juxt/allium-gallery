#!/usr/bin/env python3
"""Generate execution traces for the four money-debit paths of IBM Bank of Z.

This is a FAITHFUL MODEL of the four paths, not the CICS/DB2 binary (which runs
only on z/OS). The modelled behaviour is verified against the real source:

  payment   CICS DBCRFUN, gated COMM-FACILTYPE = 496   DBCRFUN.cbl:344  -> rejects a debit that would go below zero
  teller    CICS DBCRFUN, FACILTYPE <> 496             (no funds check)
  transfer  CICS XFRFUN FROM-leg                        XFRFUN.cbl:986   (unconditional subtract)
  ims       IMS  IBTRAN withdrawal                       IBTRAN.cbl:341   (unconditional subtract)

Every path runs the SAME workload against the SAME opening balance, so the only
difference in the traces is the guard. `allium monitor` then checks the single
obligation `no_overdraft` (available must not fall below zero) against each
trace: it holds on payment and fails on teller, transfer and ims.

Deterministic by design (no randomness) so the demo reproduces exactly.
"""
import os

HERE = os.path.dirname(os.path.abspath(__file__))
TRACES = os.path.join(HERE, "traces")

OPENING = 500
WORKLOAD = [100, 250, 150, 300]   # the final debit would take the balance below zero

GUARDED = {"payment"}             # only the FACILTYPE=496 path checks funds
PATHS = ["payment", "teller", "transfer", "ims"]


def run(route):
    """Replay the workload on one path; return the COMMITTED debits as rows."""
    bal = OPENING
    rows = []
    for amt in WORKLOAD:
        after = bal - amt
        if route in GUARDED and after < 0:
            continue                 # the guard rejects it; nothing commits
        rows.append((amt, bal, after))
        bal = after
    return rows


def write(route, rows):
    os.makedirs(TRACES, exist_ok=True)
    path = os.path.join(TRACES, route + ".trace")
    guard = "floor enforced (FACILTYPE=496)" if route in GUARDED else "NO funds check"
    with open(path, "w") as f:
        f.write(f"# {route} path: {guard}. One row per COMMITTED debit.\n")
        f.write("# column keys map to the spec observables: amount, avail_before, avail_after.\n")
        for i, (amt, before, after) in enumerate(rows):
            f.write(f"period={i} route={route} amount={amt} "
                    f"avail_before={before} avail_after={after}\n")
    return path


if __name__ == "__main__":
    for route in PATHS:
        rows = run(route)
        path = write(route, rows)
        breached = any(after < 0 for _, _, after in rows)
        print(f"{route:9s} {len(rows)} committed debit(s), floor breached: {str(breached):5s}"
              f" -> {os.path.relpath(path, HERE)}")
