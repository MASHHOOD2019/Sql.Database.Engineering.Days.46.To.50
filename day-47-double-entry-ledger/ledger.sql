-- Double-entry ledger (SQLite dialect).
--
-- Invariants enforced by the database itself, not by callers:
--  1. Every journal entry balances: total debits = total credits.
--     Checked by a trigger when an entry is posted (draft -> posted),
--     because lines are inserted one at a time and cannot balance
--     mid-insert.
--  2. Posted entries are immutable: lines of a posted entry cannot be
--     inserted, updated or deleted. Corrections are new reversing entries.
--  3. An entry needs at least two lines, each line is debit XOR credit,
--     and amounts are positive integer minor units (no float money).
--  4. Idempotency: external_ref is UNIQUE, so replaying a posting request
--     cannot double-post.
PRAGMA foreign_keys = ON;

CREATE TABLE accounts (
    id          INTEGER PRIMARY KEY,
    code        TEXT NOT NULL UNIQUE,
    name        TEXT NOT NULL,
    normal_side TEXT NOT NULL CHECK (normal_side IN ('debit', 'credit'))
);

CREATE TABLE journal_entries (
    id           INTEGER PRIMARY KEY,
    external_ref TEXT NOT NULL UNIQUE,
    memo         TEXT NOT NULL,
    status       TEXT NOT NULL DEFAULT 'draft'
                 CHECK (status IN ('draft', 'posted')),
    created_at   TEXT NOT NULL DEFAULT (datetime('now'))
);

CREATE TABLE journal_lines (
    id         INTEGER PRIMARY KEY,
    entry_id   INTEGER NOT NULL REFERENCES journal_entries(id),
    account_id INTEGER NOT NULL REFERENCES accounts(id),
    debit      INTEGER NOT NULL DEFAULT 0 CHECK (debit >= 0),
    credit     INTEGER NOT NULL DEFAULT 0 CHECK (credit >= 0),
    CHECK ((debit > 0) <> (credit > 0))
);
CREATE INDEX idx_lines_entry   ON journal_lines(entry_id);
CREATE INDEX idx_lines_account ON journal_lines(account_id);

CREATE TRIGGER trg_post_balanced
BEFORE UPDATE OF status ON journal_entries
WHEN NEW.status = 'posted' AND OLD.status = 'draft'
BEGIN
    SELECT RAISE(ABORT, 'entry must have at least two lines')
    WHERE (SELECT COUNT(*) FROM journal_lines WHERE entry_id = NEW.id) < 2;
    SELECT RAISE(ABORT, 'entry does not balance')
    WHERE (SELECT COALESCE(SUM(debit), 0) FROM journal_lines WHERE entry_id = NEW.id)
       <> (SELECT COALESCE(SUM(credit), 0) FROM journal_lines WHERE entry_id = NEW.id);
END;

CREATE TRIGGER trg_no_unpost
BEFORE UPDATE OF status ON journal_entries
WHEN OLD.status = 'posted' AND NEW.status <> 'posted'
BEGIN
    SELECT RAISE(ABORT, 'posted entries are immutable');
END;

CREATE TRIGGER trg_lines_immutable_insert
BEFORE INSERT ON journal_lines
WHEN (SELECT status FROM journal_entries WHERE id = NEW.entry_id) = 'posted'
BEGIN
    SELECT RAISE(ABORT, 'cannot add lines to a posted entry');
END;

CREATE TRIGGER trg_lines_immutable_update
BEFORE UPDATE ON journal_lines
WHEN (SELECT status FROM journal_entries WHERE id = OLD.entry_id) = 'posted'
BEGIN
    SELECT RAISE(ABORT, 'cannot modify lines of a posted entry');
END;

CREATE TRIGGER trg_lines_immutable_delete
BEFORE DELETE ON journal_lines
WHEN (SELECT status FROM journal_entries WHERE id = OLD.entry_id) = 'posted'
BEGIN
    SELECT RAISE(ABORT, 'cannot delete lines of a posted entry');
END;

-- Balance per account, signed by the account's normal side.
CREATE VIEW account_balances AS
SELECT a.code, a.name,
       SUM(CASE WHEN a.normal_side = 'debit'
                THEN l.debit - l.credit
                ELSE l.credit - l.debit END) AS balance_minor
FROM accounts a
JOIN journal_lines l   ON l.account_id = a.id
JOIN journal_entries e ON e.id = l.entry_id AND e.status = 'posted'
GROUP BY a.id;

-- Trial balance: must always net to zero across all accounts.
CREATE VIEW trial_balance AS
SELECT SUM(l.debit) AS total_debits,
       SUM(l.credit) AS total_credits,
       SUM(l.debit) - SUM(l.credit) AS difference
FROM journal_lines l
JOIN journal_entries e ON e.id = l.entry_id AND e.status = 'posted';
