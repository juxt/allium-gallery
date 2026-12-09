#!/usr/bin/env python3
"""Generate traces for the credit-score window demo (F1), modelling CRECUST.

CRECUST fires five credit agencies asynchronously, waits ONE fixed 3-second window
(each agency sleeps a random 1-3s), then harvests only the children that completed
(FETCH ANY ... NOSUSPEND). The stored score is the integer mean of the RESPONDERS,
and zero responders aborts customer creation. Verified in source:
  CRECUST.cbl:733 DELAY 3s | :749 FETCH ANY NOSUSPEND | :812 sum/responder_count | :774 zero-abort
  CRDTAGY1.cbl:110 random 1-3s delay | :201 random score 1-999

Which agencies land inside the 3s window is a timing race the real CICS scheduler
decides. Here we replay a fixed, representative spread of windows (5/3/2/1/0 responders)
so the demo is reproducible and covers the edge cases. For each window we emit three
candidate implementations:

  faithful       score = floor(sum / responders); create iff responders >= 1   (the COBOL rule)
  divide_by_5    score = floor(sum / 5)          ; create iff responders >= 1   (port bug: divisor = fan-out)
  timeout_error  create iff responders == 5 (any timeout fails the request)     (port bug: timeout = error)

stdlib only, no real sleeping, deterministic.
"""
import os

HERE = os.path.dirname(os.path.abspath(__file__))
TRACES = os.path.join(HERE, "traces")

# (label, scores that arrived within the 3-second window)
WINDOWS = [
    ("all five replied",  [500, 500, 500, 500, 500]),
    ("three replied",     [700, 650, 600]),
    ("two replied",       [800, 300]),
    ("two replied",       [401, 402]),
    ("one replied",       [900]),
    ("none replied",      []),
]


def faithful(scores):
    n = len(scores); tot = sum(scores)
    stored = tot // n if n else 0
    return n, tot, stored, (n >= 1)


def divide_by_5(scores):
    n = len(scores); tot = sum(scores)
    stored = tot // 5                      # bug: divide by the fan-out, not the responders
    return n, tot, stored, (n >= 1)


def timeout_error(scores):
    n = len(scores); tot = sum(scores)
    created = (n == 5)                     # bug: any timeout fails the whole request
    stored = (tot // n if n else 0) if created else 0
    return n, tot, stored, created


def write(name, project):
    os.makedirs(TRACES, exist_ok=True)
    path = os.path.join(TRACES, name + ".trace")
    with open(path, "w") as f:
        f.write(f"# {name}: one row per create-customer attempt.\n")
        f.write("# responders = agencies replying within the 3s window; total_score = their sum;\n")
        f.write("# stored_score = this implementation's credit score; created = was the customer made.\n")
        for i, (label, scores) in enumerate(WINDOWS):
            n, tot, stored, created = project(scores)
            f.write(f"period={i} responders={n} total_score={tot} "
                    f"stored_score={stored} created={str(created).lower()}\n")
    return path


if __name__ == "__main__":
    for name, project in (("faithful", faithful),
                          ("divide_by_5", divide_by_5),
                          ("timeout_error", timeout_error)):
        path = write(name, project)
        print(f"wrote {os.path.relpath(path, HERE)}")
