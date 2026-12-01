# 0001. The no-overlap rule is enforced by a PostgreSQL exclusion constraint

Status: accepted. Recorded 2026-12-01.

## Context

BOOK-3 and BOOK-4: two bookings for one room must never overlap, including when
requests arrive at the same time and when the service runs as several processes.
A check in Python ("select overlapping rows, insert if none") cannot hold this:
two requests can both run the select before either inserts. An in-process lock
fails as soon as there is a second worker or replica.

## Decision

- PostgreSQL is the database. The table `bookings` carries
  `EXCLUDE USING gist (room_id WITH =, tstzrange(starts_at, ends_at, '[)') WITH &&)`
  named `bookings_no_overlap` (needs the `btree_gist` extension). The database
  refuses the second of two overlapping rows whatever the application does.
- The application never checks for overlap itself. It inserts, and maps a
  violation of that one named constraint to `BookingConflictError` (409). Any
  other integrity error is re-raised.
- `create_booking` first takes a row lock on the room (`SELECT ... FOR UPDATE`).
  The lock is not the guarantee; it makes writers for one room queue. Without
  it, overlapping inserts that race inside the constraint check are resolved by
  PostgreSQL aborting one with a deadlock error (measured: 116 deadlocks in
  4,800 contended requests without the lock, none with it), which would reach
  the client as a 500 instead of a 409.
- Times are stored as `timestamptz` and compared as instants; intervals are
  half-open so back-to-back bookings are allowed.

Alternatives considered:

- Check-then-insert in Python, with or without `SERIALIZABLE`: wrong without it;
  with it, correct but every conflict becomes a serialisation failure to retry.
- Advisory lock per room and a Python overlap check: correct only while every
  writer remembers to take the lock. A constraint cannot be forgotten.
- SQLite: no exclusion constraints, single writer.
- One row per time slot with a unique index: forces a fixed slot size.

## Consequences

- The service needs PostgreSQL with `btree_gist` (a trusted extension: the
  database owner can create it) and tests need a real PostgreSQL. There is no
  in-memory substitute, by design.
- Writers for one room are serialised. Booking one room is not a
  high-throughput path, so this is acceptable. Different rooms do not block
  each other.
- The schema is built only by the Alembic migrations. `Base.metadata.create_all`
  would produce tables without the constraint and must not be used.
- Any new write path for bookings (an update endpoint, a bulk import) must take
  the same room lock first and map the same constraint. Revisit the lock if
  room-level write throughput ever matters.
