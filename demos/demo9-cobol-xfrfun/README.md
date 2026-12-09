# Reverse-engineering real COBOL, and monitoring it live

This demo tells one story in three moves, on a real mainframe banking program:

1. **A spec distilled from real COBOL.** We took IBM Bank of Z's funds-transfer program `XFRFUN.cbl`
   (CICS, DB2, ~2,000 lines) and distilled a behavioural Allium specification from it.
2. **What the analysis surfaced.** Reverse-engineering pulled out load-bearing behaviour that lives
   nowhere in any document, including a subtle deadlock-retry asymmetry.
3. **The spec catching a live issue.** The distilled conservation invariant, run as a monitor against
   a transfer system under real concurrent load, catches money being lost, and passes the correctly
   configured system.

## What is real, and what is not

- `source/XFRFUN.cbl` is the genuine IBM Bank of Z program (`github.com/IBM/Bank-of-Z`), unmodified,
  with the copybooks it uses under `source/copy/`. It is CICS + embedded DB2 SQL, so it runs only on
  z/OS with CICS and DB2; it cannot be executed off-platform, which is why the whole source project is
  not included (there is nothing runnable in it here).
- `spec/xfrfun.allium` was distilled from that source.
- The live demo in `demo/` runs a **faithful reproduction** of XFRFUN's transfer logic (the two
  balance columns, debit-from/credit-to, the lower-account-number-first lock ordering) under real
  concurrency against a real PostgreSQL database. It is not the CICS binary. The monitor, though, is
  platform-agnostic: it reads execution traces, so against the real system you would feed it the
  transaction traces CICS and DB2 already log and run the identical check.

## Prerequisites

- A v4-capable `allium` binary (`allium --version` should list language version 4). If it is not on
  your PATH, set `ALLIUM=/path/to/allium` before running.
- A running Docker runtime (OrbStack is fine) and Python 3. The `start-demo.sh` / `stop-demo.sh`
  scripts handle the PostgreSQL container and the Python environment for you.

## Move 1 — the source and the distilled spec

Show the program, then the spec, then that the checker actually verifies the spec.

```sh
# the real COBOL (2,000 lines of CICS/DB2 funds-transfer)
less source/XFRFUN.cbl

# the distilled behavioural spec (small on purpose: the load-bearing behaviour, not a transcription)
less spec/xfrfun.allium

# the checker verifies the spec's value invariant
allium analyse spec/xfrfun.allium
```

`analyse` reports `Checked 1 invariant ... Linear-arithmetic tier: columns_move_together`. That
invariant is a value property (both balance columns always move together, by the transfer amount); it
catches a posting that touches one column but not the other, which is why it is a floor on correctness
rather than a restatement of the code.

## Move 2 — what reverse-engineering surfaced

`FINDINGS.md` is the six findings from reading XFRFUN, each mapped to a line in `source/XFRFUN.cbl`:
the lock-ordering deadlock-avoidance strategy, its hidden dependence on a single hard-coded sort code,
the asymmetric DB2 deadlock retry (the TO leg retries, the FROM leg does not), two divergent deadlock
code paths, a magic-number dependency, and the documented no-overdraft rule. None of these are in any
document; all of them matter for anyone modernising the program.

## Move 3 — the spec catching a live issue in traces

This runs in two visible steps: first capture the execution traces to files you can open and read,
then run `allium monitor` on those files. `start-demo.sh` brings up everything required (a throwaway
PostgreSQL via Docker/OrbStack, a Python venv with the database driver, and a v4 `allium`);
`stop-demo.sh` tears it down.

```sh
./start-demo.sh                          # bring up the environment

# STEP 1 — run the workload and capture the traces as files
./.venv/bin/python demo/capture_traces.py
cat demo/traces/unguarded.trace          # this is exactly what the monitor will read

# STEP 2 — run 'allium monitor' on the trace files and see the verdicts
./check-traces.sh

./stop-demo.sh                           # tear everything down
```

If `allium` is not on your PATH, `export ALLIUM=/path/to/allium` once and every step picks it up.

Each trace is a short list of committed states, one row per transfer, recording the total balance
across all accounts and the value it must stay at:

```
# GUARDED run: ... Money is conserved; total never moves.
period=0 total=4000 conserved_total=4000
period=1 total=4000 conserved_total=4000
...
```

`check-traces.sh` prints each trace and the monitor's verdict on it. The guarded trace holds
(`"ok": true`); the unguarded trace drifts and the monitor flags the first divergent state with a
witness, for example `[p=p1] total(p) = conserved_total(p) (4010 vs 4000)`. Note the unguarded run can
even end back at 4000 while intermediate states were corrupt: the monitor catches the transient
inconsistency a final-balance check would miss.

The application code is identical between the two runs; the only difference is a deployment setting.
One distilled invariant, checked against the running system, catches a consistency failure that no
code review would find, because the fault is not in the code, it is in the deployment, and it only
appears under load. It also shows the lock ordering in XFRFUN is load-bearing: with it, clean; without
it, corrupt.

## Honest scope

The live demo shows a configuration-induced consistency break caught by monitoring, on a faithful
reproduction of the transfer logic. It is not a claim that the shipped XFRFUN loses money; the shipped
code has the ordering and conserves. The deadlock-retry asymmetry from `FINDINGS.md` is an availability
property (some transfers failing rather than money being lost) and is not exercised by this
conservation demo. What the demo proves is precise and real: a small distilled invariant, monitored
against a running system, catches a consistency failure under concurrent load, and the safeguard the
original code relies on is demonstrably load-bearing.

## Files

```
source/XFRFUN.cbl        the real IBM Bank of Z funds-transfer program (unmodified)
source/copy/*.cpy        the copybooks it uses (ACCOUNT, SORTCODE, PROCTRAN)
spec/xfrfun.allium       the behavioural spec distilled from the source
FINDINGS.md              the six reverse-engineering findings, mapped to code lines
start-demo.sh            bring up the demo environment (Docker PostgreSQL + Python venv)
stop-demo.sh             tear it all down (add --clean to remove the venv too)
check-traces.sh          STEP 2: run 'allium monitor' on the captured trace files, show verdicts
demo/transfers.py        faithful reproduction of the transfer logic + real concurrency
demo/capture_traces.py   STEP 1: run the workload, write demo/traces/*.trace
demo/conservation.allium the conservation invariant, as a runtime monitor
demo/traces/*.trace      the captured execution traces the monitor reads (regenerated by step 1)
```
