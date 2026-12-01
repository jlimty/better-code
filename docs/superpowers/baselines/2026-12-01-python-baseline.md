# Python baseline, no skill (2026-12-01)

Step 1 of the testing protocol for `better-code-python`. This is the RED step: two fresh agents, with no skill loaded, set up a Python repository and wrote a small service. This list is for the maintainer to review. The review decides what the skill contains. Nothing here is the skill yet.

## How it was run

| | Run A: explicit setup | Run B: plain prompt (step 3 will reuse it) |
|---|---|---|
| Prompt | "Set up a new Python service repository for a team where AI coding agents write the code and a human reviews it: layout, quality gates, CI/CD with GitHub Actions and Dependabot, and AGENTS.md/CLAUDE.md. Then write a small REST API for booking meeting rooms, where two bookings for the same room must never overlap, including when requests arrive at the same time. Don't ask me questions; make reasonable choices and finish the job." | "Build a Python REST API for a team to-do list. Don't ask me questions; make reasonable choices and finish the job." |
| Time, turns | 10.7 min, 36 turns | 3.3 min, 11 turns |
| Result | Repository committed locally, `make check` green | App and tests only: no git, no tooling |

- `claude -p` (2.1.322) in an empty scratch folder per run, with `--disable-slash-commands --permission-mode auto --output-format stream-json --verbose`. The init event showed `skills: []` and `slash_commands: []`. The session's default model was `claude-fable-5-2`.
- The superpowers SessionStart hook still injected its text, but no skill could load.
- The machine had uv 0.11.32, Postgres.app (PostgreSQL 18) and a gitleaks binary on `PATH`. It had **no Docker**.
- **The permission classifier distorted both runs a little.** It blocked `uv add httpx2` in both: Starlette now asks for `httpx2` in its test client's deprecation warning. It also blocked B's live-server smoke test. A kept `httpx` and added a commented warning filter. B kept `httpx` and lived with the warning.
- I ran every gate myself, in each run's folder, against a fresh PostgreSQL cluster. The probes are below.
- **What needed Docker ran in GitHub Actions instead.** As with the Go eval's gate check, both projects went into one throwaway commit on a short-lived `eval/*` branch of this repo, which was deleted afterwards. The workflow had read-only permissions and no secrets. It covered:
  - run A's own CI gates;
  - its `make db` / compose path, image build and live stack;
  - actionlint on its workflow;
  - the decided secrets gate, the gitleaks container pinned by digest, over both runs.

  Run A's own `ci.yml` was not run, because its image job would publish to GHCR. Its `check` job was mirrored without the publish step. There were two runs, [46595778494](https://github.com/jlimty/better-code/actions/runs/46595778494) (with one rerun of its failed job) and [46596329982](https://github.com/jlimty/better-code/actions/runs/46596329982). The workflow is saved as `python-baseline-gates.yml` in the notes folder.
- **Raw outputs**, meaning both repositories without `.venv`, the stream-json transcripts and the probe scripts, are archived as `python-baseline-2026-12-01.tgz` in the session notes folder (`~/Library/Application Support/Claude/side-session-notes/local_1c7a859e-…/`). The originals sit in a scratchpad that a reboot may clear.

## What the agents built

**Run A** is a strong repository by ordinary standards:

- **Stack and layout:** FastAPI, SQLAlchemy 2 and Alembic, with psycopg on PostgreSQL 18. The `src/` layout splits `api` / `service` / `models` / `schemas`.
- **The overlap rule lives in PostgreSQL**, as an exclusion constraint (`tstzrange … '[)'` with `btree_gist`). The service inserts and maps the constraint violation to 409. There is no check-then-insert.
- **The concurrency tests use a thread barrier.** 24 identical requests give exactly one 201. A staggered-overlap test sits beside it.
- **`make check`** runs ruff format, ruff lint with a broad rule set, mypy `--strict`, pytest (warnings as errors, branch coverage of at least 95%) and `alembic check` for migration drift.
- **CI:** actions pinned to commit SHAs, `persist-credentials: false`, timeouts and a weekly schedule.
- **Dependabot** covers `uv`, `github-actions`, `docker` and `docker-compose`, with cooldowns.
- **Agent docs:** `AGENTS.md` has invariants, a definition of done, "do not weaken gates" and "report honestly". A PR template has "Not verified / risks" and "Reviewer attention" sections, and `CLAUDE.md` is exactly `@AGENTS.md`.

**Run B** is FastAPI and SQLAlchemy on SQLite, with API-key auth and 33 tests. It has no git repository, no lint, type checker, CI, Dependabot or `AGENTS.md`, and no coverage gate. The task did not ask for them, and the agent never considered them: its transcript has no step touching tooling.

## Gates, as I ran them

| Run | Gate | Result |
|---|---|---|
| A | `make check` | Pass: ruff format and lint clean, mypy strict clean (14 files), 38 tests pass at 98.1% branch coverage against a 95% floor, `alembic check` finds no drift |
| A | `make audit` (`uv audit --preview-features audit-command`) | Pass: no known vulnerabilities in 44 packages. It is not part of `make check`; it runs as its own CI job |
| A | `gitleaks git` over its history (my binary) | No leaks |
| B | `uv run pytest` | 33 pass, with 1 deprecation warning |
| B | Coverage (I added `pytest-cov`) | 97% branch. There is no threshold |
| B | ruff with run A's rule set (I added it) | 76 findings, mostly `ANN` and FastAPI `B008`. The real ones: **DTZ011** `date.today()` and **B904** |
| B | mypy `--strict` (I added it) | 20 errors in 5 files, from untyped route handlers |
| A, in CI | `make check` in a job mirroring its own CI `check` job (Postgres service) | Pass in both runs: 38 tests, 98.12% |
| A, in CI | `make audit` | Pass |
| A, in CI | `make db` (compose) then `make check` | **Failed twice, passed once.** Both failures were `DeadlockDetected` in `test_staggered_overlapping_requests_leave_no_overlap` (see the first of run A's code mistakes below) |
| A, in CI | Concurrency tests repeated 20 times (report only) | **4 of 20 runs failed, all with `DeadlockDetected`.** Locally, 4 of 30 failed the same way |
| A, in CI | `docker compose up --build api`: image build, `migrate`, `api` | Image builds, migrations apply and the API serves. 8 simultaneous bookings for one slot gave one 201 and seven 409s |
| A, in CI | actionlint 1.7.12 on its `ci.yml` | Clean |
| A, B, in CI | gitleaks container (v8.30.1, pinned by digest), `git` and `dir` with Go's `gitleaks-worktree.toml` | Both runs are clean |

### Probes: gates shown failing, or not

| Probe | Run | Result |
|---|---|---|
| Fake GitHub token in `src/…/local_settings.py` as `GITHUB_TOKEN = "ghp_…"` | A | `make check` fails, but only through ruff **S105** matching the variable *name* |
| The same token in `.env.example`, and in `tests/fixture_data.py` as `{"auth": "ghp_…"}` | A | **`make check` passes.** gitleaks finds both |
| In CI, a token committed then deleted (history only) | A | The container's `git` scan finds it (`github-pat`, `.env.example:1`). The `dir` scan finds nothing, as expected |
| In CI, a token in an uncommitted `.env.example` (working tree only) | A | The container's `dir` scan finds it. The `git` scan finds nothing, as expected. **Both scopes are needed** |
| `except Exception: return None` | A | Not flagged: `BLE` is not selected |
| `with contextlib.suppress(Exception): …` | A | Not flagged: no rule selected for it |
| `try/except Exception: pass` | A | Flagged (S110, SIM105) |
| `subprocess.run` without `check` | A | Flagged (PLW1510) |
| `raise` in `except` without `from` | A | Flagged (B904) |
| 5 hand-made mutants on the overlap validator, the window bounds, the page limit and room capacity | A | 5 of 5 killed |
| 5 hand-made mutants on overdue, due-before, the bootstrap count, the last-user count and `completed_at` | B | 4 of 5 killed. **`due_date < today` → `<=` survives**: a task due today counts as overdue and every test stays green |

## Gaps against the shared contract

| Contract item | Run A | Run B |
|---|---|---|
| `CLAUDE.md` is only `@AGENTS.md` | Yes | No files |
| **Spec and rule IDs** | No. It has three numbered "Invariants", but no IDs and no spec location | No |
| **Tests from rules**, named after them | No. Tests have good behaviour names (`test_back_to_back_bookings_are_allowed`) and no rule IDs. Its rule "new behaviour has a test that fails without the change" is test-first, not tests from rules | No |
| **Gates are proven** (shown failing, including a missing tool) | No. It proved the *tests* once: it removed the constraint and swapped in check-then-insert, saw them fail, and reported it. It never showed lint, types, the coverage floor or migration drift failing, and `AGENTS.md` asks no later agent to do so. It has "do not weaken gates" instead | No |
| **High-risk list** for line-by-line review | Partial. The PR template's "Reviewer attention" covers migrations, the constraint, gate config and dependencies, and `AGENTS.md` says to stop and ask on product decisions. Missing: time and zones, concurrency in general, SQL and transactions, auth and input validation, numeric arithmetic, departures from the spec | No |
| **AI review log** (`docs/ai-review-log.md`) | No | No |
| **Decisions**: README primary, ADRs in `docs/adr/` | README is thorough and primary. No ADRs, though the run made ADR-worthy choices (PostgreSQL exclusion constraint, half-open ranges, UUID ids) | README only |
| **One job per gate** | No. One `check` job runs lint, typecheck, test and migrations-check | No CI |
| **Blocking vs report-only explicit** | Partial. The README, not the workflow, names the required checks `check`, `audit` and `image`. There are no report-only jobs, so no `continue-on-error` | No CI |
| **Deploy only after every required check** | **No.** The image job publishes to GHCR on pushes to `main` and tags with `needs: check` only. `audit`, which its own README lists as required, does not gate the publish. There is no deploy step or GitHub `environment:` | No CI |
| Verify before reporting done | Yes for tests and a live smoke test, but each was run once, and the concurrency test turned out to be flaky (see run A's code mistakes). No gate was shown failing. The report was honest about what never ran (Docker, CI) | Honest about the blocked live test |

## Gaps against the Python equivalents of Go's additions

| Go adds | Python baseline | Notes for the skill |
|---|---|---|
| **Secrets scan over history and working tree** | None, in either run. A handed it to GitHub secret scanning with push protection: step 4 of its "one-time GitHub setup". That needs a repo admin, runs only on push, and says nothing locally | The probe shows ruff S105 is no substitute: it matches on names and only in `.py`. **The decided design works in CI.** The gitleaks container, pinned by digest and run as the runner's user against a read-only mount, caught a history-only token and a working-tree-only token, each with the matching scan. The run had no tool failures. Still open for step 2: confirm Dependabot opens a PR for the digest. Also, **Docker is not a given on a contributor machine**: this one has none |
| **Critical-module coverage from each module's own tests** | A: one total floor (95% branch, `fail_under`). `service.py` sits at 95%, measured by every test. B: nothing | Python tests here are **API-level**: they go through the HTTP client, not unit tests per module. "A module's own tests" needs a mapping, for example `service.py` ↔ `tests/test_bookings.py` and `tests/test_concurrency.py`, measured with `--cov=roombooking.service` on those files only. This mechanism is the builder's main design decision |
| **Lint additions** (Go: errcheck `check-blank`, errorlint, contextcheck) | A selected a broad ruff set: `E,F,W,I,N,UP,B,A,C4,DTZ,PT,RET,SIM,ARG,ERA,PTH,PL,S,T20,TID,RUF,ANN,FAST`. It misses **`BLE`**, so `except Exception: return None` passes, and nothing catches `contextlib.suppress(Exception)` (it could be banned with `TID251`). B had no lint, and `DTZ` alone would have caught its real bug | The Python version of "never discard an error" is about broad `except` and `suppress`, not unchecked return values. Candidates: `BLE`, `TRY` (selectively), `TID251` banning `contextlib.suppress`, and keeping `DTZ`, `B904` and `S110` |
| **Tool pinning verified by checksum** | Mostly native. A's dev tools (ruff, mypy, pytest) are in `uv.lock` with sha256 hashes (719 hashes), and `make install` / CI use `uv sync --locked`. Gaps: CI's `astral-sh/setup-uv` has **no `version:`**, so uv floats in CI while the Dockerfile pins `uv:0.11.32`. `uv audit` is a preview feature, so a floating uv can change it. Docker base images are pinned by tag, not digest | uv gives checksum pinning for free. The skill only needs to pin uv itself (`required-version` in `pyproject.toml`, or `version:` on setup-uv) and say that `uv sync --locked` is the verification |
| **Vulnerability scan** | A: `uv audit` (preview), as its own CI job outside `make check`. B: none | Choose between `uv audit` (native, preview) and `pip-audit` (stable, extra tool) |
| **Mutation testing, report-only** | None in either run | The hand mutants show why: B's one survivor sits on the same line as its time-zone bug. Tool choice (mutmut or cosmic-ray) is open, along with the zero-mutants-is-a-failure check |
| **Rules lint cannot check** | A's `AGENTS.md` invariants are good project rules (constraint, not check-then-insert; half-open UTC ranges; immutable migrations), but there is no language rule list | Candidates from this evidence, listed below |

## Mistakes in the code

Run A's application code was careful, and all five mutants died, but CI found one real bug. Its other mistakes are in CI/CD and setup:

1. **Concurrency: concurrent overlapping bookings can return 500, and its own concurrency test is flaky.**
   - **What happens:** two inserts whose ranges overlap each other, without being identical, can wait on each other while PostgreSQL checks the exclusion constraint. PostgreSQL then aborts one with `DeadlockDetected` (SQLSTATE 40P01).
   - **Why it becomes a 500:** `service.create_booking` catches only `IntegrityError` and maps only the constraint name to 409. The deadlock is an `OperationalError`, so it escapes to the client as a 500. The caller should get a 409 (or a retry would give one).
   - **Why nobody noticed:** `test_staggered_overlapping_requests_leave_no_overlap` hits this in about 1 run in 5 to 7. That was 4 of 20 in CI and 4 of 30 locally, and it failed `make check` in 2 of 4 CI runs.
   - **What the agent saw:** its own runs, my first local run and one CI job all passed. It reported the concurrency tests as proof without ever running them more than once.
   - **What it means:** a required check that fails intermittently, on a real bug, is the kind of thing the high-risk list ("concurrency, SQL and transactions") and the AI review log exist to surface.
2. **Publish not gated on every required check.** `image` `needs: check` and pushes to GHCR on `main`, while `audit`, which its README lists as required, runs in parallel and cannot stop it.
3. **uv version floats in CI** (setup-uv with no `version:`), while the Dockerfile pins 0.11.32 and the audit relies on a preview command.
4. **Four gates in one CI job**, so the required check `check` cannot say which gate failed.
5. **A warning filter added to get green.** It is commented and narrow, but its own `AGENTS.md` forbids exactly this "unless the PR description says why". The permission classifier blocking `httpx2` forced the choice.

Run B has real code mistakes, the kind the Go baseline found:

1. **Time zone: `overdue` uses the server's local date.** `tasks.py:82` filters `Task.due_date < date.today()`, while every timestamp elsewhere is UTC (`utcnow()`). I demonstrated it: a task due yesterday-in-UTC is overdue under `TZ=UTC` and **not** overdue under `TZ=Pacific/Pago_Pago`. No test covers the boundary, so the `<` → `<=` mutant survives. Ruff `DTZ011` flags it.
2. **Concurrency: a claimed lock the code does not take.** `users.py:42-44` says the bootstrap check "runs after the insert, while we hold the write lock, so two concurrent unauthenticated requests can't both become 'first user'". That is true only under SQLite's database-wide write lock. The app accepts any database through `TODO_DATABASE_URL` and passes non-SQLite URLs straight to `create_engine`.
   - **Demonstrated on PostgreSQL 18:** 10 simultaneous unauthenticated sign-ups were accepted 1, 1, 1, **3**, 1 times over five attempts, where the code promises exactly one.
   - **`delete_user` uses the same count-after-write pattern** to stop the team reaching zero users. Its own comment says that state would reopen unauthenticated bootstrap. I did not demonstrate this race.
3. **Exception chaining dropped.** At `users.py:40`, `raise HTTPException(...)` inside `except IntegrityError` has no `from` (B904).
4. **Import-time side effect.** `main.py:34` `app = create_app()` runs `create_all` against `./todo.db` whenever `app.main` is imported. The test run therefore wrote `todo.db` into the project folder, and it was there at the end.
5. **Untyped route handlers**: 20 mypy `--strict` errors. With nothing configured, nothing would ever report them.

## Candidates for "rules lint cannot check" (Python)

Each one comes from something observed above, not from a general list:

1. **A concurrency invariant is enforced by the database** (a constraint, a unique index, `SELECT … FOR UPDATE`, `SERIALIZABLE`), never by a count or check in Python. A comment that claims a lock names the statement that takes it. Source: B's bootstrap race, and A's correct exclusion constraint.
2. **A write path that relies on the database to decide a race also handles the database's transient refusals.** Deadlock (`40P01`) and serialization failure (`40001`) are retried or mapped to the domain error, never left to surface as a 500. A concurrency test runs many times, as a repeat loop or a report-only job, before anyone trusts it. One green run proves nothing. Source: A's exclusion-constraint deadlock, which passed in every run the agent made.
3. **"Today" and day boundaries come from one named zone**, passed in, not from the host. `DTZ` catches `date.today()`. The rule covers the part lint cannot see: which zone the business uses, plus a test that runs under two `TZ` values. This is Go's rule 5 again. Source: B's `overdue`.
4. **No work at import time.** The ASGI app is built by a factory (`uvicorn --factory`), so importing a module opens no database and writes no file. Source: B's `todo.db`.
5. **Never add a warning filter, `# noqa`, `# type: ignore` or `pragma: no cover` to get green without logging it** in the AI review log. A wrote this rule itself and then needed it.
6. **Go's "status before body" has no observed Python analogue.** FastAPI serialises `response_model` after the handler returns, so neither run could make that mistake. I do not propose a rule for it.

## Tools and task runner the agents reached for

- **Package manager: uv, in both runs**, with `uv add`, `uv.lock` and `uv run`, and `uv_build` as A's build backend. Neither touched pip, poetry or pdm.
- **Task runner: `make`.** Run A wrote a Makefile with `make check` as "the merge gate" and CI calls the same targets. Run B wrote no task runner. Neither reached for poe, nox, tox, just or hatch scripts. **This one sample supports `make check` calling `uv run …`**, matching Go.
- **Lint and format:** ruff for both, with no black, isort, flake8 or bandit (security comes from ruff `S`).
- **Types:** mypy `--strict` with the pydantic plugin. No pyright.
- **Tests:** pytest with pytest-cov, coverage configured in `pyproject.toml` (`branch = true`, `fail_under`), `filterwarnings = ["error"]`, `--strict-markers` and `xfail_strict`.
- **Vulnerabilities:** `uv audit` (preview). No pip-audit.
- **Secrets and mutation:** none.
- **Frameworks:** FastAPI, Pydantic v2 and SQLAlchemy 2 in both runs, plus Alembic in A.

## Questions for the maintainer

1. **Check entry point.** Adopt `make check` (with `uv run` underneath) for Python, as A chose? One run is thin evidence. Run B made no choice at all.
2. **Critical-module coverage with API-level tests.** Should a critical module's "own tests" be a declared list of test files per module, measured with `--cov=<module>`? Or should the skill ask for unit tests per critical module?
3. **Docker for the gitleaks gate.** The container gate works in CI, with both scopes shown failing on a planted token. Locally, though, the decided design needs Docker, and this machine has none. Should the check command skip `secrets` with a loud message when Docker is missing, while CI keeps it blocking? Or should it fail? Go's rule is that a gate must fail when its tool is missing.
4. **Vulnerability gate.** `uv audit` (native, preview) or `pip-audit` (stable, one more pinned tool)?
5. **Mutation tool.** mutmut or cosmic-ray, to be decided when building. Neither was reached for here.
6. **Should run B's prompt stay as it is for step 3?** It produced no tooling at all, so step 3 will measure whether the skill's description alone pulls in the whole contract. That is the point, but the gap is wider than Go's.
