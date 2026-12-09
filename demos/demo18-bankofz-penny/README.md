# demo18 — the penny bug: money enters through a double and truncates

**The story.** When a teller keys a deposit, withdrawal or transfer into Bank of Z's old green-screen
interface, the amount is parsed into an IEEE **double** (`COMP-2`) and then `MOVE`d into a scale-2 decimal
(`S9(10)V99`) **with no `ROUNDED`**, so it truncates toward zero. (Amounts that come in through the REST
API or IMS skip this and stay exact; it's the two 3270 screen programs, `BNK1CRA` and `BNK1TFN`, that run
them through the double.) Across the whole CICS COBOL tree there is **not one `ROUNDED` clause and not one
`ON SIZE ERROR` handler** (verified by grep). The result: on about **6% of ordinary two-decimal inputs** the
stored amount is a **penny below** what was keyed in, and nothing flags it. And because that stored value is the
*system of record*, a modernisation to Java that does the arithmetically **correct** thing (parse to
`BigDecimal`, round properly) **diverges from production by a penny** on exactly those inputs, which is what
breaks reconciliation against the old system.

The counterintuitive punch: the scary-looking code (the balance arithmetic) is exact and safe; the bug
hides in the boring input marshalling a modernisation team stops reading.

## What the demo shows

Three observables per posting: `entered` (what the customer typed), `reference` (what the mainframe stored,
double-then-truncate, the system of record), `posted` (a candidate implementation's value). Two invariants:

- **`record_matches_entered`** — does the system of record equal what was entered? Monitoring shows it
  **FAILS** on the divergent inputs (`reference 0.28 vs entered 0.29`): the mainframe under-posts a penny.
  This is the latent defect the quirk represents.
- **`port_matches_record`** — does a replacement post what the system of record posts? The **faithful** port
  (reproduces the truncation) holds; the **correct** port (rounds properly) **FAILS** (`posted 0.29 vs
  reference 0.28`): the rewrite diverges from production.

Run it:

```
python3 generate_traces.py      # faithful_port.trace and correct_port.trace, over real divergence inputs
./check.sh                      # check + monitor both candidate ports
```

The divergence inputs (`0.29, 0.57, 0.58, 1.15, 2.03, 19.99`) are real: found by scanning every two-decimal
value 0.01–50.00 (287 of 5000 diverge). `0.10` and `10.10` do *not* diverge — the arithmetic decides, not
intuition.

## Where this is in the real code (verified)

`source/BNK1CRA-excerpt.cbl` carries the actual lines:

- `BNK1CRA.cbl:72` `01 WS-AMOUNT-AS-FLOAT COMP-2.` — the amount lives in a binary double.
- `BNK1CRA.cbl:1133-1134` `COMPUTE WS-AMOUNT-AS-FLOAT = FUNCTION NUMVAL(...)` — the typed string becomes that double.
- `BNK1CRA.cbl:498` `MOVE WS-AMOUNT-AS-FLOAT TO SUBPGM-AMT.` where `SUBPGM-AMT PIC S9(10)V99` — truncating move, no `ROUNDED`.

The transfer path `BNK1TFN` is byte-for-byte the same pattern. The balance add itself (`DBCRFUN.cbl:384`,
`S9(10)V99 + S9(10)V99`) is exact — the corruption is entirely upstream, in the input plumbing. The other
ways into the same ledger don't use a double: the REST API hands the amount to the core functions `DBCRFUN`
and `XFRFUN` as a fixed `S9(10)V99`, and the IMS path (`IBTRAN`) parses straight to packed `COMP-3`. So the
penny is dropped only on the green-screen entry path, not on the web or IMS ones (another per-path
divergence).

## Honest scope

This demo needs no proxy and no mainframe: the divergence is a **deterministic consequence of the real PIC
clauses and COBOL arithmetic semantics**, so `reference` is computable from the language rules. `generate_traces.py`
computes both candidate ports' values directly. The `allium` binary does the checking. What a real-system
trace would add is scale (run the divergence over a real transaction population to size the reconciliation
gap), not proof — the rule is already pinned.
