# Demo 8 — TigerBeetle, transcribed into Allium

Talk line: "We took the documented invariants of a production accounting database, wrote them in Allium, and got the same findings back. Allium proves at design time what TigerBeetle enforces at runtime."

TigerBeetle is a production double-entry accounting database. This demo takes its documented behavioural spec, transcribes it faithfully into one Allium component, and shows the checker reproduces TigerBeetle's own findings: both balance bounds, two-phase resolve-once, and conservation. Where TigerBeetle rejects a transfer at runtime with an error, Allium proves the same rule can never be broken, or, on a spec with the guard removed, refutes it with a concrete counterexample.

## What "the original" is, and what we run against

Unlike the TLA+ bank demo, there is no formal TigerBeetle spec to run side by side. TigerBeetle's behavioural spec is (a) the documented entity schemas and invariants on `docs.tigerbeetle.com`, (b) thousands of always-on in-code assertions, and (c) the VOPR deterministic simulator. All of it is Zig, the production database itself. So the "original" we compare against is two things: the documented invariants, transcribed in `original.tigerbeetle-invariants.md`, and the running database, which we exercise through its REPL to show it produces the same accept and reject decisions.

That makes the parity claim sharper than a model-to-model comparison. Allium proves the rule at design time; TigerBeetle enforces the identical rule at runtime; the finding is the same.

## The transcription

`Ledger.allium` is the faithful rendering. `Account` and `Transfer` are entities with their documented attributes, the balance-bound flags are the real bitfield names, the two-phase lifecycle is `create_pending` then `post_pending` or `void_pending`, and the invariants are `prevent`ed faults with their guards. `original.tigerbeetle-invariants.md` is the documented spec it transcribes, cited from the official docs.

## What we can now infer at design time

The earlier checker reasoned about one snapshot. Given the invariants, it could tell you whether they were mutually consistent, whether one was entailed by the others, whether the arithmetic was satisfiable. Useful, but it never looked at the operations. It read the balance bounds as static facts and asked only "can these hold together," not "can the transfers this component defines ever break them." So it could not distinguish a correctly guarded ledger from one missing a guard. Both have consistent invariants. The buggy spec passed silently, which is exactly what you saw before this build: no error, no witness, nothing.

The Z3-backed pass reasons about the state machine. For each `prevent`ed fault it takes every action in turn, `post_single`, `create_pending`, `post_pending`, `void_pending`, assumes the bounds hold before the action, applies the action's effect under its guard, and asks Z3 whether the bound can be false afterwards. Two outcomes, both new:

- **Proof.** If no action can reach the fault, the bound is preserved by every operation and the checker reports it proved unreachable across all four actions. That is an inductive safety argument over the behaviour, the class of result a model checker like TLA+ gives, not a consistency check on a snapshot. It is the design-time equivalent of what TigerBeetle only learns at runtime when it rejects a transfer.
- **Refutation with a witness.** If some action can reach the fault, Z3 returns the minimal state that does it. Delete `post_single`'s overdraft guard and the checker hands you a concrete account, zero credits, where the unguarded posting drives debits past credits, and fails the gate. The previous checker gave you nothing here.

The sharpest thing this buys, which no snapshot check could ever produce, is a proof of *why* a safe design is safe. Overdraft and overcredit are proved for `post_pending` and `void_pending` with no guard at all: moving an amount from pending to posted leaves `debits_pending + debits_posted` unchanged, and voiding only decreases it, so the two-phase resolution cannot breach either bound by arithmetic alone. The checker does not just confirm a guard is present, it shows the guard is unnecessary there and explains the algebra. That is design-time knowledge you would otherwise only get from a human reading the code very carefully, or from a runtime assertion that never fires.

One honest bound. The pass checks that each action preserves the bounds (the inductive step) from a well-formed starting state. The two-phase resolve-once property and conservation are still carried behaviourally and by the runtime monitor, as the table notes, not by this proof.

## The differential — TigerBeetle finding ↔ Allium verdict

| TigerBeetle documented invariant | Allium construct | Allium verdict | Bug variant → caught | TB runtime error |
|---|---|---|---|---|
| `debits_must_not_exceed_credits` | `prevent overdrawn` + guard on the posting actions | **Proved** across all four actions (guard-free on the two-phase pair) | drop the guard → **Refuted** with a witness account | `exceeds_credits` |
| `credits_must_not_exceed_debits` | `prevent overcredited` + symmetric guard | **Proved** across all four actions | drop the guard → **Refuted** with a witness | `exceeds_debits` |
| two-phase resolve-once | `not resolved(t)` guard + set-once `resolved(t) = true` | **Encoded, behavioural** (a double-resolve is rejected, as TigerBeetle rejects it) | see honest bounds | `pending_transfer_already_posted` / `_voided` |
| conservation of value | matched debit/credit postings (design time) + `books_dont_balance` monitor (runtime) | **Structural + Monitored** | a one-sided posting is structurally excluded and the monitor catches it | (safety concept) |

The nicest result is that overdraft and overcredit are proved **guard-free** for `post_pending` and `void_pending`: moving an amount from pending to posted leaves `debits_pending + debits_posted` unchanged, and voiding only decreases it, so the two-phase resolution preserves both bounds by arithmetic alone. Allium shows *why* two-phase is safe, not just that it is.

## Run — Allium

Needs a Z3-enabled build. The `prevent`-fault prove/refute pass is compiled in ONLY when the CLI is built with `--features z3-solver`, which requires a system libz3 (`brew install z3`). The default and released builds do NOT include it: on those, both specs return only the `vacuous-component` advisory and the buggy spec passes, so this demo silently fails to demonstrate anything. Build the right binary with:

```
# from the v4 branch, built with the z3 feature (the pass lives here):
cargo build --release -p allium-cli --features z3-solver
```

This was run with a build where `allium --version` reports `allium 3.6.0 (language versions: 1, 2, 3, 4)`. Each spec's first line is `-- allium: 4` so the CLI routes it to the v4 checker (without the marker it silently falls back to the v3 parser). `analyse` emits JSON. The faithful spec proves both bounds and passes the gate (exit 0); its only diagnostics are the two proofs and an advisory that the component declares no objective:

```
allium analyse Ledger.allium      # exit 0
# INFO prevent overdrawn:    proved unreachable across post_single, create_pending, post_pending, void_pending
# INFO prevent overcredited: proved unreachable across post_single, create_pending, post_pending, void_pending
# INFO vacuous-component: `Ledger` sets invariants but no objective   (advisory, does not fail the gate)
```

The buggy spec drops only `post_single`'s overdraft guard. The checker refutes it and fails the gate (exit 1), the design-time equivalent of TigerBeetle's `exceeds_credits`:

```
allium analyse Ledger.buggy.allium      # exit 1
# ERROR prevent overdrawn: REACHABLE via post_single — counterexample: witness Account with credits_pending=0, credits_posted=0, debits_pending=0, debits_posted=0
# INFO  prevent overcredited: proved unreachable across post_single, create_pending, post_pending, void_pending
```

The witness is Z3's minimal model: a flagged account with zero credits, where the now-unguarded posting drives its debits above its zero credit limit. `overcredited` still proves, because only the debit-side guard was removed. To pull just the balance-bound verdicts out of the JSON:

```
allium analyse Ledger.allium | python3 -c "import sys,json;[print(d['severity'].upper(),d['message']) for d in json.load(sys.stdin)['diagnostics'] if d['code'].startswith('prevent-')]"
```

- KEY LINE: "The faithful spec passes. Delete one guard and the checker fails it, and hands you the account that breaks it."

## Run — the original TigerBeetle

`./run-original.sh` does the whole thing in one command: it fetches the single TigerBeetle binary if needed, formats and starts a one-replica cluster, runs the scenario, and stops the server. The steps, and the real output captured against **TigerBeetle 0.17.9**, are below.

Fetch and start a one-replica cluster:

```
curl -Lo tigerbeetle.zip https://mac.tigerbeetle.com && unzip tigerbeetle.zip
./tigerbeetle format --cluster=0 --replica=0 --replica-count=1 ./0_0.tigerbeetle
./tigerbeetle start --addresses=3000 ./0_0.tigerbeetle &
```

This build's REPL takes one statement per `--command` invocation (piping into the interactive REPL errors with `ANSI escape sequences not supported`). Create a flagged account and a counterparty, both `created`:

```
./tigerbeetle repl --cluster=0 --addresses=3000 --command='create_accounts id=1 code=1 ledger=1 flags=debits_must_not_exceed_credits;'
# { "status": "tigerbeetle.CreateAccountStatus.created", ... }
./tigerbeetle repl --cluster=0 --addresses=3000 --command='create_accounts id=2 code=1 ledger=1;'
# { "status": "tigerbeetle.CreateAccountStatus.created", ... }
```

Attempt to overdraw the flagged account against its zero credits, and it is rejected:

```
./tigerbeetle repl --cluster=0 --addresses=3000 --command='create_transfers id=1 debit_account_id=1 credit_account_id=2 amount=100 code=1 ledger=1;'
# { "status": "tigerbeetle.CreateTransferStatus.exceeds_credits", ... }
```

That `exceeds_credits` is the same finding Allium proves unreachable in `Ledger.allium` and refutes in `Ledger.buggy.allium`. Credit account 1 first, then debit it within the limit, and both succeed, leaving it exactly at the bound:

```
./tigerbeetle repl ... --command='create_transfers id=2 debit_account_id=2 credit_account_id=1 amount=100 code=1 ledger=1;'   # created
./tigerbeetle repl ... --command='create_transfers id=3 debit_account_id=1 credit_account_id=2 amount=100 code=1 ledger=1;'   # created
./tigerbeetle repl ... --command='lookup_accounts id=1;'
# { "debits_posted": "100", "credits_posted": "100", "flags": ["debits_must_not_exceed_credits"], ... }
```

The status strings in this build are qualified (`tigerbeetle.CreateTransferStatus.exceeds_credits`), the same meaning as the bare `exceeds_credits` in older docs. The guarded action Allium proves safe is the one TigerBeetle accepts; the overdraw Allium refutes is the one TigerBeetle rejects.

- KEY LINE: "Allium proved it at the blueprint. TigerBeetle enforces it in production. Same rule, same finding, one transcribed from the other."

## Honest bounds

- **Resolve-once is behavioural, not yet a formal verdict.** The `not resolved` guard plus the set-once flag reject a double-resolve exactly as TigerBeetle does, so the behaviour matches. A design-time *proof* of it is a two-state reachability property that the Z3 path does not yet discharge; it maps to Allium's accepted two-state-invariant construct and is a scoped next step. Note TigerBeetle itself enforces resolve-once at runtime rather than proving it, so Allium is at parity behaviourally and a proof would exceed the original.
- **Out of scope, deliberately.** Linked all-or-nothing chains, consistency and durability (strict serializability, idempotency, hash-chained storage), and u128 overflow (Allium's `Nat` stands in for the accumulators). These are marked, not faked.
- `analyse` proves over all states; the counterexample witness is Z3's minimal model, correct but small. Conservation is carried structurally at design time and by a runtime monitor, off the aggregate proof path.
- **This demo drove a language decision.** An earlier version of this spec drew two `case-split` warnings on `post_pending`/`void_pending`, which legitimately overlap, a pending transfer may be posted or voided. Building the faithful recode surfaced that the disjoint-and-exhaustive discipline was being wrongly applied to a component's actions, which are a nondeterministic, partial transition set, not a case analysis. It was withdrawn, so the faithful spec now exits clean and the exit code distinguishes it from the buggy one.

## Files

| file | what it is |
|---|---|
| `Ledger.allium` | the faithful transcription; both bounds proved |
| `Ledger.buggy.allium` | one overdraft guard removed; `overdrawn` refuted with a witness |
| `original.tigerbeetle-invariants.md` | the documented TigerBeetle spec this transcribes, cited from the docs |
| `run-original.sh` | fetches and runs the real TigerBeetle, reproducing the `exceeds_credits` rejection live |
