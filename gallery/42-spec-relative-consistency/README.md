# 42 — spec-relative consistency (check against the spec's datatype, not generic registers)

Gallery 38 checks a history of reads and writes at explicit *version numbers*. Real systems don't emit version
numbers — they run typed operations and observe *values*. `allium monitor <spec.allium> <history.json> --model <M>`
reads the history in those natural terms and recovers the dependency graph itself, using the datatype the spec
declares for each key (passing a `.allium` file alongside the history is what selects spec-relative checking). That recovery is what lets it see a class of corruption the generic register model
structurally cannot.

Nothing here is hand-written. Every verdict is what the binary says today.

## The datatype comes from the spec

In `ledger.allium`, `credit` writes `balance(a) = old(balance(a)) + amount`, so the checker knows `balance` is a
**counter**: numeric value order *is* version order, recovered soundly with nothing supplied. `owner` is written
outright (`owner(a) = o`), so it is a **register** (last-writer-wins). Same history, two datatypes, each
recovered the way its semantics demand.

```
allium monitor ledger.allium clean.json          --model serializable   ->  holds
allium monitor ledger.allium impossible-value.json --model serializable ->  VIOLATION: ImpossibleRead
allium monitor ledger.allium dirty-read.json     --model serializable   ->  VIOLATION: DirtyRead
```

## The check the generic model cannot do

`impossible-value.json` has a transaction read `balance = 999` when no write ever produced 999 and the initial
was 100. That value came from nowhere — a datatype-level corruption. The generic engine cannot see it: fed the
same file it does not even parse, because it demands a `version` for every operation and there is none to give.
The spec-relative checker, knowing the datatype, recovers which values a write could install and reports the read
as impossible, naming the account and the value.

`dirty-read.json` shows the recovery working through an abort: T1 produced `150` then aborted; T2 read `150` and
went on to write. The checker recovers, from the value alone, that T2 read a value only an aborted transaction
ever wrote — a dirty read, reported in the ledger's own terms.

## Conservation: a lost update makes money vanish

A history can also speak the spec's *actions*, `{"do": {"action": "credit", "args": {"a": "acc1", "amount":
"50"}}}`. Because the spec says `credit` adds `amount`, the checker knows each committed action's delta, and can
demand the datatype's own arithmetic: for a counter, the final observed value must equal the initial plus the sum
of every committed delta.

```
allium monitor ledger.allium lost-update.json --model serializable ->  VIOLATION: NotConserved
```

`lost-update.json` commits two `credit 50`s from an opening `100`, so the balance must reach `200`, but the final
read is `150`. One committed credit's effect was overwritten — the classic lost update, seen not through a
version graph but through conservation of the account's own value: `expected 200, observed 150`. It is
order-independent, and it is exactly the anomaly a bank cares about, money that was credited and then vanished.

## Boundary, stated plainly

Recovery assumes each write installs a **distinct** value per key (Elle's unique-value traceability). The counter
order is sound without further assumptions; the register order is the observed install order. Recovering a full
version order for a register from values alone, when writes are not uniquely valued, is a search problem (Cobra's
territory) and is not attempted here — this increment recovers what the datatype determines and is honest about
the rest.
