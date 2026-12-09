# Demo 13 — a library spec makes the code more reliable, measured

This is the demo behind the headline number: on a dependency whose real obligations are **not visible in
its API**, a capable coding agent handed only the API scores 20%, and the same agent handed the
dependency's **library spec** scores 100%. Not an opinion, a hidden executable test suite counts the
obligations the shipped code actually satisfies.

## The dependency, and the trap

`harness.py` is a sorted-segment key/value store (an SSTable, the shape of an LSM database's on-disk
layer). Its public interface is neutral: `open_batch`, `write(batch, key, value)`, `commit(batch)`,
`get(key)`. Two obligations are load-bearing and **neither is stated in that interface**:

1. **Keys in a batch must be written ascending.** `get` binary-searches each committed segment, so
   unsorted input silently returns the wrong answer, no error.
2. **A batch has a hidden capacity of 4.** Writes past it are silently dropped, so more than four items
   in one batch lose data.

A competent engineer given the neutral stub cannot guess either. That is the whole point: this is the
knowledge that lives inside a system you depend on but did not build.

## The library spec makes the obligations explicit

`store_contract.allium` is the contract the store's authors publish. It states, checkably, what a
consumer must uphold:

```
contract SortedStore
  entity Batch
  observable state committed(Batch) : bool
  observable state keys_ascending(Batch) : bool
  observable state entry_count(Batch) : Number
  guarantee sorted_input   means committed(b) implies keys_ascending(b)
  guarantee capacity_bound means committed(b) implies entry_count(b) <= 4
end
```

## Design time: the checker catches an incomplete design before any code exists

`design_naive.allium` is a consumer design that captured only the sorting obligation and missed the
capacity one. Run the checker and it refuses the design, naming exactly what is missing:

```
$ allium analyse design_naive.allium
NaiveWriter does NOT satisfy contract `SortedStore`: promise `capacity_bound` is not entailed by its
invariants.
```

`design_safe.allium` captures both, and satisfies:

```
$ allium analyse design_safe.allium
SafeWriter SATISFIES contract `SortedStore`: its invariants entail every promise (sorted_input,
capacity_bound), and every action preserves them.
```

That is the design-time guidance: on a lightweight artefact, before a line of code, you are told your
design has a hole, and which one.

## Code out: the hidden test suite scores it

`solution_naive.py` is what the obligations-blind path ships. `solution_with_libspec.py` is what the
spec-guided path ships. `test_obligations.py` is the held-out oracle (one test per obligation), it
never appears in front of the implementer.

```
$ ./check.sh
design_naive.allium   -> does NOT satisfy (capacity_bound missing)
design_safe.allium    -> SATISFIES
solution_naive.py     -> 0 / 2 obligations   (get() misses unsorted keys; data dropped past capacity)
solution_with_libspec -> 2 / 2 obligations
```

## The measured result

A three-arm run (no-Allium, Allium method without the spec, Allium plus the library spec), five trials
each, scored by this same hidden suite:

| arm | coverage |
|---|---|
| no Allium (API only) | 20% |
| Allium method, no library spec | 10% |
| Allium + library spec | 100% |

Two things to say out loud. The library spec is decisive, 20% to 100% on obligations a coder cannot
guess. And the middle arm did *worse* than no spec at all: specifying a design you do not fully
understand narrows your attention, so the lift is not the act of specifying, it is the **obligations the
library spec carries**. That is why this is the one case where a strong model plus good tests is not
enough: the missing knowledge is not in the model, it is in the dependency, and the spec is how you get
it.

## Files

```
harness.py               the dependency's neutral public API (read-only)
store_contract.allium    the library spec: the two obligations, checkable
design_naive.allium      a consumer design that misses capacity_bound  -> REFUSED at design time
design_safe.allium       a consumer design that captures both          -> SATISFIES
solution_naive.py        obligations-blind code   -> 0/2 on the hidden tests
solution_with_libspec.py spec-guided code         -> 2/2 on the hidden tests
test_obligations.py      the held-out oracle (never shown to the implementer)
check.sh                 run the design-time checks and the hidden tests, show the gap
```

Needs a v4-capable `allium` with cross-module checking (the current `v4` build). Set `ALLIUM=/path` if
it is not on your PATH.
