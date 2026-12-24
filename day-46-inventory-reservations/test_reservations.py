# Author: Mashhood Ali
"""Verifies the reservation schema against real SQLite, incl. oversell guard."""
import sqlite3, pathlib
db = sqlite3.connect(':memory:')
db.executescript(pathlib.Path(__file__).with_name('schema.sql').read_text())
db.execute("INSERT INTO products VALUES ('SKU-1','Keyboard',3,0)")

def reserve(qty):
    cur = db.execute(
        "UPDATE products SET reserved = reserved + ? "
        "WHERE sku='SKU-1' AND stock - reserved >= ?", (qty, qty))
    if cur.rowcount == 0:
        return False
    db.execute("INSERT INTO reservations(sku,qty,expires_at) "
               "VALUES ('SKU-1',?,datetime('now','+15 minutes'))", (qty,))
    db.commit(); return True

assert reserve(2) is True
assert reserve(2) is False, "oversell: only 1 left"
assert reserve(1) is True
row = db.execute("SELECT available FROM availability WHERE sku='SKU-1'").fetchone()
assert row[0] == 0
# Release one held reservation: availability returns.
db.execute("UPDATE reservations SET status='released' WHERE id=1")
db.execute("UPDATE products SET reserved = reserved - 2 WHERE sku='SKU-1'")
assert db.execute("SELECT available FROM availability").fetchone()[0] == 2
# Constraint layer rejects nonsense even if app code forgets to check.
for bad in ["INSERT INTO products VALUES ('X','x',-1,0)",
            "INSERT INTO reservations(sku,qty,expires_at) VALUES ('SKU-1',0,'x')",
            "INSERT INTO reservations(sku,qty,expires_at) VALUES ('NOPE',1,'x')"]:
    try:
        db.execute(bad); raise AssertionError(f"accepted bad row: {bad}")
    except sqlite3.IntegrityError:
        db.rollback()
plan = db.execute("EXPLAIN QUERY PLAN SELECT * FROM reservations "
                  "WHERE status='held' AND expires_at < datetime('now')").fetchall()
assert any('idx_res_expiry' in str(r) for r in plan), plan
print("inventory-reservations: all tests passed "
      "(atomic oversell guard, release, CHECK/FK constraints, expiry index used)")
