# 39 — the coordination surface, from the frames

`allium analyse` folds in a design-time coordination analysis alongside preservation: reading each action's
FRAME (its read/write footprint), it reports, *before any code runs*, where concurrency can bite. If no two
actions can interfere with an invariant, the component is safe to run coordination-free. These are advisory
diagnostics, so they inform the design without failing the gate.

Nothing here is hand-written; it is whatever the binary says today. With the Z3 build the verdict is the
*semantic* one (gallery 40): whether a concurrent merge can actually break an invariant. Without Z3 it falls
back to the *structural* anomaly surface: whether two actions conflict across distinct keys at all.

```
allium analyse coordination-free.allium
  -> [schedule-independent] every action pair commutes; any interleaving converges — safe coordination-free

allium analyse write-skew-risk.allium
  -> [coordination-required] concurrent `go_off` ∥ `go_off` can break invariant `coverage` (each preserves it alone)
```

The distinction that makes it precise: two operations on the *same* key always need ordinary per-key ordering,
that is not an anomaly. A concern is only raised when actions interfere with the two instances' entity arguments
taken **distinct** — a genuine cross-key hazard. `credit`/`debit` touch only their own account, so distinct
accounts never interfere, and the component reads as coordination-free. `go_off` reads *another* doctor's
`on_call`, so two go-offs on different doctors each read what the other writes, and the coverage rule can drop to
zero. Same shape as the shared-overdraft frame in gallery 37, decided precisely in gallery 40.

This is the design-time dual of the runtime consistency check (gallery 38). Jepsen and Elle can only tell you
what a *deployment* did last night; this tells you what the *design* permits, and where coordination is needed,
from the spec alone.
