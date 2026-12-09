# The Allium gallery — every check, one seat at a time

A teaching gallery for behavioural specification. Each numbered directory is a **type of issue** (or an
expressive feature); the files inside each flag something unique about the language:

- **Start here** (`00`): the smallest complete, passing spec.
- **Errors** (`01`–`16`): mostly matched pairs — `bug.allium` has one thing wrong, `fixed.allium` is it put
  right — plus `variant-*.allium` files showing other distinct flags of the same *type* (e.g. the several
  ways a spec can be malformed all live under `05`).
- **Capabilities** (`17`–`22`): showcases of what the language can *say* — the expressive constructs.
- **Runtime** (`23`): checking a real execution trace against the spec with `allium monitor`.
- **Domains** (`24`–`37`): the same checks on real regulated-finance shapes — relational safety, consensus,
  settlement, novation, netting, cross-account frames.
- **Consistency & coordination** (`38`–`43`): the order questions, all through `analyse` (design time) and
  `monitor` (runtime). `monitor <history.json> --model` checks an observed history against a consistency model
  (read-committed → causal → snapshot-isolation → serializable → strict-serializable, gallery `38`);
  `analyse` folds in the coordination surface from the frames (`39`), invariant-confluence — does a concurrent
  merge break an invariant (`40`) — and schedule-independence — does order matter at all (`43`); `41` ties the
  two together (the invariants `analyse` says need coordination are the ones `monitor` then watches); and
  `monitor <spec> <history.json> --model` checks a history against the spec's own datatype (`42`, catching
  impossible values and lost updates). The Z3 build gives `analyse` the semantic coordination verdicts.
- **Second domain** (`44`): the same pipeline on a CCP margin book rather than bank accounts, a check that the
  consistency and coordination work generalises. It does; it also caught a missing guard while being written, and
  surfaced one honest gap (conservation does not track a nullary shared counter).

Everything is in one world, **booking a seat**, so you learn one domain and watch each check in turn.
Nothing below is hand-written output: every diagnostic quoted is the real result of `allium analyse` (or
`monitor`) on the file beside it. Run `./check.sh` to see them all.

## What a behavioural spec is, in one minute

A spec describes a system as **state** (what you can observe) and **actions** (the steps that change it),
plus **rules** it must always keep. `allium analyse` answers a question no test can: *is there any reachable
state, or any single step, that breaks a rule?* A green is not "the cases I tried passed", it is "no action
can move from a good state to a bad one". A red names the action, the rule, and a concrete state where it
goes wrong. The bug is never a typo you'd catch by eye; it is a step that looks fine alone but breaks a rule
in some state, which is exactly what a machine is good at finding.

## The world: booking a seat

`Event` with a `capacity` and a running `sold`; `Booking` that can be `reserved`, `paid`, `confirmed`,
`cancelled`, `refunded`; a lifecycle `pc` per booking; a `Venue` others book *through*, publishing a
contract they must keep.

## Start here

- **00 · first-spec.** The smallest complete spec: state, two actions, one invariant that holds. `reserve`
  takes a seat, `pay` requires a seat first, so `paid(b) implies reserved(b)` can never break. `analyse`
  exits 0 — the green means "no reachable state violates it". Read this before the rest.

## Errors — one per kind of flag

### Preservation (the heart)

- **01 · invariant-preservation.** `pay` charges a booking that holds no seat.
  > `action \`pay\` … can break invariant \`paid_needs_seat\``
- **02 · arithmetic-capacity.** `book` oversells. Fix guards with `sold(e) + 1 <= capacity(e)` — note
  `+ 1 <=`, not `<`: `Number` is real-valued, so only that guarantees the bound after the increment.
  > `action \`book\` … can break arithmetic invariant \`within_capacity\``
- **09 · step-invariant.** `(confirmed(b) at previous) implies confirmed(b)` says confirmation is final;
  `reopen` un-confirms it.
  > `action \`reopen\` … can break invariant \`once_confirmed\``

### Well-formedness (is the spec even meaningful?)

- **03 · undeclared-name.** A rule mentions `refunded`, never declared. — `undeclared-name`
- **04 · undeclared-entity.** An observable ranges over an undeclared sort `Row`. — `undeclared-entity`
- **05 · malformed-predicate.** A rule that trails off after `and`. — `malformed-predicate`. The same
  directory holds the sibling parse failures, each a distinct flag: `variant-malformed-type` (junk after a
  type), `variant-malformed-where` (a broken `where` refinement), `variant-malformed-given` (a broken
  `given` body).

### Consistency (can the rules all hold?)

- **06 · contradictory-invariants (boolean).** `confirmed` and `not confirmed`. — `contradictory-rules`
- **14 · arithmetic-contradiction.** `balance >= 5` and `balance <= 3`. — `contradictory-invariants`

### Lifecycle (the state machine)

- **07 · stuck-state.** A reachable `done` that nothing can leave and isn't marked terminal. — `stuck-state`
- **08 · unreachable-state.** A lifecycle tag `cancelled` no action produces. — `enum-value-unreachable`
- **16 · action-never-enabled.** `settle` requires `paid`, `init` starts a booking unpaid, and no action
  ever sets `paid` — so `settle` can never run (a dead action). Note the modelling point: with no `init`
  constraining `paid`, the checker reads it as a free external input and settle is enabled; pinning it in
  `init` declares `paid` as this component's own state, and then the gap shows. — `action-never-enabled`

### Contracts, faults, objectives

- **10 · contract-satisfaction.** A reseller `settle`s without payment, breaking a `Venue` obligation,
  checked across the module boundary. — `contract-not-satisfied` → `contract-satisfied`. `variant-not-entailed`
  shows the *other* way to fail the same contract: the consumer declares no invariant for the obligation at
  all, so its invariants don't *entail* it (vs `bug`, where an action fails to *preserve* it).
- **11 · prevent-fault.** A `fault` names a bad region; `prevent` proves it unreachable, or fails.
  — `prevent-refuted` → `prevent-proved`
- **15 · objective-wellformed.** An `objective` (a liveness promise) with no `within` bound. — `objective-unbounded`.
  `variant-measure-increases` shows the other ill-formed objective: a `measure` that can *increase* under an
  action, so it can't witness progress towards the goal.

### Relational safety (properties relating two entities)

- **24 · relational-safety.** Mutual exclusion — no two processes hold the critical section at once — is a
  *two-entity* invariant. The bug (`enter` with no check) breaks it; the fix (`enter` requires the section
  empty) is discharged: the checker proves it holds for every *pair* in every reachable state.
  — `can break relational invariant` → clean. `variant-three-entity-unchecked` shows the honest limit: a
  *three-entity* invariant (transitivity) is beyond the discharged fragment, so it's reported NOT
  preservation-checked rather than passed silently (the >2-entity EPR discharge is a frontier).

- **25 · consensus-agreement.** Distributed consensus agreement — two nodes never decide different
  values — is a *three-entity* relational property (Node, Group, Value) with quantifier alternation, and it
  *is* discharged. The fix carries the Paxos insight as `axiom intersect` (any two quorums share a node);
  the checker asserts it, proves `split_decision` unreachable and the cited invariants inductive. The bug
  drops that one axiom, and the checker finds the split: without intersection, two disjoint quorums can each
  back a different value. This is the >2-entity EPR frontier, now buildable.
  — `fixed` → `prevent-proved` (discharged inductively). `bug` → `prevent-refuted` (`decide` reaches the fault).

- **26 · leader-election.** At most one leader, single-module core. The classic EPR exhibit: the id map
  `idn` is a *function* symbol (not a relation), and election requires holding the maximal id. The fix
  proves at-most-one-leader from id injectivity (`idn_inj`) and order antisymmetry; the bug drops
  injectivity, so two nodes can tie for the top id and both get elected. Shows the checker handles function
  symbols and cited axioms, not just relations.
  — `fixed` → `prevent-proved`. `bug` → `prevent-refuted` (`elect` reaches two leaders).

- **27 · epr-fragment.** The relational discharge is only trustworthy when the proof obligation is in the
  decidable EPR fragment, and that is a property of the quantifier-alternation graph: a cycle means no solver
  can be relied on to answer. `showcase` is the consensus spec plus one invariant (`every node is in some
  quorum`) that closes a `Node → Group → Node` cycle; the checker reports `not-in-epr` and names the cycle
  rather than a maybe-wrong "proved". `variant-in-epr` is the same spec without that invariant — acyclic, and
  discharged. This is the honest gate: proved / refuted / **can't-be-decided-here-and-why**.

- **28 · functor-contract.** The same consensus proof as 25, but the quorum theory is factored into a
  reusable `contract Quorum` and the component is a *functor* over it (`component Consensus (Q : Quorum)`,
  referring to `Q/Node`, `Q/member`, `Q/intersect`). The checker pulls the contract's sorts, relation, and
  axiom across the module boundary into the discharge. The bug puts the mistake in the *contract* — it
  declares `member` but omits the intersection axiom — and the checker still finds the split, because the
  contract no longer supplies the fact the proof depends on. Shows cross-module verification: a contract's
  guarantees are load-bearing for the components that use it.
  — `fixed` → `prevent-proved` (imported axiom asserted). `bug` → `prevent-refuted` (`decide` reaches the fault).

- **29 · leader-election-ring.** The canonical hard verification exhibit (Padon et al., PLDI'16): ring leader
  election, at most one leader. It brings everything together — a *function* symbol for node ids, two total-order
  contracts via a two-parameter functor `(R : Ring, O : TotalOrder)`, a binary `pending` relation havoc'd
  through a boolean action parameter, and a four-clause supplied inductive invariant. The bug is the real
  failure mode of inductive proofs: the invariant is *incomplete* — it omits one of the three ring clauses Ivy
  found by counterexample-to-induction, so `self_not_pending` is not inductive and `receive_forward` breaks it.
  The fix adds the missing clause. This is the honest lesson: a design-time proof is only as good as its
  inductive invariant, and the checker tells you exactly which action escapes an incomplete one.
  — `fixed` → `prevent-proved` (discharged inductively). `bug` → `prevent-refuted` (`receive_forward` breaks `self_not_pending`).

- **30 · paxos.** Single-decree Paxos (Padon et al., OOPSLA'17), and the sharpest lesson in the gallery: the
  bug and the fix are the *same protocol with the same safety property*, differing only in how they are
  phrased. The bug uses the tempting existential macros (`one_b(n,r) = some rmax, v. one_b_max_vote(…)`) and
  re-derives the max voted round existentially, which hides a value under a value-universal and puts the
  verification condition *outside* the decidable fragment — the checker refuses with `not-in-epr` and names
  the clause. The fix keeps `one_b`/`left_rnd` as state maintained by the bookkeeping actions and uses the
  *stored* max vote, staying in the fragment; it then discharges in a fraction of a second with a full safety
  proof. Nothing about the algorithm changed. This is "Paxos made EPR": whether a machine can check your spec
  depends on the phrasing, not the size. (The fix also exercises a bulk `ensures every R :: left_rnd(n,R) = …`
  update.)
  — `fixed` → `prevent-proved` (in EPR, discharged). `bug` → `not-in-epr` (localised to the offending clause).

- **31 · rely-conditioned-invariant.** A safety property that only holds under an assumption about the
  environment: `invariant safe_entry assuming no_intervening means …`. The effective invariant the checker
  verifies is `no_intervening implies safe_entry`, so it is required only where the rely holds. This is the
  recodable-hotel pattern (Jackson): "no unauthorised entry" is false in general (a re-key can intervene) but
  true under the restriction that nothing intervenes. The bug states it unconditionally and the checker finds
  `enter_stale` breaks it; the fix is an honesty change, `assuming no_intervening`, which is what actually
  holds. `assuming` keeps the dependence on an environment assumption visible rather than hidden.
  — `fixed` → clean. `bug` → `invariant-unsafe` (`enter_stale` breaks the unconditional claim).

### Capital markets (the same machinery, in regulated-finance language)

- **32 · client-segregation.** Client asset segregation (UK CASS, SEC Rule 15c3-3): a single asset must never
  be attributable to two different clients. A three-sort relational property (Asset, Account, Client) —
  "attributed through an account" is the consensus-style existential-through-a-quorum shape. The bug drops
  `assign_control`'s guard so an account can get a second controller, commingling assets; the checker finds
  `one_controller_per_account` is not inductive.
  — `fixed` → `prevent-proved`. `bug` → `prevent-refuted`.

- **33 · sanctions-freeze.** On sanctioning a client, every one of their accounts must be frozen — a *bulk*
  update (`ensures every a :: frozen(a) = old(frozen(a)) or owns(c, a)`). The bug freezes nothing, leaving a
  sanctioned client's account live.
  — `fixed` → `prevent-proved`. `bug` → `prevent-refuted` (`sanction` reaches an unfrozen sanctioned account).

- **34 · dvp-settlement.** Delivery-versus-Payment atomicity: a trade is never half-settled (delivered but
  unpaid is principal / Herstatt risk). The bug's `settle` delivers and marks settled but skips the cash leg.
  — `fixed` → `prevent-proved`. `bug` → `invariant-unsafe` (`settle` breaks `settled_means_both`).

- **35 · ccp-novation.** Central clearing: after novation every member faces the CCP, never another member.
  A two-entity relation over members with a distinguished `ccp` constant. The bug adds an OTC action that
  trades bilaterally, bypassing the CCP.
  — `fixed` → `prevent-proved`. `bug` → `prevent-refuted` (`trade_otc` creates direct member exposure).

- **36 · close-out-netting.** ISDA close-out: once a netting set is closed out, none of its obligations
  remains individually outstanding (a stray one is a double claim). Close-out nets *every* obligation in the
  set — another bulk update. The bug marks the set closed without netting.
  — `fixed` → `prevent-proved`. `bug` → `prevent-refuted` (`close_out` leaves an obligation outstanding).

### Change over time, and design advisories

- **12 · baseline-regression.** This is the one check that is *not* about a single spec. Each version is
  perfectly fine on its own — a weaker promise is still a consistent promise — so `analyse weakened.allium`
  alone exits 0, and so does `analyse baseline.allium`. The regression is a fact about the **change**, so you
  have to hand the tool the previous version to compare against:
  ```
  allium analyse weakened.allium --baseline baseline.allium     # exit 1: guarantee-weakened
  ```
  In real use the two files are one file at two points in time, and the baseline comes from version control:
  ```
  git show HEAD:refund.allium > .baseline.allium               # the committed "before"
  allium analyse refund.allium --baseline .baseline.allium     # working copy vs committed
  ```
  In CI you'd extract the base-branch version of each changed spec and compare the PR's version against it;
  exit 1 means the change weakened a promise and needs explicit sign-off. The same `--baseline` check flags a
  removed or weakened *invariant, requirement, fault, `prevent`, or objective* — and a *loosened deadline* —
  each with its own code. Three of the family are worked here: `weakened`/`baseline` (guarantee-weakened),
  `objective-removed`/`objective-baseline` (a dropped liveness promise), and
  `prevent-removed`/`prevent-baseline` (a dropped safety obligation). (The paired files are just a teaching
  convenience for one file's before/after.)
- **13 · vacuous-component.** A spec that says only what must *not* happen (a do-nothing satisfies it).
  Advisory, never fails the build. — `vacuous-component`

## Capabilities — what the language can say

Each in its own directory, analysing cleanly. These are the expressive constructs, several new from the
recent language work. There is no bug/fixed pair (nothing is wrong here — the point is what you *can*
express); each directory has room for more illustrations of the same capability over time.

- **17 · count-quorum.** `count(x : T :: pred)` counts elements where a predicate holds — a quorum as a
  set-size comparison, no set-intersection operator needed.
- **18 · prevent-by-citation.** `prevent <fault> by <invariant>` proves the fault unreachable *and* records
  which invariant the argument leans on (`prevent-proved`, with the citation surfaced).
- **19 · establish-conditional.** `establish <goal> assuming <rely> except when <residual>` — a promise that
  is explicitly conditional, and lapses honestly rather than silently failing.
- **20 · recursive-reachability.** A recursive `means` defines a least-fixpoint relation (transitive
  closure), written with the `when`-clause rule form (one rule per way the relation holds).
- **21 · parameterised-venue.** A component imports another module's sort (`assigned(map/Seat, Booking)`)
  and is written against a shared seat-map contract — a namespaced sort in a domain position (and, now, as a
  value type). `variant-bogus-import` shows the resolution has teeth: a reference to a name the contract
  doesn't export is caught as `undeclared-name`, so the consumer is genuinely checked against the contract's
  real signature, not treated as opaque.
- **22 · free-input.** Shows the `debug` severity tier: an observable no action writes and `init` doesn't
  constrain is treated as a free external input; `allium analyse --min-severity debug` reveals the note
  (hidden by default, since reading an external input is a valid model).

The step invariant (`at previous`, 09) and the inline lifecycle markers `{ initial … | terminal … }`
(07, 08) are also recent additions, shown there in the error set.

## Runtime — checking a real execution

- **23 · runtime-monitor.** `analyse` proves the *design* can never break a rule; `allium monitor` checks a
  real *execution trace* didn't. The same rule (`settled(b) implies paid(b)`) is run against two traces:
  ```
  allium monitor spec.allium good.trace     # ok: true
  allium monitor spec.allium bad.trace      # ok: false — violation at t=1 (settled=T, paid=F), exit 1
  ```
  Each trace row is `t=<step> entity=<id> <observable>=T/F …`. This is the other half of the story: design-time
  proof and runtime conformance against the same spec.

## The full diagnostic catalogue

Everything `allium analyse` can emit. ✓ = a worked example here; the rest are documented with what triggers
them (worked example pending — the pattern is established and they are straightforward to add).

**Flags (a problem to fix):**

| code | what triggers it | here |
|---|---|---|
| can break invariant | an action steps to a state breaking a boolean rule | 01, 09 ✓ |
| can break arithmetic invariant | an action breaks a numeric bound | 02 ✓ |
| can break relational invariant | an action breaks a two-entity relation (e.g. mutual exclusion) | 24 ✓ |
| prevent-proved (EPR inductive discharge) | a `prevent … by …` over 2+ entities is proved unreachable with cited invariants + axioms as hypotheses | 25, 28, 29 ✓ |
| prevent-refuted | a cited discharge fails: an action reaches the fault, or a cited invariant isn't inductive | 25, 26, 28, 29 ✓ |
| not-in-epr | the discharge's VC is outside the decidable fragment (cyclic quantifier-alternation graph) | 27 ✓ |
| relational NOT preservation-checked (2-entity numeric key) | beyond the discharged relational fragment — reported, not silently passed | 24 ✓ |
| undeclared-name / undeclared-entity | a name / sort isn't declared | 03, 04 ✓ |
| malformed-predicate | a predicate doesn't parse | 05 ✓ |
| malformed-type / -where / -given | a type / `where` / `given` body doesn't parse | 05 ✓ (variant-*) |
| contradictory-rules | boolean rules can't all hold | 06 ✓ |
| contradictory-invariants | arithmetic rules can't all hold | 14 ✓ |
| stuck-state | a reachable state nothing can leave, not terminal | 07 ✓ |
| enum-value-unreachable | a lifecycle tag no action produces | 08 ✓ |
| action-never-enabled | an action whose guard holds in no reachable state | 16 ✓ |
| contract-not-satisfied (not preserved / not entailed) | a consumer breaks a dependency's obligation — an action doesn't preserve it, or its invariants don't entail it | 10 ✓ (bug + variant-not-entailed) |
| prevent-refuted | a `prevent`ed fault is reachable | 11 ✓ |
| prevent-partial | a `prevent` where an action's reachability is undecided | pending |
| objective-unbounded | an objective with no `within` bound | 15 ✓ |
| objective-measure-invalid | an objective measure that can increase (not a ranking) | 15 ✓ (variant) |
| guarantee/invariant/requirement/fault/objective weakened or removed; deadline loosened | a `--baseline` regression | 12 ✓ (guarantee-weakened, objective-removed, prevent-removed) |
| circular-reliance | a cycle of `rely` dependencies | pending |
| case-split-incomplete / -not-disjoint | a fault split whose arms don't cover / overlap | pending |
| nonlinear-not-checked | an arithmetic term outside the linear fragment (e.g. `x * y`) | pending |
| vacuous-component | invariants but no objective (advisory) | 13 ✓ |
| invariant-independent | an invariant not derivable from the others (advisory) | pending |
| free-input (debug) | an observable no action writes and `init` doesn't constrain — treated as a free external input. Hidden by default; `allium analyse --min-severity debug` reveals it. Explains why a required-but-unwritten observable reads as always-enabled. | 22 ✓ |

**Positive verdicts (how a green is reported):** `contract-satisfied`, `contract-entailed`,
`invariant-inductive`, `invariant-preserved`, `invariant-safe`, `invariant-entailed`, `prevent-proved`,
`rely-discharged`, `requirement-feasible`, `objective-discharged`, `objective-terminates`,
`conservation-preserved`, `rules-satisfiable`, `arith-satisfiable`, `case-split-disjoint`. Several appear in
the capabilities showcases and in the `fixed` halves above.

## Running it

```
./check.sh          # every error pair (bug -> diagnostic, fix -> clean) and every capability showcase
```

`allium analyse` output has severity tiers `error` / `warning` / `info`, filterable with
`--min-severity`. Below them is a `debug` tier, hidden by default and shown with `--min-severity debug`:
verbose detail like "this observable is treated as a free input" (try it on
`22-free-input/showcase.allium`). The filter is display-only; it never changes the exit code.

Needs a v4-capable `allium` (the current build); the `prevent` proofs need the Z3-enabled binary. Set
`ALLIUM=/path` if it's not on your PATH.
