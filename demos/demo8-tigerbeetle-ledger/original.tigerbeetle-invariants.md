# TigerBeetle — the documented behavioural specification (entity schemas + invariants)

TigerBeetle is a production double-entry accounting database. Unlike the TLA+/Ivy examples, its behavioural spec is not a single formal file; it is (a) the documented entity schemas and invariants, (b) thousands of always-on in-code assertions, and (c) the VOPR deterministic simulator that acts as an executable oracle. This file transcribes (a), the documented schemas and invariants, from the official docs, as the "original" to compare our rendering against. Everything below is quoted or closely cited from `docs.tigerbeetle.com`; URLs at the foot.

## Entity: Account (`/reference/account/`) — a 128-byte record

| Field | Type | Documented constraint |
|---|---|---|
| `id` | u128 | Unique in the cluster; not 0, not 2^128−1 |
| `debits_pending` | u128 | Reserved by pending transfers; **zero at creation** |
| `debits_posted` | u128 | Cumulative posted debits; zero at creation |
| `credits_pending` | u128 | Reserved by pending transfers; zero at creation |
| `credits_posted` | u128 | Cumulative posted credits; zero at creation |
| `user_data_128 / _64 / _32` | u128 / u64 / u32 | Secondary external identifiers |
| `ledger` | u32 | Partitions account sets; **must not be zero** |
| `code` | u16 | User-defined account category; must not be zero |
| `flags` | u16 | Bitfield (below) |
| `timestamp` | u64 | ns since epoch; 0 at creation unless `imported` |

Account flags: `linked`, `debits_must_not_exceed_credits`, `credits_must_not_exceed_debits`, `history`, `imported`, `closed`.

## Entity: Transfer (`/reference/transfer/`) — a 128-byte record

| Field | Type | Documented constraint |
|---|---|---|
| `id` | u128 | Unique in the cluster; not 0, not 2^128−1 |
| `debit_account_id` | u128 | Must exist; **cannot equal** `credit_account_id` |
| `credit_account_id` | u128 | Must exist; cannot equal `debit_account_id` |
| `amount` | u128 | Must be nonzero unless certain flags set |
| `pending_id` | u128 | References the pending transfer being posted/voided; zero otherwise |
| `user_data_128 / _64 / _32` | u128 / u64 / u32 | Optional secondary identifiers |
| `ledger` | u32 | Must not be zero; **must match both accounts' ledgers** |
| `code` | u16 | User-defined reason; must not be zero |
| `flags` | u16 | Bitfield (below) |
| `timeout` | u32 | Expiry seconds; must be zero if `flags.pending` not set |
| `timestamp` | u64 | ns since epoch; 0 at creation unless `imported` |

Transfer flags: `linked`, `pending`, `post_pending_transfer`, `void_pending_transfer`, `balancing_debit`, `balancing_credit`, `closing_debit`, `closing_credit`, `imported`.

## Documented invariants (quoted / cited)

**Conservation of value** (`/concepts/safety/`): a double-entry API guarantees "that money cannot be created or destroyed, but only transferred." Per-account balance is "the difference between the two — computed as either `debits - credits` or `credits - debits`, depending on the type of account" (`/coding/data-modeling/`).

**Balance bounds / overdraft protection** (`/reference/account/`, `/reference/requests/create_transfers/`), two mutually exclusive flags:
- `debits_must_not_exceed_credits`: reject when `debit_account.debits_pending + debit_account.debits_posted + transfer.amount > debit_account.credits_posted` (error `exceeds_credits`).
- `credits_must_not_exceed_debits`: the symmetric bound (error `exceeds_debits`).

**Two-phase transfers** (`/coding/two-phase-transfers/`): a pending transfer "reserves its `amount` in the debit/credit accounts' `debits_pending`/`credits_pending` fields ... Pending transfers leave the `debits_posted`/`credits_posted` unmodified." Resolution is single-shot: "A pending transfer can only be posted or voided once" (errors `pending_transfer_already_posted / _already_voided / _expired`). Pending transfers are immutable; resolution is a NEW transfer referencing the original via `pending_id`. On partial post the remainder is restored; on timeout the full amount is returned automatically.

**Linked atomicity** (`/coding/linked-events/`): "These chains of events will all succeed or fail together," executed in order with rollback, each event's effect visible to the next; a failing chain marks the first failing event with its real error and the rest with `linked_event_failed`.

**Consistency / durability** (`/concepts/safety/`): strict serializability ("all transfers are executed one-by-one, on a single core"); end-to-end idempotency (client-generated unique `u128` id, processed at most once); immutable, checksummed, hash-chained storage.

## The executable spec-beside-code
- In-code assertions kept on in production ("thousands of assertions"; crash rather than continue in an incorrect state) — `docs/internals/vopr.md`.
- The VOPR deterministic simulator (`src/vopr.zig`): runs the cluster under injected faults, seeded/reproducible, checks batches are applied as expected and replicas are byte-identical. This is the generate-run-check oracle.
- Independent confirmation: Jepsen (0.16.x) verified strict serializability with Elle + a state-machine model.

## URLs (verified)
- /reference/account/ · /reference/transfer/ · /reference/requests/create_transfers/
- /coding/two-phase-transfers/ · /coding/linked-events/ · /coding/data-modeling/ · /concepts/safety/  (all under https://docs.tigerbeetle.com/)
- github.com/tigerbeetle/tigerbeetle (src/, docs/internals/vopr.md) · jepsen.io/analyses/tigerbeetle-0.16.11
