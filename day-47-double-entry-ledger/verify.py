"""Executable verification for ledger.sql (stdlib sqlite3 only)."""
import sqlite3
from pathlib import Path

db = sqlite3.connect(":memory:")
db.executescript(Path(__file__).with_name("ledger.sql").read_text())

db.executemany("INSERT INTO accounts(code,name,normal_side) VALUES (?,?,?)", [
    ("1000", "Cash", "debit"), ("4000", "Sales", "credit"),
    ("5000", "Rent", "debit"),
])

def post(ref, memo, lines):
    cur = db.execute(
        "INSERT INTO journal_entries(external_ref,memo) VALUES (?,?)", (ref, memo))
    entry_id = cur.lastrowid
    for code, debit, credit in lines:
        db.execute(
            "INSERT INTO journal_lines(entry_id,account_id,debit,credit) "
            "SELECT ?, id, ?, ? FROM accounts WHERE code = ?",
            (entry_id, debit, credit, code))
    db.execute("UPDATE journal_entries SET status='posted' WHERE id=?", (entry_id,))
    return entry_id

post("sale-001", "Cash sale", [("1000", 150000, 0), ("4000", 0, 150000)])
post("rent-001", "Office rent", [("5000", 40000, 0), ("1000", 0, 40000)])
db.commit()  # so the rejection checks below roll back only themselves

balances = dict(db.execute("SELECT code,balance_minor FROM account_balances"))
assert balances == {"1000": 110000, "4000": 150000, "5000": 40000}, balances
assert db.execute("SELECT difference FROM trial_balance").fetchone()[0] == 0

def must_fail(label, fn):
    try:
        fn()
    except sqlite3.IntegrityError:
        db.rollback()
        return
    raise AssertionError(f"{label}: expected IntegrityError")

must_fail("unbalanced entry", lambda: post(
    "bad-001", "Unbalanced", [("1000", 100, 0), ("4000", 0, 99)]))
must_fail("single-line entry", lambda: post(
    "bad-002", "One line", [("1000", 100, 0)]))
must_fail("duplicate external_ref", lambda: post(
    "sale-001", "Replay", [("1000", 1, 0), ("4000", 0, 1)]))
must_fail("debit and credit on one line", lambda: post(
    "bad-003", "Both sides", [("1000", 5, 5), ("4000", 0, 0)]))
posted_id = db.execute(
    "SELECT id FROM journal_entries WHERE external_ref='sale-001'").fetchone()[0]
must_fail("edit posted line", lambda: db.execute(
    "UPDATE journal_lines SET debit=1 WHERE entry_id=?", (posted_id,)))
must_fail("unpost", lambda: db.execute(
    "UPDATE journal_entries SET status='draft' WHERE id=?", (posted_id,)))

print("double-entry-ledger: all checks passed "
      f"(balances={balances}, trial balance nets to 0, "
      "unbalanced/single-line/replay/both-sides/edit-posted/unpost rejected)")
