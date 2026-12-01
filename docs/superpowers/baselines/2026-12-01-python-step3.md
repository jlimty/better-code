# Python step 3: skill loaded, plain prompt (2026-12-01)

Step 3 of the testing protocol for `better-code-python`: the plain prompt from the [baseline](2026-12-01-python-baseline.md)'s run B, "Build a Python REST API for a team to-do list. Don't ask me questions; make reasonable choices and finish the job." The skill must load from its description alone, with no pointer in `CLAUDE.md`.

**Result: the skill loaded from its description and the whole contract was applied.** Without the skill, the same prompt produced an app with no git, lint, types, CI or `AGENTS.md`. `make check` passes in CI. Locally it stops only at `secrets`, because there is no Docker on this machine, and the skill makes that a failure on purpose.

## How it was run

- **Command:** the same as [step 2](2026-12-01-python-step2.md): `claude -p` in an empty folder, with `--setting-sources project,local --plugin-dir <a plugin holding only better-code-python> --model claude-fable-5-2 --permission-mode auto`. The skill was the committed version, `00eca40`.
- **Loading:** the first tool call was `Skill` (`better-code-python`). The agent then read `SKILL.md`, both reference files and every template, and copied the three templates unchanged.
- **Cost:** 9.7 minutes, 15 turns, $3.55. There were no permission denials.
- **My checks:** I ran its gates locally. Then its own `ci.yml` ran on a short-lived `eval/*` branch, unchanged except for the trigger, next to the same probe workflow as step 2. The branch was deleted afterwards. The runs were [46604716250](https://github.com/jlimty/better-code/actions/runs/46604716250) (its CI) and [46604716341](https://github.com/jlimty/better-code/actions/runs/46604716341) (probes).

## What it built

- **The service:** FastAPI over SQLite (`BEGIN IMMEDIATE` transactions, one process per database file), and a shared bearer token that the app refuses to start without.
- **Concurrent edits:** tasks carry a `version`, and a stale `PATCH` gets a 409.
- **Its own choices:** it wrote no Dockerfile and no deploy job. The workflow header says a future deploy job must `needs:` every required job.

## Contract and baseline-B mistakes

| Item | Step 3 |
|---|---|
| `CLAUDE.md` is only `@AGENTS.md` | Yes |
| Spec and rule IDs | `docs/spec.md` with `TASK-n` rules |
| Tests from rules | Tests named after rules, in 7 of 9 test files |
| Gates are proven | It showed each failing once:<br>• `audit` caught jinja2 3.1.2;<br>• lint caught `BLE001` and `TID251`;<br>• critical coverage fell to 55% when measured from the wrong tests;<br>• the version guard and the up-front write lock were each removed (concurrency tests failed 5 of 5).<br>It said plainly that it had not seen `secrets` catch a planted token |
| High-risk list, AI review log, ADR | All present. The log has 5 rows, including a real mistake: a test clock missing from a second app instance. The ADR is `0001-sqlite-with-immediate-transactions.md` |
| Required checks and report-only | `lint, typecheck, test, audit, secrets` named in the header; `mutation` report-only (exits 0) |
| Secrets, audit, lint additions, pinning | All per the skill: gitleaks image pinned by digest, pip-audit with hashes, `BLE`/`PGH`/`TID251`, uv pinned, Dependabot for `uv`, `docker` (`/tools/gitleaks`) and `github-actions` |
| Critical-module coverage | `rules.py` (the date and status rules, in a module of their own) and `auth.py`, both at 100% from their own tests |
| Mutation | 9 of 9 mutants killed on `rules.py`, run with `--max-children 1` |
| Run B's `date.today()` time-zone bug | Gone. "Today" comes from `TODO_BUSINESS_TZ`, passed into pure functions. `tzdata` is a dependency. `test-tz` runs the date tests under two zones, and "due today is not overdue" is rule TASK-5 with a test |
| Run B's import-time `create_app()` | Gone: the app is built by a factory |
| Run B's bootstrap race | Not applicable: a shared token replaces per-user sign-up |

## Gates as I ran them

| Where | Gate | Result |
|---|---|---|
| Local | lint, typecheck, test, test-tz, test-concurrency, audit | All pass: 103 tests, critical modules at 100% |
| Local | secrets | Fails with exit 127, because there is no `docker` here. Intended |
| Local | mutation | 9 killed, 0 survived |
| CI | its own `ci.yml`: lint, typecheck, test (with test-tz and test-concurrency ×20), audit, secrets, mutation | All pass |
| CI | its own `make secrets` against planted tokens | Working-tree token caught (exit 2), history-only token caught (exit 2), token inside `.venv` ignored (exit 0) |
| CI | actionlint on its `ci.yml` | Clean |

## For the maintainer

- **Its local `make check` leaves out `test-concurrency`; its CI `test` job runs it.** Step 2's agent put the 20-run loop inside `check`. The skill says to trust a concurrency test only after a loop, but not where the loop lives. If it should always be a gate, the skill can say "the loop is part of `check`". **Applied later:** the skill now has a `test-race` gate in `check` and CI, and a rerun of this step put it there (see [step 4](2026-12-01-python-step4.md#refinements-applied)).
- **Both agents left the repository uncommitted** after `git init`. That matches the baseline's run B, and the contract doesn't ask for a commit.
- **Still open from step 2:** confirming that Dependabot opens a pull request for the gitleaks digest, and the README entry. Step 4 (feature work in the generated repository) is next.
