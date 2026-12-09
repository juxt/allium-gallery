# 38 — consistency checking (Elle/Adya, over a history)

`allium monitor <history.json> --model <model>` checks ONE observed history against a consistency model by
building the Adya dependency graph (ww/wr/rw edges over committed transactions) and looking for a cycle — the
Jepsen/Elle method. A single-history safety check, never a hyperproperty. Nothing here is hand-written; it is
whatever the binary says today.

A history is transactions grouping operations, each a read or write of a KEY at a VERSION (a write installs the
version; a read observed it — read-from and version order in one). Version 0 is the initial state.

```
allium monitor serializable-ok.json  --model serializable          # HOLDS
allium monitor write-skew.json        --model serializable          # VIOLATED (Cycle T1,T2 — two rw anti-deps)
allium monitor write-skew.json        --model read-committed        # HOLDS   (weaker: allows write skew)
allium monitor write-skew.json        --model causal                # HOLDS   (weaker)
allium monitor dirty-read.json        --model read-committed        # VIOLATED (DirtyRead — read an aborted write)
allium monitor stale-read.json        --model serializable          # HOLDS
allium monitor stale-read.json        --model strict-serializable   # VIOLATED (Cycle — real-time order broken)
allium monitor shadowed-read.json     --model causal                # VIOLATED (ShadowedRead — read-your-writes)
allium monitor write-skew-si.json     --model snapshot-isolation    # HOLDS   (SI permits write skew)
allium monitor write-skew-si.json     --model serializable          # VIOLATED (Cycle — serializability forbids it)
```

The point is the **hierarchy**: the SAME history gets different verdicts under different models, and the strength
ordering falls out — read-committed < causal < snapshot-isolation < serializable < strict-serializable.

- **write-skew** is legal under read-committed and causal but breaks serializability: the two transactions read a
  shared premise and each write a different key, forming a cycle of two read-write anti-dependencies.
- **stale-read** is serializable (a serial order T2-then-T1 explains it) but not strict-serializable: T1 finished
  before T2 began in real time, so T2 must see T1's write.
- **shadowed-read** is a read-your-writes violation caught by causal's shadowed-read side-condition (acyclicity
  alone would miss it, so a green causal verdict is not a false positive).

- **write-skew-si** is the defining case for **snapshot isolation**: the same disjoint-write skew that breaks
  serializability *holds* under SI, because SI checks snapshot reads plus first-committer-wins, not the anti-
  dependency cycle. It is exactly the anomaly the design-time confluence work (gallery 40) proves needs
  coordination — SI is the isolation level that lets it through, which is why proving invariant-confluence
  matters even when the store offers SI. SI uses the transactions' `start`/`end` timestamps (it needs a commit
  order); histories without them cannot be checked against it.
