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
