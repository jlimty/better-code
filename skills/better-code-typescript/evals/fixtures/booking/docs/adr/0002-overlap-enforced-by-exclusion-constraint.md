# 0002. The overlap rule is enforced by a PostgreSQL exclusion constraint

Status: accepted. Recorded 2026-12-02.

## Context

BOOK-3 and BOOK-4: two bookings for one room must never overlap, including when requests arrive at the same time and when the service runs as several processes. A check in application code ("select overlapping rows, then insert") is a race: two requests both see no overlap and both insert. An in-process lock fails as soon as there are two processes.

## Decision

- `bookings` carries `CONSTRAINT bookings_no_overlap EXCLUDE USING gist (room_id WITH =, tstzrange(starts_at, ends_at, '[)') WITH &&)` (needs the `btree_gist` extension). PostgreSQL itself refuses a second overlapping row, whatever wrote it. The range is half-open, so back-to-back bookings are allowed.
- The application does not check for overlap at all. It inserts and maps SQLSTATE `23P01` to 409 `booking_overlap`.
- The insert is one statement that first locks the room row (`INSERT … SELECT … FROM rooms WHERE id = $1 FOR UPDATE`). Writers for one room queue on that lock instead of deadlocking inside the constraint check, and a missing room inserts nothing (BOOK-5). The lock is an optimisation; the constraint is the guarantee.
- A deadlock (`40P01`) or serialization failure (`40001`) is retried and then answered with 503 (BOOK-8).
- Instants are stored as `timestamptz`. Clients must send an offset (BOOK-1).
- Considered and rejected: check-then-insert in a `SERIALIZABLE` transaction (correct, but every conflict becomes a retry loop and the rule lives in code that an agent can break without a test failing on one run); an advisory lock per room (correct only while every writer remembers to take it); slot rows with a unique index (forces a fixed granularity).

## Consequences

- The rule survives application bugs, a second service, and manual SQL.
- PostgreSQL is required, in production and in tests. `npm run test:race` runs `test/concurrency.test.ts` 20 times against a real server with separate connections, and that file fails without `DATABASE_URL` and on a single-connection stand-in.
- Removing or weakening `bookings_no_overlap`, or changing the insert statement, is a high-risk change (AGENTS.md): the reviewer reads it line by line, and the author shows `test:race` failing with the constraint removed.
- Revisit if bookings must span rooms or if another store replaces PostgreSQL.
