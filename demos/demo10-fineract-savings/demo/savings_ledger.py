"""A running Fineract-style savings account under real concurrent load against a real PostgreSQL
database. The per-transaction logic mirrors SavingsAccount: read the balance, check a withdrawal keeps
it at or above the floor (validateAccountBalanceDoesNotBecomeNegative / minRequiredBalance), write the
new balance, and record the running balance on the ledger row (recalculateDailyBalances).

The application code here is FIXED. The only thing that varies between runs is a database setting,
`default_transaction_isolation`, which run.sh flips with ALTER DATABASE. The app just BEGINs, reads,
checks, writes and commits, with the standard retry on a serialization failure, so it is correct under
SERIALIZABLE and loses updates under READ COMMITTED. We never change the app to break it; we change the
database.
"""
import threading, pg8000, sys, os, random, time

DSN = dict(host="localhost", port=55432, database="bank", user="postgres", password="pw")
OPENING = 1000       # opening balance, in whole currency units
FLOOR = 0            # minimum required balance (no overdraft): balance may not go below this
AMOUNT = 10          # each posting moves the balance by this much


def conn():
    import time
    last = None
    for _ in range(15):
        try:
            return pg8000.connect(**DSN)
        except Exception as e:
            last = e; time.sleep(1)
    raise SystemExit(f"Could not connect to PostgreSQL on localhost:55432. Is start-demo.sh running? ({last})")


def setup():
    c = conn(); cur = c.cursor()
    cur.execute("DROP TABLE IF EXISTS ledger; DROP TABLE IF EXISTS savings;")
    cur.execute("CREATE TABLE savings (id int primary key, balance numeric(14,2), floor numeric(14,2));")
    cur.execute("CREATE TABLE ledger (seq serial primary key, posted numeric(14,2), "
                "balance_before numeric(14,2), balance_after numeric(14,2), applied boolean);")
    cur.execute("INSERT INTO savings VALUES (1, %s, %s)", (OPENING, FLOOR))
    c.commit(); c.close()


def post_once(c, amount):
    """One savings posting. Plain read-check-write; the isolation level is whatever the DATABASE
    default is (set by run.sh), so this same code is safe under SERIALIZABLE and unsafe under READ
    COMMITTED. Raises on serialization failure so the caller can retry."""
    cur = c.cursor()
    cur.execute("BEGIN")
    cur.execute("SELECT balance, floor FROM savings WHERE id=1")
    bal, flr = cur.fetchone(); bal = float(bal); flr = float(flr)
    time.sleep(0.004)                        # widen the read-to-write window so the race is reliable
    applied = (bal + amount) >= flr          # withdrawals must keep balance >= floor; deposits always ok
    if applied:
        newbal = bal + amount
        cur.execute("UPDATE savings SET balance=%s WHERE id=1", (newbal,))
        cur.execute("INSERT INTO ledger (posted, balance_before, balance_after, applied) "
                    "VALUES (%s,%s,%s,true)", (amount, bal, newbal))
    else:
        cur.execute("INSERT INTO ledger (posted, balance_before, balance_after, applied) "
                    "VALUES (%s,%s,%s,false)", (amount, bal, bal))
    c.commit()
    return applied


def worker(amounts):
    c = conn()
    for amt in amounts:
        for _ in range(50):                   # retry on serialization failure (standard practice)
            try:
                post_once(c, amt); break
            except Exception as e:
                c.rollback()
                if "40001" in str(e) or "serial" in str(e).lower():
                    continue
                raise
    c.close()


def run(n_workers=6, per_worker=4, seed0=1):
    setup()
    threads = []
    for w in range(n_workers):
        rng = random.Random(seed0 + w)
        # a mix of deposits and withdrawals, contending on the one account
        amts = [AMOUNT if rng.random() < 0.5 else -AMOUNT for _ in range(per_worker)]
        threads.append(threading.Thread(target=worker, args=(amts,)))
    for t in threads: t.start()
    for t in threads: t.join()
    c = conn(); cur = c.cursor()
    cur.execute("SELECT posted, balance_before, balance_after FROM ledger WHERE applied ORDER BY seq")
    rows = [(float(p), float(b), float(a)) for p, b, a in cur.fetchall()]
    cur.execute("SELECT balance FROM savings WHERE id=1"); final = float(cur.fetchone()[0])
    c.close()
    return dict(opening=OPENING, floor=FLOOR, final=final, rows=rows)


def write_trace(res, path, note):
    """One row per committed transaction, in order, in the format spec/savings.allium expects:
       posted            = signed amount this transaction moved the balance by
       running_balance   = the balance RECORDED against this transaction (a lost update corrupts this)
       cumulative_posted = independent running sum of posted (so reconciliation pins an absolute value)
       opening_balance   = account opening balance, carried on every row
       floor             = the minimum the balance may take
       is_last           = 1 on the final row
    """
    opening = res["opening"]; floor = res["floor"]; rows = res["rows"]; n = len(rows)
    cum = 0.0
    with open(path, "w") as f:
        f.write(f"# {note}\n")
        f.write(f"# one row per committed transaction, in order. opening_balance {opening:.0f}, floor {floor:.0f}.\n")
        f.write(f"# reconciled ledger: running_balance == opening_balance + cumulative_posted, every row.\n")
        for i, (posted, before, after) in enumerate(rows):
            cum += posted
            f.write(f"period={i} posted={posted:.0f} running_balance={after:.0f} "
                    f"cumulative_posted={cum:.0f} opening_balance={opening:.0f} "
                    f"floor={floor:.0f} is_last={1 if i == n - 1 else 0}\n")


def _worst_divergence(res):
    cum = 0.0; worst = 0.0
    for posted, before, after in res["rows"]:
        cum += posted
        worst = max(worst, abs(after - (res["opening"] + cum)))
    return worst


if __name__ == "__main__":
    out = sys.argv[1] if len(sys.argv) > 1 else "/tmp/savings.trace"
    note = sys.argv[2] if len(sys.argv) > 2 else "savings ledger run"
    r = run()
    write_trace(r, out, note)
    print(f"applied {len(r['rows'])} transactions; final balance {r['final']:.0f}; "
          f"worst ledger divergence {_worst_divergence(r):.0f}; wrote {out}")
