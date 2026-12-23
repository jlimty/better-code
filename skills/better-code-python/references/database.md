# Gates that need a database or another service

Read this when a gate's tests need a service of the project's own (a PostgreSQL database, Redis, etc.). Leave the guard off where the store is a file or in memory: nothing is missing there, and the variable would never be set, so the gate would never run.

## Database concurrency rule

When requests can write to a database concurrently, copy this into the repository's `docs/special-cases.md` as "Database writes", alongside the rules from [python.md](python.md#rules-for-agentsmd):

- **A concurrency rule is enforced by the database, and writers that race are ordered, not retried blindly.** A constraint, a unique index or a row lock holds the rule; a count or a "check, then insert" in Python never does, and neither does a comment that names a lock the code does not take. When many writers target one parent row (one room, one account), lock that row first so they queue instead of deadlocking inside the constraint check. Retrying `40P01` (deadlock) or `40001` (serialization failure) alone is not enough under contention, and neither may surface as a 500. The concurrency tests run against the real database, which they find in `TEST_DATABASE_URL`: a database whose name ends in `_test`, in the form the driver takes (`postgresql+psycopg://postgres:postgres@localhost:5432/app_test` through SQLAlchemy). An in-process stand-in such as SQLite `:memory:` or a mock cannot race. The project's CI sets `TEST_DATABASE_URL` to a PostgreSQL service. Without it the tests fail with a message naming the variable; they never skip.

  ```python
  def create_booking(session: Session, room_id: uuid.UUID, data: BookingCreate) -> Booking:
      # Orders concurrent writers for one room; the exclusion constraint stays the guarantee.
      if session.scalar(select(Room.id).where(Room.id == room_id).with_for_update()) is None:
          raise RoomNotFoundError
      session.add(booking := Booking(room_id=room_id, **data.model_dump()))
      try:
          session.commit()
      except IntegrityError as exc:
          session.rollback()
          if _violated_constraint(exc) == BOOKING_OVERLAP_CONSTRAINT:
              raise BookingConflictError from exc
          raise
      return booking
  ```

  One green run proves nothing about a race: the concurrency tests run 20 times in a row as the `test-race` gate, inside `make check` and in CI. Show it failing once with the lock or constraint removed.

## The guard

Put `scripts/needs-env.sh` (`templates/needs-env.sh`) in front of the gate's recipe in the Makefile. It takes the gate's name, the variable that configures the service, any env files the tests load themselves, then `--` and the command. It only checks that the variable has a value, in the environment or in those files; the tests still load it themselves:

```make
.PHONY: test test-race
test: ## Tests with the total floor, then each critical module from its own tests
	@sh scripts/needs-env.sh test TEST_DATABASE_URL -- sh -c '\
		status=0; \
		uv run pytest --cov --cov-report=term-missing $(PYTEST_SELECT) || status=1; \
		uv run python scripts/coverage_critical.py || status=1; \
		exit $$status'

test-race: ## The concurrency tests 20 times in a row; one failure is a bug
	@sh scripts/needs-env.sh test-race TEST_DATABASE_URL -- sh -c '\
		i=1; while [ $$i -le 20 ]; do \
			uv run pytest -q -p no:cacheprovider --no-cov tests/test_concurrency.py || { echo "test-race: failed on run $$i" >&2; exit 1; }; \
			i=$$((i + 1)); \
		done'
```

- With `TEST_DATABASE_URL` set, the command runs and its exit status is the gate's. A variable that points at a database that is down still runs the command, which fails.
- With it unset locally, the gate prints `test-race: not run: TEST_DATABASE_URL is not set …` and exits 0, and `make check` lists it under `check: not run:` and goes on.
- With `CI` set, the command always runs, and the tests fail without the database. Where the CI system does not set `CI` itself, set `CI=true` in the job, or the job passes without running a test.

Two things to decide:

- **Name the env files the tests load** (`… TEST_DATABASE_URL .env -- …`). Where `conftest.py` or `pydantic-settings` loads `.env` and the script is not told, a machine that has the database skips the gate.
- **Guard a gate that cannot pass without the service.** In a service whose suite mostly talks to the database, that is `test` as well as `test-race`: the coverage floor is measured over the whole suite, so `test` cannot pass without the database whichever tests could still run. Where only a few tests need the service, do not guard `test`: keep those tests in a separate marker or folder (e.g. `tests/integration/`) run as its own guarded target (`test-integration`) listed in `CHECK_GATES`, while ensuring `rules` still collects every test that covers a spec rule. Never back a database-rule test with an in-memory store or mock just to make `make test` pass locally.

## Prove the guard

Where `test-race` uses the database, run it twice more besides removing the lock or constraint: with `CI=true` and `TEST_DATABASE_URL` set nowhere (not in the environment, not in an env file the guard names), and with `TEST_DATABASE_URL` pointing at a port nothing listens on. Each must fail, not pass on a stand-in or print `not run`. Neither needs a running database.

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
          POSTGRES_DB: app_test
        ports:
          - 5432:5432
        options: >-
          --health-cmd "pg_isready --username postgres"
          --health-interval 2s
          --health-timeout 2s
          --health-retries 30
    env:
      TEST_DATABASE_URL: postgresql+psycopg://postgres:postgres@localhost:5432/app_test
    steps:
      # checkout, setup-uv, make install as in the gate job in ci-cd.md
      - run: make test-race
```
