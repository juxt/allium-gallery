#!/usr/bin/env python3
"""Turn an implementation's schedule output into a monitorable trace.

This is the adapter between a running implementation and `monitor`. It reads the
schedule an implementation produced, as CSV rows

    period,opening_balance,interest,principal

on stdin, and writes a .trace: one row per period in the form `monitor` expects,
plus the two `given` lines. It derives the two fields the raw output does not carry:
  - rate_factor = interest / opening_balance  (the periodic rate the code actually used)
  - instalment  = interest + principal
and marks the final period is_last.

In production you would not go via CSV: you would instrument `generate_schedule`
itself to emit these rows as it runs, exactly as the Fineract traces were dumped
from Fineract's own execution. The CSV hop here just keeps the demo language-agnostic.

Usage:  python3 trace_from_impl.py <annual_rate> < impl_output.csv > out.trace
"""
import sys, re

annual_rate = sys.argv[1] if len(sys.argv) > 1 else "0.12"
rows = [l.strip() for l in sys.stdin if re.match(r'^\d+,', l.strip())]
out, disbursed = [], None
for i, l in enumerate(rows):
    period, opening, interest, principal = [x.strip() for x in l.split(',')]
    op, it, pr = float(opening), float(interest), float(principal)
    if disbursed is None:
        disbursed = op                      # the first opening balance is the disbursed principal
    rate_factor = round(it / op, 6) if op else 0
    out.append(f"period={period} instalment={it + pr:.2f} interest={it:.2f} "
               f"principal={pr:.2f} outstanding_start={op:.2f} "
               f"rate_factor={rate_factor} is_last={'T' if i == len(rows) - 1 else 'F'}")
out.append(f"given disbursed={disbursed:.2f}")
out.append(f"given annual_rate={annual_rate}")
sys.stdout.write("\n".join(out) + "\n")
