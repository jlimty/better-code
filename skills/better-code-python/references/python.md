# Python details for better-code-python

## Rules for AGENTS.md

Lint cannot check these. Copy the ones that fit the project: a rule about HTTP handlers, a database or concurrent writers does not belong in a command-line tool that has none. Rules 3 and 6 go in `AGENTS.md`, under "Every change". The others go in `docs/special-cases.md` (add to a section that is already there), and `AGENTS.md` names each section beside what calls for it:

| Rule | Section | What calls for it |
|---|---|---|
| 1 | Database writes | Writing to the database, or changing a constraint, lock or concurrency test |
| 2 | Dates and time zones | Using the current date or time, a day boundary or a time zone |
| 4 | Gates, lint and baselines | Suppressing a lint, type, warning or coverage finding |
| 5 | New library calls | Using a library API the project has not used yet |

1. **Database concurrency:** if the project writes to a database concurrently, copy the concurrency rule from [database.md](database.md#database-concurrency-rule).

2. **"Today" and day boundaries come from one named business zone, passed in.** `datetime.now(UTC)` for instants; `datetime.now(ZoneInfo(BUSINESS_TZ)).date()` for "today". Never `date.today()` or a naive `datetime.now()` (ruff `DTZ` catches those, the rule covers which zone). Add `tzdata` as a dependency so the host's zone database does not matter, and a `test-tz` target that runs the date-dependent tests under two zones:

   ```make
   .PHONY: test-tz
   test-tz: ## Date-dependent tests under two time zones
   	TZ=UTC uv run pytest -q -m tz
   	TZ=Pacific/Kiritimati uv run pytest -q -m tz
   ```

   Each date-boundary rule gets a test at the boundary itself (due today is not overdue).

3. **No work at import time.** In a web service, the ASGI app is built by a factory (`uvicorn --factory app.main:create_app`); importing a module opens no database, creates no file and reads no required setting.

4. **Every suppression is specific and logged.** `# noqa: <code>`, `# type: ignore[<code>]`, a `filterwarnings` ignore or `pragma: no cover` names the exact rule, carries a one-line reason, and gets a row in `docs/ai-review-log.md`. Blanket forms fail lint (`PGH`).

5. **Where warnings are errors, check each new library call against the locked version.** If pytest runs with `filterwarnings = ["error"]`, a deprecated API fails every test that reaches it. Before adding a call, check the library's changelog or docs for the version `uv.lock` pins, and use the replacement the deprecation names rather than an ignore. Code that only database-backed tests reach may fail first in CI. For example, SQLAlchemy 2.1 deprecates `Result.tuples()`, `Result.t`, `Row._tuple()` and `Row._t`; typed rows support direct unpacking:

   ```python
   for a, b in session.execute(select(Model.a, Model.b)):
       ...
   ```

6. **HTTP tests:** if the project serves HTTP requests, copy the HTTP test rule from [http-server.md](http-server.md#rule-for-agentsmd).

## Lint additions

Merge into the project's ruff config (it usually already selects `E`, `F`, `B`, `S`, `DTZ`, `UP` and more):

```toml
[tool.ruff.lint]
extend-select = [
    "BLE",  # `except Exception:` that does not re-raise (a bare `except:` is E722)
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

Show `BLE001` and `TID251` failing once (`except Exception: return None`, `with contextlib.suppress(OSError):`). Keep `BLE` in `extend-select`: Ruff 0.17.7 has `BLE001` on by default (tried on 14 December 2026), but an older Ruff does not, and a project that sets `select` turns the defaults off. `TID251` flags nothing until its banned list is set. `S105` is not the secrets gate: it matches variable names in `.py` files only, so a token in `.env.example` or under a neutral name passes.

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

and the same `version:` on `astral-sh/setup-uv` in every CI job. gitleaks is not a Python package: `scripts/secrets.sh` downloads the release pinned in `tools/gitleaks/checksums.txt` (from `templates/gitleaks-checksums.txt`), checks its SHA-256 and keeps the binary in the user cache folder. It needs no Docker. The file is the release's own `gitleaks_X.Y.Z_checksums.txt`. To move to a newer release, read the [gitleaks releases](https://github.com/gitleaks/gitleaks/releases) for the current version and replace the file:

```sh
curl -fsSL -o tools/gitleaks/checksums.txt \
  https://github.com/gitleaks/gitleaks/releases/download/v8.30.1/gitleaks_8.30.1_checksums.txt
```

## Makefile targets

```make
# Leave test-race out of CHECK_GATES, CI and the required checks when nothing
# can write shared state at the same time (see SKILL.md).
# Every gate runs even when an earlier one fails, so a lint finding cannot hide
# what audit reports; check fails when any gate failed, and names them.
CHECK_GATES := lint typecheck test test-race audit secrets rules
.PHONY: check lint typecheck test test-race audit secrets rules mutation $(CHECK_GATES)
check: ## Every blocking gate
	@tmp=$$(mktemp -d "$${TMPDIR:-/tmp}/check.XXXXXX") || exit 1; \
	trap 'rm -rf "$$tmp"' EXIT; \
	trap 'exit 130' HUP INT TERM; \
	failed=; skipped=; \
	for gate in $(CHECK_GATES); do \
		: > "$$tmp/not-run"; \
		if ! CHECK_NOT_RUN="$$tmp/not-run" $(MAKE) --no-print-directory $$gate; then \
			failed="$$failed $$gate"; \
		elif [ -s "$$tmp/not-run" ]; then \
			skipped="$$skipped $$gate"; \
		fi; \
	done; \
	[ -z "$$skipped" ] || echo "check: not run:$$skipped" >&2; \
	if [ -n "$$failed" ]; then echo "check: failed:$$failed" >&2; exit 1; fi

# Selection arguments for the suite (e.g. -m "not slow"), shared by test and
# rules, so a test the suite deselects covers no rule.
PYTEST_SELECT ?=

# Coverage is switched on here, not left to addopts, so the total floor
# ([tool.coverage.report] fail_under) is always measured.
# The critical modules are measured even when the suite fails, so one failing
# test does not hide them; the target still fails.
test: ## Tests with the total floor, then each critical module from its own tests
	@status=0; \
	uv run pytest --cov --cov-report=term-missing $(PYTEST_SELECT) || status=1; \
	uv run python scripts/coverage_critical.py || status=1; \
	exit $$status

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

# gitleaks, the release pinned in tools/gitleaks/checksums.txt, downloaded and
# checksum-verified by scripts/secrets.sh. No Docker. Run from the repository
# root, so the worktree allowlist sees relative paths.
secrets: ## gitleaks over git history and the working tree
	@sh scripts/secrets.sh

# Every spec rule needs a test whose own name carries its ID. The listing goes
# to a temporary file, and its status is checked before the names are read.
# Where the rules live in several documents, name each current one in place of
# docs/spec.md: sh scripts/rule-coverage.sh docs/design/rates.md docs/design/holds.md
rules: ## Every rule in docs/spec.md has a test named after it, and no test names a missing rule
	@names=$$(mktemp "$${TMPDIR:-/tmp}/rules.XXXXXX") || exit 1; trap 'rm -f "$$names"' EXIT; \
	uv run python scripts/rule_names.py "$$names" $(PYTEST_SELECT) || { echo "rules: pytest listing failed" >&2; exit 1; }; \
	sh scripts/rule-coverage.sh docs/spec.md < "$$names"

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
	[ -z "$$survived" ] || { echo "survived (add a test or log it as equivalent):"; echo "$$survived"; }; \
	untested=$$(echo "$$res" | grep -E ': no tests$$' || true); \
	[ -z "$$untested" ] || { echo "no tests (no test runs this code; add one):"; echo "$$untested"; }
```

Add `rules` to `CHECK_GATES`. Why each detail is there:

- `check` runs each gate through `$(MAKE)` and fails at the end, instead of listing gates as prerequisites, where make stops at the first failure. Declare every Make target `.PHONY`, or a directory with the same name (such as `test/`) makes make report the target up to date and exit 0 without running it. A dependency change can fail `lint` or `typecheck` and must still show what `audit` finds. It exports `CHECK_NOT_RUN` to each gate; a gate counts as `not run` only when it exits 0 after writing a line to that file, as `scripts/secrets.sh` and `scripts/needs-env.sh` do. Where a gate's tests need a database or another service, guard its target with `scripts/needs-env.sh` ([database.md](database.md)).

- `mutation` lists two kinds of mutant. `survived`: a test ran the changed code and still passed. `no tests`: no test runs that code at all, so mutmut did not try it. Both mean the code can change without a test failing. Tried on 14 December 2026 with mutmut 3.10.0: a module with no test gave only `no tests` lines and exit 0.
- `audit` exports and runs with `--locked`: both fail when `uv.lock` is out of date with `pyproject.toml`, so the audit never reads one dependency set while the project uses another.
- `test-race` counts its runs in the shell (`while`), not with `seq`: where `seq` is missing, a `for` over its output runs nothing and passes.
- `scripts/rule_names.py` (`templates/rule_names.py`) collects the suite with pytest itself (`--collect-only`) and reads the tests left after deselection, so the selection is the one `make test` runs: the `-m`, `-k` and paths in `addopts`, `PYTEST_ADDOPTS` and `PYTEST_SELECT` all apply. Put selection the suite needs in `addopts` or `PYTEST_SELECT`, never only in the `test` recipe, or `rules` counts tests the suite never runs.
- It writes each test's own function name, once. A class, a module or a file name does not count, and neither does a parametrize id.
- It adds `--no-cov` for the listing only. A coverage floor in `addopts` (`--cov-fail-under`) would fail a listing that runs no test; the real `make test` keeps it.
- Its status is checked before the names are read. A test file that does not import or collect fails the gate with `rules: pytest listing failed`, and so does a selection that leaves no test, instead of the gate reporting missing tests. Warnings from `uv` and plugins never reach the list: the names go to their own file.
- The ID starts a word in the function name, after `test_` or another underscore: `test_book3_rejects_overlap`. `test_rebook3` does not count, because the `e` before `book` is a letter.
- Tests in `tests/` that need no database are listed too: collection imports the test files but does not run them.
- It leaves out tests with an unconditional `skip` marker, on the test or inherited from a class or module `pytestmark`, so they cover no rule. It does not override `-m`, so a configured `-m fast` still applies. `@pytest.mark.skipif` and `xfail` tests still count, and a `pytest.skip()` call inside a test body is invisible to the gate: the reviewer checks those conditional skips.
- A `skip` marker that a `conftest.py` hook adds at collection is seen too, so a test skipped that way (for example when `TEST_DATABASE_URL` is unset) shows its rules as uncovered. A test that needs the database fails without it instead (rule 1 above); collection does not run it, so the CI `rules` job needs no database. Any other skip by environment goes on the test as `@pytest.mark.skipif`.

`.gitignore` gets `.venv/`, `.coverage*`, `htmlcov/`, `mutants/`, the tool caches and `.env`; keep the gitleaks worktree allowlist in step.

## Critical-module coverage

```toml
[tool.coverage.run]
source = ["src"]                     # every file counts, imported or not

[tool.coverage.report]
fail_under = 90                      # the total, over the whole suite
include_namespace_packages = true    # unimported files in PEP 420 namespace packages count too

[[tool.critical-coverage]]
path = "src/app/booking.py"          # a file, or "src/app/billing/*"
tests = ["tests/test_booking.py", "tests/test_concurrency.py"]
min = 95
```

`scripts/coverage_critical.py` runs only the listed tests under a coverage config of its own (branch coverage, only that path), so the project's `source`, `omit` or `fail_under` cannot loosen it. A file the path matches that no test imports is measured as uncovered, not left out. It fails when those tests fail, when the path matches no Python file, or when coverage is below `min`, compared from the exact line and branch counts (coverage's own `--fail-under` rounds first, so 94.7% would pass a `min` of 95). Neither `addopts`, `PYTEST_ADDOPTS` nor `PYTEST_PLUGINS` applies to those tests: a test path there, or a plugin that adds one, would run the whole suite, and tests for other modules would count towards the module. Put what the tests need in ini settings or `conftest.py` (`pythonpath`, `asyncio_mode`, a plugin's own setting), not in `addopts`. For a command-line-only option that has no ini setting (such as `--ds=...` for pytest-django or `--import-mode=importlib`), pass it on the entry as `pytest_args = ["--import-mode=importlib"]` (long `--flag` or `--flag=value` options only; test paths, short flags, `--cov*`, `--override-ini`, `--config-file` and `--pyargs` are rejected). The script needs Python 3.11 or later (it reads `pyproject.toml` with `tomllib`). `make test` passes `--cov` itself, so the total floor does not depend on `addopts`; set `[tool.coverage.run] source = ["src"]` so the total counts every file. API-level tests are fine; list the test files that exercise that module's rules, not every file that happens to reach it.

## Mutation testing

Run it as a report on the critical modules that hold logic. A module with nothing to mutate (only locking and storage calls) stays off `source_paths`, with the reason in a comment. mutmut copies only `source_paths` by default, so list in `also_copy` everything the tests import or read, or nothing is tested.

```toml
[tool.mutmut]
source_paths = ["src/app/booking.py", "src/app/schemas.py"]
also_copy = ["src", "alembic.ini", "migrations"]   # everything the tests import or read
pytest_add_cli_args = [
    "--no-cov",                                    # the coverage floor means nothing on mutated code
    "-W", "ignore::pytest.PytestUnraisableExceptionWarning",  # if filterwarnings = error
]
```

`--max-children 1` (in the Makefile) matters whenever tests share a database or files: parallel workers break each other's tests, and mutmut counts those failures as kills. The alternative is one database per worker. `TZ=Pacific/Kiritimati` (UTC+14) matters whenever a rule depends on a zone: under `TZ=UTC`, a mutant that uses the host's zone instead of the business zone survives, and with a business zone like Europe/London it looks equivalent for half the year. A "survived" mutant means a change to the code left every test green: add the test that kills it, or record it as equivalent (no behaviour change) in the AI review log. Record the first score in the log as a baseline. Report a run with zero tested mutants as a failure, never as a score.
