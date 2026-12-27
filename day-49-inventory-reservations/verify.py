"""Runs inventory.sql against in-memory SQLite and proves the invariants."""
import pathlib
import sqlite3

sql = (pathlib.Path(__file__).parent / "inventory.sql").read_text()
db = sqlite3.connect(":memory:")
db.executescript(sql)
c = db.cursor()

c.executemany("INSERT INTO products VALUES (?,?,?)",
              [("BRG-6205", "Bearing 6205", 10), ("MTR-5HP", "Motor 5HP", 2)])
c.executemany("INSERT INTO stock_movements(sku,delta,reason) VALUES (?,?,?)",
              [("BRG-6205", 100, "receipt"), ("MTR-5HP", 5, "receipt")])

def avail(sku):
    return c.execute("SELECT on_hand,reserved,available FROM availability WHERE sku=?",
                     (sku,)).fetchone()

assert avail("BRG-6205") == (100, 0, 100)

# Reserve 70 of 100: availability drops, on-hand does not.
c.execute("INSERT INTO reservations(sku,qty,order_ref,expires_at) "
          "VALUES ('BRG-6205',70,'ORD-1',datetime('now','+2 days'))")
assert avail("BRG-6205") == (100, 70, 30), avail("BRG-6205")

# Oversell attempt (31 > 30 available) is refused by the trigger.
try:
    c.execute("INSERT INTO reservations(sku,qty,order_ref,expires_at) "
              "VALUES ('BRG-6205',31,'ORD-2',datetime('now','+2 days'))")
    raise AssertionError("oversell was not refused")
except sqlite3.IntegrityError as e:
    assert "insufficient" in str(e)

# Exactly-available reservation succeeds; the next unit does not.
c.execute("INSERT INTO reservations(sku,qty,order_ref,expires_at) "
          "VALUES ('BRG-6205',30,'ORD-2',datetime('now','+2 days'))")
assert avail("BRG-6205") == (100, 100, 0)
try:
    c.execute("INSERT INTO reservations(sku,qty,order_ref,expires_at) "
              "VALUES ('BRG-6205',1,'ORD-3',datetime('now','+2 days'))")
    raise AssertionError("oversell by one was not refused")
except sqlite3.IntegrityError:
    pass

# Expired reservations release stock automatically (no cleanup job needed).
c.execute("INSERT INTO reservations(sku,qty,order_ref,expires_at) "
          "VALUES ('MTR-5HP',5,'ORD-OLD',datetime('now','-1 hour'))")
assert avail("MTR-5HP") == (5, 0, 5), avail("MTR-5HP")

# Fulfilling a reservation: issue the goods, close the reservation.
c.execute("UPDATE reservations SET status='fulfilled' WHERE order_ref='ORD-1'")
c.execute("INSERT INTO stock_movements(sku,delta,reason) VALUES ('BRG-6205',-70,'issue')")
assert avail("BRG-6205") == (30, 30, 0), avail("BRG-6205")

# Physical stock cannot go negative.
try:
    c.execute("INSERT INTO stock_movements(sku,delta,reason) VALUES ('MTR-5HP',-6,'issue')")
    raise AssertionError("negative stock was not refused")
except sqlite3.IntegrityError as e:
    assert "exceeds" in str(e)

# Ledger is append-only in practice: balance is the sum of every movement.
total = c.execute("SELECT SUM(delta) FROM stock_movements WHERE sku='BRG-6205'").fetchone()[0]
assert total == 30

# Reorder report flags the bearing (available 0 <= reorder 10), not the motor.
rows = c.execute("SELECT sku FROM reorder_report").fetchall()
assert rows == [("BRG-6205",)], rows

print("inventory-reservations: all checks passed (derived on-hand, no-oversell "
      "trigger, exact-fit reservation, expiry auto-release, fulfilment flow, "
      "negative-stock guard, reorder report)")
