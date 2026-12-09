# Python details for better-code-python

## Rules for AGENTS.md

Lint cannot check these. Copy the ones that fit the project into its AGENTS.md: a rule about HTTP handlers, a database or concurrent writers does not belong in a command-line tool that has none.

1. **A concurrency rule is enforced by the database, and writers that race are ordered, not retried blindly.** A constraint, a unique index or a row lock holds the rule; a count or a "check, then insert" in Python never does, and neither does a comment that names a lock the code does not take. When many writers target one parent row (one room, one account), lock that row first so they queue instead of deadlocking inside the constraint check. Retrying `40P01` (deadlock) or `40001` (serialization failure) alone is not enough under contention, and neither may surface as a 500. The concurrency tests run against the real database, which they find in `TEST_DATABASE_URL`: a database whose name ends in `_test`, in the form the driver takes (`postgresql+psycopg://postgres:postgres@localhost:5432/app_test` through SQLAlchemy). The project's CI sets it to a PostgreSQL service. Without it the tests fail with a message naming the variable; they never skip.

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

   One green run proves nothing about a race: the concurrency tests run 20 times in a row as the `test-race` gate (below), inside `make check` and in CI. Show it failing once with the lock or constraint removed.

2. **"Today" and day boundaries come from one named business zone, passed in.** `datetime.now(UTC)` for instants; `datetime.now(ZoneInfo(BUSINESS_TZ)).date()` for "today". Never `date.today()` or a naive `datetime.now()` (ruff `DTZ` catches those, the rule covers which zone). Add `tzdata` as a dependency so the host's zone database does not matter, and a `test-tz` target that runs the date-dependent tests under two zones:

   ```make
   test-tz: ## Date-dependent tests under two time zones
   	TZ=UTC uv run pytest -q -m tz
   	TZ=Pacific/Kiritimati uv run pytest -q -m tz
   ```

   Each date-boundary rule gets a test at the boundary itself (due today is not overdue).

3. **No work at import time.** In a web service, the ASGI app is built by a factory (`uvicorn --factory app.main:create_app`); importing a module opens no database, creates no file and reads no required setting.

4. **Every suppression is specific and logged.** `# noqa: <code>`, `# type: ignore[<code>]`, a `filterwarnings` ignore or `pragma: no cover` names the exact rule, carries a one-line reason, and gets a row in `docs/ai-review-log.md`. Blanket forms fail lint (`PGH`).

## Lint additions

Merge into the project's ruff config (it usually already selects `E`, `F`, `B`, `S`, `DTZ`, `UP` and more):

```toml
[tool.ruff.lint]
extend-select = [
    "BLE",  # `except Exception:` / bare except that does not re-raise
    "PGH",  # blanket `# type: ignore` and `# noqa`
    "TID",  # banned APIs, below
    "B",    # B904: `raise ... from` inside except
    "DTZ",  # naive datetimes, date.today()
    "S",    # S110 try-except-pass, S105 obvious hard-coded secrets
]

[tool.ruff.lint.flake8-tidy-imports.banned-api]
"contextlib.suppress".msg = "Handle the error or log it; suppress() discards it silently."

[tool.ruff.lint.per-file-ignores]
"scripts/**" = ["T201", "S603"]  # gate scripts print results and run fixed commands
```

Show `BLE001` and `TID251` failing once (`except Exception: return None`, `with contextlib.suppress(OSError):`); neither is on by default.

## Tool pinning

uv verifies every file in `uv.lock` by sha256, so pinning a Python tool means adding it to the dev group and installing with `--locked`:

```sh
uv add --dev ruff mypy pytest pytest-cov coverage pip-audit mutmut
uv sync --locked          # in make install and in CI; fails if uv.lock is stale
```

Pin uv itself in two places, the same version:

```toml
[tool.uv]
required-version = "==0.11.32"   # an example: pin the version `uv --version` prints
```

and the same `version:` on `astral-sh/setup-uv` in every CI job. gitleaks is not a Python package: it runs as a container pinned by digest (`templates/gitleaks.Dockerfile` → `tools/gitleaks/Dockerfile`). To read the current digest without Docker:

```sh
tok=$(curl -fsS "https://ghcr.io/token?scope=repository:gitleaks/gitleaks:pull" | python3 -c 'import json,sys; print(json.load(sys.stdin)["token"])')
curl -fsSI -H "Authorization: Bearer $tok" \
  -H 'Accept: application/vnd.oci.image.index.v1+json' \
  https://ghcr.io/v2/gitleaks/gitleaks/manifests/v8.30.1 | grep -i docker-content-digest
```

## Makefile targets

```make
# Leave test-race out of check, CI and the required checks when nothing can
# write shared state at the same time (see SKILL.md).
check: lint typecheck test test-race audit secrets rules ## Every blocking gate

# Coverage is switched on here, not left to addopts, so the total floor
# ([tool.coverage.report] fail_under) is always measured.
test: ## Tests with the total floor, then each critical module from its own tests
	uv run pytest --cov --cov-report=term-missing
	uv run python scripts/coverage_critical.py

# Only when requests can write shared state at the same time (see SKILL.md).
# A race or deadlock that fails one run in five passes a single run.
test-race: ## The concurrency tests 20 times in a row; one failure is a bug
	@i=1; while [ $$i -le 20 ]; do \
		uv run pytest -q -p no:cacheprovider --no-cov tests/test_concurrency.py || { echo "test-race: failed on run $$i" >&2; exit 1; }; \
		i=$$((i + 1)); \
	done

audit: ## pip-audit over the locked dependencies, hashes required
	@req=$$(mktemp "$${TMPDIR:-/tmp}/audit.XXXXXX") && trap 'rm -f "$$req"' EXIT && \
	uv export --locked --format requirements-txt --no-emit-project --quiet > "$$req" && \
	uv run --locked pip-audit --strict --require-hashes --disable-pip --progress-spinner off -r "$$req"

# gitleaks as a container pinned by digest. Run from the repository root on
# `.`, so the worktree allowlist sees relative paths. Needs Docker: without it
# the target fails, which is the point (a missing tool is not a pass).
GITLEAKS_IMAGE := $(shell sed -n 's/^FROM //p' tools/gitleaks/Dockerfile)
# In a linked git worktree, .git is a file that points at the main checkout's
# .git directory, outside this folder: mount that directory at its own path
# too, or the history scan cannot read the repository. In an ordinary checkout
# it is ./.git and the extra mount changes nothing.
GIT_COMMON = $(shell git rev-parse --path-format=absolute --git-common-dir 2> /dev/null)
GITLEAKS = docker run --rm --user "$$(id -u):$$(id -g)" -v "$$PWD:/repo:ro" -v "$(GIT_COMMON):$(GIT_COMMON):ro" -w /repo $(GITLEAKS_IMAGE)
secrets: ## gitleaks over git history and the working tree (needs Docker)
	@[ -n "$(GITLEAKS_IMAGE)" ] || { echo "secrets: no FROM line in tools/gitleaks/Dockerfile" >&2; exit 1; }
	@[ -d "$(GIT_COMMON)" ] || { echo "secrets: not a git repository, or git is older than 2.31" >&2; exit 1; }
	$(GITLEAKS) git --redact -v .
	$(GITLEAKS) dir --redact -v --config scripts/gitleaks-worktree.toml .

# Every spec rule needs a test whose own name carries its ID. The listing is
# captured first, so its exit status is kept (a pipe would lose it).
rules: ## Every rule in docs/spec.md has a test named after it, and no test names a missing rule
	@out=$$(uv run pytest --collect-only -q -o addopts= -m "not skip") || { printf '%s\n' "$$out" >&2; echo "rules: pytest listing failed" >&2; exit 1; }; \
	printf '%s\n' "$$out" | grep '::' | sed -e 's/\[.*$$//' -e 's/.*:://' | sh scripts/rule-coverage.sh docs/spec.md

# Report only, not part of check. mutmut exits 0 even when every mutant is
# "not checked", so the run must show at least one tested mutant. It runs in a
# zone far from UTC: on a UTC runner, a mutant that swaps the business zone for
# the host's zone survives and looks equivalent.
mutation: ## Mutation testing over [tool.mutmut] source_paths
	rm -rf mutants
	TZ=Pacific/Kiritimati uv run mutmut run --max-children 1
	@res=$$(uv run mutmut results --all true) || exit 1; \
	echo "$$res" | awk -F': ' '{print $$2}' | sort | uniq -c; \
	tested=$$(echo "$$res" | grep -cE ': (killed|survived|timeout|suspicious)$$') || true; \
	[ "$$tested" -gt 0 ] || { echo "mutation: no mutant was tested; a failure, not a score" >&2; exit 1; }; \
	survived=$$(echo "$$res" | grep -E ': survived$$' || true); \
	[ -z "$$survived" ] || { echo "survived (add a test or log it as equivalent):"; echo "$$survived"; }
```

Add `rules` to the `check` target. Why each detail is there:

- `audit` exports and runs with `--locked`: both fail when `uv.lock` is out of date with `pyproject.toml`, so the audit never reads one dependency set while the project uses another.
- `test-race` counts its runs in the shell (`while`), not with `seq`: where `seq` is missing, a `for` over its output runs nothing and passes.
- `pytest --collect-only -q` prints one `path::Class::name[params]` line per test, plus a summary and any collection errors. `grep '::'` keeps the test lines; `sed` removes the `[params]` suffix and everything up to the last `::`, so only the function name is left. A class, a module or a file name does not count, and neither does a parametrize id.
- `-o addopts=` clears the project's pytest `addopts`. They may carry a coverage floor (`--cov-fail-under`), and collecting without running any test would fail that floor, so the listing would exit non-zero for the wrong reason.
- The listing runs first and its status is checked. A test file that does not import or collect then fails the gate with `rules: pytest listing failed`, instead of a pipe hiding the error and the gate reporting missing tests. Only stdout is captured: warnings from `uv` and plugins go to stderr, straight to the terminal, so none of them is read as a test name.
- The ID starts a word in the function name, after `test_` or another underscore: `test_book3_rejects_overlap`. `test_rebook3` does not count, because the `e` before `book` is a letter.
- Tests in `tests/` that need no database are listed too: collection imports the test files but does not run them.
- `-m "not skip"` leaves out tests marked `@pytest.mark.skip`, also through a class or module `pytestmark`, so they cover no rule. `@pytest.mark.skipif` and `xfail` tests still count, and a `pytest.skip()` call inside a test body is invisible to the gate: the reviewer checks those.
- `-m` also drops a `skip` marker that a `conftest.py` hook adds at collection, so a test skipped that way (for example when `TEST_DATABASE_URL` is unset) shows its rules as uncovered. A test that needs the database fails without it instead (rule 1 above); collection does not run it, so the CI `rules` job needs no database. Any other skip by environment goes on the test as `@pytest.mark.skipif`.

`.gitignore` gets `.venv/`, `.coverage*`, `htmlcov/`, `mutants/`, the tool caches and `.env`; keep the gitleaks worktree allowlist in step.

## Critical-module coverage

```toml
[tool.coverage.run]
source = ["src"]                     # every file counts, imported or not

[tool.coverage.report]
fail_under = 90                      # the total, over the whole suite

[[tool.critical-coverage]]
path = "src/app/booking.py"          # a file, or "src/app/billing/*"
tests = ["tests/test_booking.py", "tests/test_concurrency.py"]
min = 95
```

`scripts/coverage_critical.py` runs only the listed tests under a coverage config of its own (branch coverage, only that path), so the project's `source`, `omit` or `fail_under` cannot loosen it. A file the path matches that no test imports is measured as uncovered, not left out. It fails when those tests fail, when the path matches no Python file, or when coverage is below `min`. `make test` passes `--cov` itself, so the total floor does not depend on `addopts`; set `[tool.coverage.run] source = ["src"]` so the total counts every file. API-level tests are fine; list the test files that exercise that module's rules, not every file that happens to reach it.

## Mutation testing

Run it as a report on the critical modules that hold logic. A module with nothing to mutate (only locking and storage calls) stays off `source_paths`, with the reason in a comment.

```toml
[tool.mutmut]
source_paths = ["src/app/booking.py", "src/app/schemas.py"]
also_copy = ["src", "alembic.ini", "migrations"]   # everything the tests import or read
pytest_add_cli_args = [
    "--no-cov",                                    # the coverage floor means nothing on mutated code
    "-W", "ignore::pytest.PytestUnraisableExceptionWarning",  # if filterwarnings = error
]
```

`--max-children 1` (in the Makefile) matters whenever tests share a database or files: parallel workers break each other's tests, and mutmut counts those failures as kills. `TZ=Pacific/Kiritimati` (UTC+14) matters whenever a rule depends on a zone: under `TZ=UTC`, a mutant that uses the host's zone instead of the business zone survives, and with a business zone like Europe/London it looks equivalent for half the year. A "survived" mutant means a change to the code left every test green: add the test that kills it, or record it as equivalent (no behaviour change) in the AI review log. Record the first score in the log as a baseline. Report a run with zero tested mutants as a failure, never as a score.
