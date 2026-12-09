#!/usr/bin/env python3
"""Generate the Meridian schedule traces: one correct, four mutated.

The Meridian policy (elicited in Part 1, the loan-schedule task):
  - equal principal: a constant P/n principal each period
  - declining-balance interest on the opening balance
  - 30/360 day-count, so the monthly factor is annual_rate * 30/360
  - the total instalment therefore DECREASES over the term

Numbers are chosen to land exactly on 2dp so the correct schedule has no
rounding noise; the point here is the gate, not the arithmetic.
"""
from decimal import Decimal, ROUND_HALF_UP
import os

DIR = os.path.dirname(os.path.abspath(__file__))
DISBURSED = Decimal("12000.00")
N = 12
ANNUAL = Decimal("0.12")
FACTOR = ANNUAL * 30 / 360          # 30/360 monthly factor = 0.01
Q = Decimal("0.01")

def r(x):
    return x.quantize(Q, rounding=ROUND_HALF_UP)

def row(p, instalment, interest, principal, opening, factor, last):
    return (f"period={p} instalment={r(instalment)} interest={r(interest)} "
            f"principal={r(principal)} outstanding_start={r(opening)} "
            f"rate_factor={factor} is_last={'T' if last else 'F'}")

def write(name, rows):
    body = "\n".join(rows) + "\n"
    body += f"given disbursed={DISBURSED}\ngiven annual_rate={ANNUAL}\n"
    with open(os.path.join(DIR, name), "w") as f:
        f.write(body)
    print("wrote", name)

def correct():
    rows, opening = [], DISBURSED
    principal = DISBURSED / N          # 1000.00, constant
    for p in range(N):
        interest = r(opening * FACTOR)
        rows.append(row(p, principal + interest, interest, principal, opening, FACTOR, p == N - 1))
        opening -= principal
    return rows

# M1: built the common default (equal instalment / EMI) instead of equal principal.
def equal_instalment():
    r_ = FACTOR
    emi = DISBURSED * r_ / (1 - (1 + r_) ** (-N))
    rows, opening = [], DISBURSED
    for p in range(N):
        interest = r(opening * FACTOR)
        principal = r(emi) - interest
        last = p == N - 1
        if last:                        # close it out honestly
            principal = opening
        rows.append(row(p, (interest + principal), interest, principal, opening, FACTOR, last))
        opening -= principal
    return rows

# M2: wrong day-count (actual/365 instead of 30/360). Principal stays equal.
def wrong_daycount():
    bad = ANNUAL * 30 / 365
    rows, opening = [], DISBURSED
    principal = DISBURSED / N
    for p in range(N):
        interest = r(opening * bad)
        rows.append(row(p, principal + interest, interest, principal, opening, bad, p == N - 1))
        opening -= principal
    return rows

# M3: final rounding not absorbed, loan does not close to zero.
def non_closing():
    rows, opening = [], DISBURSED
    principal = DISBURSED / N
    for p in range(N):
        interest = r(opening * FACTOR)
        prin = principal - Decimal("0.03") if p == N - 1 else principal
        rows.append(row(p, prin + interest, interest, prin, opening, FACTOR, p == N - 1))
        opening -= prin
    return rows

# M4: one principal off by a penny.
def penny_leak():
    rows, opening = [], DISBURSED
    principal = DISBURSED / N
    for p in range(N):
        interest = r(opening * FACTOR)
        prin = principal - Decimal("0.01") if p == 0 else principal
        rows.append(row(p, prin + interest, interest, prin, opening, FACTOR, p == N - 1))
        opening -= prin
    return rows

write("traces/meridian_correct.trace", correct())
write("traces/broken/equal_instalment.trace", equal_instalment())
write("traces/broken/wrong_daycount.trace", wrong_daycount())
write("traces/broken/non_closing.trace", non_closing())
write("traces/broken/penny_leak.trace", penny_leak())
