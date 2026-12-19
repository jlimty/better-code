# Gates that need a database or another service

Read this when a gate's tests need a service of the project's own (a PostgreSQL database, a local Supabase). Leave the guard off where the store is a file or in memory: nothing is missing there, and the variable would never be set, so the gate would never run.

## Database concurrency rule (for AGENTS.md)

Copy this into the repository's `AGENTS.md` alongside the rules from [typescript.md](typescript.md#rules-for-agentsmd) when requests can write to a database concurrently:

- **A concurrency rule is enforced by the database, and its tests run against the real database, many times.** A constraint, a unique index or a row lock holds the rule. A count or a "check, then insert" in application code never does, and neither does a comment that names a lock the code does not take. When many writers target one parent row (one room, one account), lock that row first, so they queue instead of deadlocking inside the constraint check:

  ```ts
  // One statement: the room row is locked first, so writers for one room queue;
  // the exclusion constraint stays the guarantee. No room row means no insert.
  const { rows } = await db.query<BookingRow>(
    `INSERT INTO bookings (room_id, starts_at, ends_at)
     SELECT id, $2, $3 FROM rooms WHERE id = $1 FOR UPDATE
     RETURNING id, room_id, starts_at, ends_at`,
    [roomId, startsAt, endsAt],
  );
  ```

  A deadlock (`40P01`) or serialization failure (`40001`) never surfaces as a 500. Concurrency tests open separate connections to the same engine production uses (PostgreSQL, or a SQLite *file*). An in-process stand-in such as PGlite, SQLite `:memory:` or a mock has one connection, so "simultaneous" requests run one after another and removing the lock still passes. The concurrency test file fails, not skips, when the database is not configured. The check sits in `beforeAll`, not at the top of the file: `vitest list` (the `rules` gate, which has no database in CI) loads test files on some Vitest versions, and a top-level throw would fail the listing.

  ```ts
  beforeAll(() => {
    if (!process.env.DATABASE_URL) {
      throw new Error("concurrency tests need DATABASE_URL: an in-process stand-in cannot race");
    }
  });
  ```

  One green run proves nothing about a race. The `test:race` gate runs these tests 20 times, inside `npm run check` and in CI. Show it failing once with the lock or constraint removed.

## The guard

Put `scripts/needs-env.sh` (`templates/needs-env.sh`) in front of the gate's command in `package.json`. It takes the gate's name, the variable that configures the service, any env files the tests load themselves, then `--` and the command. It only checks that the variable has a value, in the environment or in those files; the tests still load it themselves:

```json
"test": "sh scripts/needs-env.sh test DATABASE_URL -- sh -c 'vitest run --coverage; s=$?; node scripts/coverage-critical.mjs || s=1; exit $s'",
"test:race": "sh scripts/needs-env.sh test:race DATABASE_URL -- sh -c 'i=1; while [ $i -le 20 ]; do vitest run --coverage.enabled=false test/concurrency.test.ts || { echo \"test:race: failed on run $i\" >&2; exit 1; }; i=$((i + 1)); done'"
```

- With the variable set, the command runs and its exit status is the gate's. A variable that points at a database that is down still runs the command, which fails.
- With it unset, the gate prints `test:race: not run: DATABASE_URL is not set …` and exits 0, and `check` lists it under `check: not run:` and goes on.
- With `CI` set, the command always runs, and the tests fail without the database. Where the CI system does not set `CI` itself, set `CI=true` in the job, or the job passes without running a test. The same goes for anything else that must not skip, such as a release script.

Pass the guard the project's whole `test` command. Where adoption added [diff coverage](adoption.md#coverage-on-changed-code), that includes the diff step.

Two things to decide:

- **Name the env files the tests load** (`… DATABASE_URL .env .env.local -- …`). Where a Vitest setup file loads `.env.local` and the script is not told, a machine that has the database skips the gate.
- **Guard a gate that cannot pass without the service.** In a service whose suite mostly talks to the database, that is `test` as well as `test:race`: the coverage floor is measured over the whole suite, so `test` cannot pass without the database whichever tests could still run. The few tests that need no database are then not run there either. Where only a few tests need the service, do not guard `test`. Keep those few in a Vitest config of their own, excluded from the default suite, run it as its own gate with the guard, and name that config in the `rules` script, beside the default one. When adopting a rule that needs the database and no database runs locally, put its test in that guarded config listed in `rules` — never back an HTTP test with an in-memory store or mock to make `test` pass locally.

## Prove the guard

Where `test:race` uses the database, run it twice more besides removing the lock or constraint: with `CI=true` and `DATABASE_URL` set nowhere (not in the environment, not in an env file the guard names), and with `DATABASE_URL` pointing at a port nothing listens on. Each must fail, not pass on a stand-in or print `not run`. Neither needs a running database.

## Tests that share a database

If tests share one database, set `fileParallelism: false` in the Vitest config, or give each worker its own database.

## The CI job

`test`, `test-race`, `mutation`, and `test-server` where its test needs the database, run against the real engine:

```yaml
  test-race:
    runs-on: ubuntu-24.04
    timeout-minutes: 15
    services:
      postgres:
        image: postgres:18@sha256:<digest>
        env:
          POSTGRES_PASSWORD: postgres
        ports:
          - 5432:5432
        options: >-
          --health-cmd "pg_isready --username postgres"
          --health-interval 2s
          --health-timeout 2s
          --health-retries 30
    env:
      DATABASE_URL: postgres://postgres:postgres@localhost:5432/postgres
    steps:
      # checkout, setup-node, npm ci as in the gate job in ci-cd.md
      - run: npm run test:race
```
