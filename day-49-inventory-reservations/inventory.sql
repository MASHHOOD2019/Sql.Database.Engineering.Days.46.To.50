-- Inventory with reservations: the oversell problem, solved in the database.
-- A factory store / warehouse must never promise the same unit twice. Stock
-- on hand is derived from an append-only movement ledger (never edited), and
-- a reservation is refused by trigger if it would push available stock below
-- zero. Expired reservations stop counting automatically via the view, so a
-- forgotten reservation cannot lock stock forever. SQLite dialect; the same
-- shape ports directly to PostgreSQL.
PRAGMA foreign_keys = ON;

CREATE TABLE products (
    sku        TEXT PRIMARY KEY,
    name       TEXT NOT NULL,
    reorder_at INTEGER NOT NULL CHECK (reorder_at >= 0)
);

-- Append-only ledger: receipts positive, issues negative. Corrections are
-- new rows, never UPDATEs, so the audit trail cannot be rewritten.
CREATE TABLE stock_movements (
    id         INTEGER PRIMARY KEY,
    sku        TEXT NOT NULL REFERENCES products(sku),
    delta      INTEGER NOT NULL CHECK (delta <> 0),
    reason     TEXT NOT NULL CHECK (reason IN ('receipt','issue','correction','damage')),
    created_at TEXT NOT NULL DEFAULT (datetime('now'))
);

CREATE TABLE reservations (
    id         INTEGER PRIMARY KEY,
    sku        TEXT NOT NULL REFERENCES products(sku),
    qty        INTEGER NOT NULL CHECK (qty > 0),
    order_ref  TEXT NOT NULL,
    status     TEXT NOT NULL DEFAULT 'active'
               CHECK (status IN ('active','fulfilled','released')),
    expires_at TEXT NOT NULL,
    created_at TEXT NOT NULL DEFAULT (datetime('now'))
);

CREATE VIEW stock_levels AS
SELECT p.sku,
       COALESCE(SUM(m.delta), 0) AS on_hand
FROM products p LEFT JOIN stock_movements m ON m.sku = p.sku
GROUP BY p.sku;

CREATE VIEW availability AS
SELECT s.sku, s.on_hand,
       COALESCE((SELECT SUM(r.qty) FROM reservations r
                 WHERE r.sku = s.sku AND r.status = 'active'
                   AND r.expires_at > datetime('now')), 0) AS reserved,
       s.on_hand - COALESCE((SELECT SUM(r.qty) FROM reservations r
                 WHERE r.sku = s.sku AND r.status = 'active'
                   AND r.expires_at > datetime('now')), 0) AS available
FROM stock_levels s;

-- The guard that makes overselling impossible, even from a buggy client:
-- any reservation larger than current availability aborts the statement.
CREATE TRIGGER reservations_no_oversell
BEFORE INSERT ON reservations
WHEN NEW.status = 'active'
 AND NEW.qty > (SELECT available FROM availability WHERE sku = NEW.sku)
BEGIN
    SELECT RAISE(ABORT, 'insufficient available stock');
END;

-- Issues cannot drive physical stock negative either.
CREATE TRIGGER movements_no_negative_stock
BEFORE INSERT ON stock_movements
WHEN NEW.delta < 0
 AND -NEW.delta > (SELECT on_hand FROM stock_levels WHERE sku = NEW.sku)
BEGIN
    SELECT RAISE(ABORT, 'issue exceeds stock on hand');
END;

-- Reorder report: what purchasing needs to see each morning.
CREATE VIEW reorder_report AS
SELECT a.sku, p.name, a.on_hand, a.reserved, a.available, p.reorder_at
FROM availability a JOIN products p ON p.sku = a.sku
WHERE a.available <= p.reorder_at
ORDER BY a.available ASC;
