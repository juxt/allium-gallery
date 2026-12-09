#!/usr/bin/env python3
"""Generate traces for the penny-bug demo (F4), from the real COBOL arithmetic rule.

The mainframe's posting rule (the SYSTEM OF RECORD), verified against the source:
parse the amount string with NUMVAL into a COMP-2 (IEEE double), then MOVE it into
S9(10)V99 with no ROUNDED -> truncate toward zero at scale 2. That is `reference`.

Two candidate implementations are traced against that reference:
  faithful_port  reproduces the double-then-truncate rule  -> posted == reference
  correct_port   does the arithmetically correct thing (exact decimal) -> posted == entered

The monitor then checks two invariants:
  record_matches_entered : reference == entered  (FALSE on ~6% of inputs: the mainframe under-posts)
  port_matches_record    : posted == reference   (FALSE for correct_port: the rewrite diverges)

Deterministic; stdlib only. The divergence inputs below were found by scanning all
two-decimal values 0.01..50.00 (287 of 5000 diverge); these are real cases, not invented.
"""
import os
import math
from decimal import Decimal

HERE = os.path.dirname(os.path.abspath(__file__))
TRACES = os.path.join(HERE, "traces")

# A mix: some that diverge (0.29, 0.57, 0.58, 1.15, 2.03, 19.99) and some that don't (0.25, 1.00).
INPUTS = ["0.25", "0.29", "0.57", "0.58", "1.00", "1.15", "2.03", "19.99"]


def entered_cents(s):           # the true decimal intent
    return int((Decimal(s) * 100).to_integral_value())


def reference_cents(s):         # the mainframe: double then truncate toward zero
    return math.trunc(float(s) * 100)


def fmt(cents):
    return f"{cents / 100:.2f}"


def write(name, posted_of):
    os.makedirs(TRACES, exist_ok=True)
    path = os.path.join(TRACES, name + ".trace")
    with open(path, "w") as f:
        f.write(f"# {name}: entered = customer intent, reference = mainframe system of record\n")
        f.write("# (double-then-truncate), posted = this implementation's stored value.\n")
        for i, s in enumerate(INPUTS):
            e = entered_cents(s)
            r = reference_cents(s)
            p = posted_of(e, r)
            f.write(f"period={i} entered={fmt(e)} reference={fmt(r)} posted={fmt(p)}\n")
    return path


if __name__ == "__main__":
    diverge = [s for s in INPUTS if entered_cents(s) != reference_cents(s)]
    print(f"inputs: {INPUTS}")
    print(f"diverge (mainframe posts a penny low): {diverge}")
    p1 = write("faithful_port", lambda e, r: r)   # reproduces the quirk
    p2 = write("correct_port", lambda e, r: e)    # rounds correctly -> diverges from record
    for p in (p1, p2):
        print(f"  wrote {os.path.relpath(p, HERE)}")
