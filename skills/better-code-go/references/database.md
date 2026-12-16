# Gates that need a database or another service

Read this when a gate's tests need a service of the project's own (a PostgreSQL database, Redis, etc.). Leave the guard off where the store is a file or in memory: nothing is missing there, and the variable would never be set, so the gate would never run.

## Database concurrency rule (for AGENTS.md)

Copy this into the repository's `AGENTS.md` alongside the rules from [go.md](go.md#rules-for-agentsmd) when requests can write to a database concurrently:

- **A concurrency rule is enforced by the database, and its tests run against the real database, many times.** A constraint, a unique index or a row lock holds the rule. A count or a "check, then insert" in Go never does, an in-process `sync.Mutex` does not protect multiple instances, and neither does a comment that names a lock the code does not take. When many writers target one parent row (one room, one account), lock that row first inside the transaction so writers queue instead of deadlocking inside the constraint check:

  ```go
  // Lock the parent row first so concurrent writers for one room queue;
  // the exclusion constraint stays the guarantee.
  var id string
  if err := tx.QueryRow(ctx, `SELECT id FROM rooms WHERE id = $1 FOR UPDATE`, roomID).Scan(&id); err != nil {
      return fmt.Errorf("lock room: %w", err)
  }
  ```

  A deadlock (`40P01`) or serialization failure (`40001`) never surfaces as a 500. Concurrency tests open separate connections to the same engine production uses (PostgreSQL, or a SQLite *file*). An in-process fake or SQLite `:memory:` has no real database contention, so removing the lock or constraint still passes. When `DATABASE_URL` (or `TEST_DATABASE_URL`) is unset, the test calls `t.Fatal(...)` naming the variable — never `t.Skip(...)`.

  One green run proves nothing about a race. Run the concurrency tests repeatedly under `-race` as the `test-race` gate (`go test -race -count=20`), inside `make check` and in CI. Show it failing once with the lock or constraint removed.

## The guard

Put `scripts/needs-env.sh` (`templates/needs-env.sh`) in front of the gate's recipe in the Makefile. It takes the gate's name, the variable that configures the service, any env files the tests load themselves, then `--` and the command. It only checks that the variable has a value, in the environment or in those files; the tests still load it themselves:

```make
.PHONY: test-race
test-race:
	@sh scripts/needs-env.sh test-race DATABASE_URL -- sh -c '\
		out=$$(go test -race $(GO_TEST_TAGS) -count=20 ./internal/store -run TestConcurrent 2>&1); \
		status=$$?; \
		printf "%s\n" "$$out"; \
		[ "$$status" -eq 0 ] || exit "$$status"; \
		printf "%s\n" "$$out" | grep -E "^ok[[:space:]]" | grep -qv "\[no tests to run\]" || { \
			echo "test-race: no concurrency tests ran (check -run and GO_TEST_TAGS)" >&2; exit 1; \
		}'
```

- `go test` exits 0 with `[no tests to run]` or `[no test files]` when `-run` matches nothing or a build tag (such as `//go:build integration`) leaves the tests out. The check above requires at least one package to report `ok` without `[no tests to run]`, and passes `$(GO_TEST_TAGS)` (or an explicit `-tags=integration` if `GO_TEST_TAGS` is not set for `test`).

- With `DATABASE_URL` set, the command runs and its exit status is the gate's. A variable that points at a database that is down still runs the command, which fails.
- With it unset locally, the gate prints `test-race: not run: DATABASE_URL is not set …` and exits 0, and `make check` lists it under `check: not run:` and goes on.
- With `CI` set, the command always runs, and the tests fail without the database. Where the CI system does not set `CI` itself, set `CI=true` in the job, or the job passes without running a test.

Two things to decide:

- **Name the env files the tests load** (`… DATABASE_URL .env -- …`). Where tests load `.env` and the script is not told, a machine that has the database skips the gate.
- **Guard a gate that cannot pass without the service.** Where the whole test suite talks to the database, guard `test` as well as `test-race` (keep `make rules` unguarded; see the `flag.Lookup("test.list")` note in [go.md](go.md#makefile-targets)). Where only integration/database tests need the service, do not guard `test`: put them behind a build tag (e.g. `//go:build integration`) in their own guarded target (`test-integration` / `test-race`) listed in `CHECK_GATES` with that tag passed to `go test` (and check that at least one test actually ran, as above), and pass `-tags=integration` to `make rules` (`GO_TEST_TAGS`) if those tests cover spec rules. Never back a database-rule test with an in-memory fake just to make `make test` pass locally.

## Prove the guard

Where `test-race` uses the database, run it twice more besides removing the lock or constraint: with `CI=true` and `DATABASE_URL` set nowhere (not in the environment, not in an env file the guard names), and with `DATABASE_URL` pointing at a port nothing listens on. Each must fail, not pass on a stand-in or print `not run`. Neither needs a running database.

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
      # checkout, setup-go as in ci-cd.md
      - run: make test-race
```
