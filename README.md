# SQL Days 46-50

Daily engineering programs by **Mashhood Ali**. One real, tested program per day, industrial patterns, no toy examples.

## Programs

| Day | Program | What it does |
|---|---|---|
| 46 | [Inventory Reservations That Cannot Oversell](day-46-inventory-reservations/) | Atomic UPDATE guard so check-and-decrement is one statement, CHECK/FK constraints as second defence, expiry index for the sweeper query. |

## Day 46 design notes

Atomic UPDATE guard so check-and-decrement is one statement, CHECK/FK constraints as second defence, expiry index for the sweeper query.

**Verified run:**

```text
inventory-reservations: all tests passed (atomic oversell guard, release, CHECK/FK constraints, expiry index used)
```

![Day 46 actual test output](docs/screenshots/day-46-output.svg)

Run it:

```bash
cd day-46-inventory-reservations
python3 test_reservations.py  # real SQLite verification
```

## Day 47: Double-Entry Ledger

[`day-47-double-entry-ledger/`](day-47-double-entry-ledger/) - accounting
invariants enforced by the database itself: entries must balance before
posting, posted entries are immutable (corrections are reversing entries),
amounts are positive integer minor units, and a unique `external_ref` makes
posting idempotent. Includes account-balance and trial-balance views.

![Day 47 actual verification output](docs/screenshots/day-47-output.svg)

```bash
cd day-47-double-entry-ledger
python3 verify.py
```

## Day 49: Inventory Reservations Without Oversell

[`day-49-inventory-reservations/`](day-49-inventory-reservations/) - the
warehouse problem of promising the same unit twice, solved inside the
database instead of trusting every client. Stock on hand is derived from an
append-only movement ledger, reservations are refused by trigger when they
exceed availability, expired reservations release stock automatically
through the availability view, and issues cannot drive physical stock
negative. Includes the morning reorder report. `verify.py` proves every
invariant against in-memory SQLite, including the exact-fit and
oversell-by-one cases.

![Day 49 actual test output](docs/screenshots/day-49-output.svg)

```bash
cd day-49-inventory-reservations
python3 verify.py
```
