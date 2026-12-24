-- Author: Mashhood Ali
-- Inventory reservations that cannot oversell. The guard is a single atomic
-- UPDATE ... WHERE available >= qty inside a transaction: the check and the
-- decrement are the same statement, so two concurrent buyers cannot both
-- pass a stale SELECT. CHECK constraints are the second line of defence.
PRAGMA foreign_keys = ON;
CREATE TABLE products (
  sku TEXT PRIMARY KEY,
  name TEXT NOT NULL,
  stock INTEGER NOT NULL CHECK (stock >= 0),
  reserved INTEGER NOT NULL DEFAULT 0 CHECK (reserved >= 0),
  CHECK (reserved <= stock)
);
CREATE TABLE reservations (
  id INTEGER PRIMARY KEY,
  sku TEXT NOT NULL REFERENCES products(sku),
  qty INTEGER NOT NULL CHECK (qty > 0),
  status TEXT NOT NULL DEFAULT 'held'
    CHECK (status IN ('held','confirmed','released','expired')),
  expires_at TEXT NOT NULL,
  created_at TEXT NOT NULL DEFAULT (datetime('now'))
);
CREATE INDEX idx_res_expiry ON reservations(status, expires_at);
CREATE INDEX idx_res_sku ON reservations(sku, status);
-- Reserve: run in BEGIN IMMEDIATE; if rowcount = 0 the stock was not there.
--   UPDATE products SET reserved = reserved + :qty
--    WHERE sku = :sku AND stock - reserved >= :qty;
--   INSERT INTO reservations(sku, qty, expires_at) VALUES (:sku, :qty, :exp);
-- Confirm: stock and reserved both drop. Release/expire: only reserved drops.
CREATE VIEW availability AS
SELECT sku, name, stock, reserved, stock - reserved AS available FROM products;
