# AGENTS.md

Instructions for AI coding agents working in this repository. Agents write the
code; a human reviews it. Everything here exists so that the review can be
trusted. `CLAUDE.md` only imports this file.

## Commands

| Command | What it does |
|---|---|
| `make install` | `uv sync --locked`. Fails if `uv.lock` is stale. |
| `make check` | Every blocking gate: `lint typecheck test test-race audit secrets rules`. Each runs even after one fails. Run it before saying a change is done. |
| `make fmt` | Format and apply safe lint fixes. |
| `make test` | Full suite with the total coverage floor (90%), then each critical module from its own tests (100%). |
| `make test-race` | The concurrency tests 20 times. |
| `make mutation` | Mutation report over the critical modules. Report-only. |
| `make db-up` / `make db-down` | Local PostgreSQL from `compose.yaml`. |
| `make migrate`, `make run` | Apply migrations to `DATABASE_URL`; run the API with reload. |

Tests and `make mutation` need PostgreSQL: `make db-up`, or set
`TEST_DATABASE_URL` to a database whose name ends in `_test` (the tests create
it if missing and empty its tables). `make secrets` downloads the pinned gitleaks release itself and needs no
Docker. A gate whose tool is missing fails; never make it skip.

All tools run through `uv run`. Add dependencies with `uv add` / `uv add --dev`,
never by editing `uv.lock`. The uv version is pinned in three places that change
together: `[tool.uv] required-version` in `pyproject.toml`, `UV_VERSION` in
`.github/workflows/ci.yml`, and the `uv` image in `Dockerfile`.

## Layout

```
src/roombooking/
  main.py      create_app() factory, error-to-status mapping
  api.py       HTTP routes; translate only, no rules
  booking.py   booking rules (BOOK-*)        critical module
  schemas.py   request/response bodies and validation   critical module
  rooms.py     room rules (ROOM-*)
  models.py    ORM mapping (the schema is built by migrations, not by models)
  db.py        engine, driver error details
  config.py    settings from the environment
migrations/    Alembic; the constraints that hold the rules live here
tests/         one file per rule family; test_concurrency.py for BOOK-4
docs/spec.md   the rules, with IDs
docs/adr/      decisions
docs/ai-review-log.md
scripts/, tools/gitleaks/   gate scripts and pinned gate tools
```

Keep each critical rule in a small module of its own, so its coverage can be
measured from its own tests. A new critical module gets a
`[[tool.critical-coverage]]` entry in `pyproject.toml`.

## Spec and rule IDs

The spec is `docs/spec.md`. Every behaviour rule has an ID (`BOOK-3`, `ROOM-2`).
To change behaviour: change or add the rule first, then the tests, then the
code, in one change. Do not implement behaviour that has no rule, and do not
leave the "Not in scope" list out of date. If the code and the spec disagree,
stop and flag it; do not pick one silently.

## Tests from rules

Write tests from the rule IDs, not from the implementation. Each test names the
rule it checks: `test_book3_rejects_overlap`, `test_room2_duplicate_name_is_a_conflict`.
A test that only restates the code proves nothing. Test at the boundary of each
rule (back-to-back bookings, one microsecond of overlap, the longest allowed
name). Tests go through the HTTP API unless the rule can only be reached below
it. Never weaken or delete a failing test to get green; fix the code or flag the
rule.

## Gates are proven

A new or changed gate is shown failing on a deliberate violation before it is
trusted, including when its own tool is missing or crashes. Say in the pull
request what you broke and what the gate printed. This applies to concurrency
tests too: remove the lock or the constraint the test is meant to protect and
watch it fail, then restore it (see row 2 of the AI review log for why).

## Your sandbox is not the project

When your own sandbox stops a gate from running (it blocks ports or the network, a folder is read-only, or a package will not install), change no code, tests, dependencies or config to get round it, and do not run the gate some other way: not on a different set of packages from the lock file, not against a stand-in, not with a test skipped. The gate is `not run` in the handoff, with the command and what the sandbox refused. Claim a CI pass only when you have seen the CI run.

## High-risk changes

Flag these in the pull request, with file and line, for the human to read line
by line before commit:

- time and time zones (anything touching `starts_at`/`ends_at`, parsing, "now")
- concurrency, locks, SQL, transactions, migrations
- numeric arithmetic (overflow, rounding), if any is introduced
- auth and input validation (`schemas.py`)
- CI gates, the Makefile, coverage thresholds, lint configuration, deploy settings
- new or upgraded dependencies
- any departure from the spec

Lowering a threshold, removing a gate from `check`, or adding a suppression is
always high-risk.

## Errors

Never swallow an exception. Catch the narrowest type you can handle, and
re-raise with `raise ... from exc` or log it with its traceback
(`logger.exception`). `except Exception: pass`, `except Exception: return None`
and `contextlib.suppress(...)` are not handling it. Domain errors live in
`errors.py`; `main.py` maps each to a status code. An `IntegrityError` is mapped
to a domain error only by the name of the constraint that raised it; anything
else is re-raised.

## Python rules lint cannot check

1. **A concurrency rule is enforced by the database, and writers that race are
   ordered, not retried blindly.** A constraint, a unique index or a row lock
   holds the rule; a count or a "check, then insert" in Python never does, and
   neither does a comment that names a lock the code does not take. Here: the
   exclusion constraint `bookings_no_overlap` holds BOOK-3/BOOK-4 and the unique
   constraint `rooms_name_key` holds ROOM-2 (ADR 0001). Every write path for
   bookings locks the room row first (`SELECT ... FOR UPDATE`) so writers queue
   instead of deadlocking inside the constraint check. Retrying `40P01`
   (deadlock) or `40001` (serialization failure) alone is not enough under
   contention, and neither may surface as a 500. A concurrency test is trusted
   only after `make test-race` passes; one green run proves nothing about a race.
2. **"Today" and day boundaries come from one named business zone, passed in.**
   The service currently compares instants only and has no such rule. Instants
   are timezone-aware everywhere (`datetime.now(UTC)`); a naive datetime is a
   bug. The first rule about calendar days must: name a `BUSINESS_TZ` setting,
   use `datetime.now(ZoneInfo(BUSINESS_TZ)).date()` (never `date.today()`), add
   `tzdata` as a dependency, add a `test-tz` target that runs the date tests
   under `TZ=UTC` and `TZ=Pacific/Kiritimati`, and test at the boundary itself.
3. **No work at import time.** The app is built by `create_app()`
   (`uvicorn --factory roombooking.main:create_app`). Importing a module opens
   no database, creates no file and reads no required setting.
4. **Every suppression is specific and logged.** `# noqa: <code>`,
   `# type: ignore[<code>]`, a `filterwarnings` ignore or `pragma: no cover`
   names the exact rule, carries a one-line reason, and gets a row in
   `docs/ai-review-log.md`. Blanket forms fail lint.
5. **The schema changes only through a new Alembic migration.** Never edit a
   migration that has been merged, and never use `Base.metadata.create_all`.

## AI review log

Every AI mistake found, by anyone, by any means, goes in
`docs/ai-review-log.md`: what went wrong, what caught it, the fix, and a
guardrail decision. Prefer the strongest guardrail that fits: a lint rule, then
a test, then a rule in this file, or "none" with a reason. Surviving mutants are
either killed with a new test or recorded there as equivalent.

## Handoff

End every change with a final message (and the pull request description, when
there is one) that has these two labelled parts, even when one is empty:

- **High-risk:** each high-risk part of the change, as a file with a line range
  or a named function, constraint or migration (`src/booking/service.py:40-62`,
  "the `bookings_no_overlap` constraint in migration 0002"), so the reviewer can
  open it without searching. `none` when the change touched nothing on the
  high-risk list.
- **Review log:** what you added to `docs/ai-review-log.md` (the mistake and the
  guardrail decision), or "no mistake of mine to log".

## Decisions

`README.md` is the primary documentation and is updated in the same change as
the behaviour it describes. A decision whose reasoning must survive goes in
`docs/adr/NNNN-title.md` (context, decision, consequences). Do not create other
planning or analysis documents.

## CI

`.github/workflows/ci.yml` runs the same `make` targets, one job per gate.
Required checks: `lint`, `typecheck`, `test`, `test-race`, `audit`, `secrets`,
`rules`, `image`. Their job ids are the check names: do not rename them or add `name:`.
`mutation` is report-only and always ends green. `publish` pushes the image to
GHCR only from `main` after every required check. Actions are pinned to commit
SHAs and images to digests; Dependabot proposes the updates.

## Git

Work on a branch, never on `main`. Do not commit, push or merge unless asked.
Never commit a secret; `.env` is git-ignored and `.env.example` holds local
values only.
