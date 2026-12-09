"""Step 1 of the demo: run the transfer workload and CAPTURE the execution traces as files you can
open and read. Step 2 (check-traces.sh) runs `allium monitor` on these files, so you can see exactly
what the monitor is given and what verdict it returns.

Two runs, identical application code, one deployment setting different:
  guarded.trace   — XFRFUN's lock ordering + row locks. The total must stay constant.
  unguarded.trace — no row locks (a misconfiguration). Concurrent transfers lose updates; total drifts.
"""
import sys, os
HERE = os.path.dirname(os.path.abspath(__file__))
sys.path.insert(0, HERE)
import transfers as T

T.N_ACCOUNTS = 4               # a few accounts + several workers => short, high-contention traces
TRACES = os.path.join(HERE, "traces")
os.makedirs(TRACES, exist_ok=True)


def write_trace(res, path, note):
    total0 = res["initial_total"]
    with open(path, "w") as f:
        f.write(f"# {note}\n")
        f.write(f"# One row per committed transfer. 'total' is the sum of every account balance after\n")
        f.write(f"# that transfer; 'conserved_total' is what it must always equal ({total0}).\n")
        f.write(f"# The monitor checks: total(period) == conserved_total(period) for every row.\n")
        for i, tot in enumerate(res["states"]):
            f.write(f"period={i} total={tot:.0f} conserved_total={total0:.0f}\n")


runs = [
    (True,  "guarded.trace",
     "GUARDED run: XFRFUN lock ordering + row locks. Money is conserved; total never moves."),
    (False, "unguarded.trace",
     "UNGUARDED run: no row locks (deployment misconfig). Lost updates make the total drift."),
]
for guarded, name, note in runs:
    r = T.run(guarded=guarded, n_workers=5, per_worker=3, amt=10, seed0=1)
    path = os.path.join(TRACES, name)
    write_trace(r, path, note)
    # worst divergence at ANY point, not just the end: lost updates can net out yet still corrupt
    # intermediate committed states, which is exactly what a live monitor would catch.
    worst = max((abs(s - r["initial_total"]) for s in r["states"]), default=0)
    print(f"captured demo/traces/{name}  "
          f"({r['n']} transfers, worst divergence from {r['initial_total']:.0f}: {worst:.0f})")

print("\nNext: read a trace, then monitor it.")
print("  cat demo/traces/unguarded.trace")
print("  ./check-traces.sh          # runs 'allium monitor' on both trace files")
