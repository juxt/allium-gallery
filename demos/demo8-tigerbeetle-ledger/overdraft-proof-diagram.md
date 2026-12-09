# TigerBeetle — proving the overdraft guard before any code runs

**Capability: design-time proof from guarded actions.** No running system, no trace. The spec
models each operation as a guarded action, and the checker proves a safety property holds across
every reachable state, or hands back a counterexample naming the action that breaks it.

TigerBeetle is a production double-entry accounting database. An account flagged
`debits_must_not_exceed_credits` must never have its debits exceed its credits. In Allium the
transfer operations are written as guarded actions: `post_single`, `create_pending`,
`post_pending`, `void_pending`, each with a `requires` guard and an `ensures` effect. The faithful
spec carries the real guard on the single-phase posting, `not would_overdraw(debit_account,
amount)`. The buggy spec is identical except that one guard line is deleted. Running `allium
analyse` (Z3-backed) takes every action in turn, assumes the bound holds before it, applies its
effect under its guard, and asks whether the bound can be false afterwards. On the faithful spec it
reports `prevent overdrawn` proved unreachable across all four actions, an inductive safety proof
over the behaviour, the kind of result a model checker gives. On the buggy spec it refutes it,
returning a minimal witness account with zero credits where the now-unguarded posting drives debits
past credits. That design-time verdict is the same finding TigerBeetle only learns at runtime, when
it rejects the identical transfer with `exceeds_credits`. The extra thing the proof buys, which no
trace could: it proves the two-phase pair (`post_pending`, `void_pending`) safe with no guard at
all, because moving an amount from pending to posted leaves the totals unchanged and voiding only
decreases them. Allium shows not just that the design is safe, but why.

```mermaid
graph TB
    SPEC["Guarded action post_single(t)<br/>requires ... and not would_overdraw(debit_account, amount)<br/>ensures debits_posted increases by amount"]

    SPEC --> FA1
    SPEC --> BU1

    subgraph FA["Faithful spec - guard present"]
      FA1["allium analyse, Z3, over all reachable states"]
      FA1 --> FA2["prevent overdrawn PROVED unreachable<br/>across post_single, create_pending,<br/>post_pending, void_pending"]
    end

    subgraph BU["Buggy spec - one guard line deleted"]
      BU1["allium analyse, Z3, over all reachable states"]
      BU1 --> BU2["overdrawn REACHABLE via post_single<br/>witness: an Account with credits = 0,<br/>where a debit pushes debits past credits"]
    end

    FA2 --> TB["the same rule TigerBeetle enforces at runtime:<br/>it accepts the guarded transfer and<br/>rejects the unguarded one with exceeds_credits"]
    BU2 --> TB

    classDef good fill:#e6f4ea,stroke:#137333,color:#0b3d1a;
    classDef bad fill:#fce8e6,stroke:#c5221f,color:#5f1512;
    classDef neutral fill:#eef1f5,stroke:#5f6368,color:#202124;
    class FA1,FA2 good;
    class BU1,BU2 bad;
    class SPEC,TB neutral;
```

Delete one guard and the checker fails the spec and hands you the account that breaks it, before a
line of code is written or a single transaction is run.
