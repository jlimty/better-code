# Python step 2: skill loaded, explicit prompt (2026-12-01)

Step 2 of the testing protocol for `better-code-python`: one fresh agent, run A's explicit setup prompt from the [baseline](2026-12-01-python-baseline.md), with the skill available. It passes when every gap in the baseline is closed and the check command passes.

**Result: every baseline gap closed.** `make check` passes in CI. Locally it fails only at `secrets`, because there is no Docker on this machine, and the skill makes that a failure on purpose.

## How it was run

- **Command:** `claude -p` in an empty folder, with `--setting-sources project,local --plugin-dir <a plugin holding only better-code-python> --model claude-fable-5-2 --permission-mode auto`.
  - Dropping user settings keeps superpowers, the personal `better-code-go` link and other plugins out. Only Claude Code's built-ins stayed.
  - `--model` matches the baseline. Without user settings the default became `claude-opus-5-5`, so the first attempt was stopped and restarted.
- **Loading:** the skill loaded from its description (`Skill` call first). The agent read both reference files and copied the three templates unchanged.
- **Cost:** 14 minutes, 34 turns, $4.57.
- **My checks:** I ran its gates locally against PostgreSQL 18.4 (Postgres.app). Then I pushed its repository to a short-lived `eval/*` branch, deleted afterwards. There, its own `ci.yml` ran unchanged except for the trigger; `publish` keeps `if: refs/heads/main` and was skipped. A probe workflow beside it planted fake tokens and ran actionlint. The CI runs were [46602322511](https://github.com/jlimty/better-code/actions/runs/46602322511) (its CI) and [46602322484](https://github.com/jlimty/better-code/actions/runs/46602322484) (probes).

## Baseline gaps, now

| Baseline gap | Step 2 |
|---|---|
| Spec and rule IDs | `docs/spec.md` with `BOOK-n` / `ROOM-n` rules, and `AGENTS.md` points to it |
| Tests from rules | Tests named after rules (`test_book1_times_are_instants_returned_in_utc`) |
| Gates are proven | Written into `AGENTS.md`, extended to concurrency tests, and done in the run. Lint flagged `except Exception`, `contextlib.suppress` and blanket `# type: ignore`. The audit flagged `jinja2==3.1.2`. Critical coverage fell to 29% when measured from the wrong tests. `make secrets` failed without Docker |
| High-risk list | In `AGENTS.md`, with project paths (`starts_at`/`ends_at`, `schemas.py`) |
| AI review log | 3 real rows: a UTC-echo bug caught by a rule test, a concurrency test that did not prove its lock, and the `httpx2` warning |
| ADRs | `docs/adr/0001-overlap-rule-enforced-by-postgresql.md` |
| One job per gate, required checks named | `lint, typecheck, test, test-race, audit, secrets, image` in the workflow header, plus report-only `mutation` |
| Deploy only after every required check | `publish` `needs:` all seven, `if: main && push`, and `environment: production` |
| Secrets over history and working tree | gitleaks 8.30.1 container pinned by digest. In CI, its own `make secrets` caught a working-tree token and a history-only token (exit 2), and ignored a token inside `.venv` (exit 0, allowlisted) |
| Critical-module coverage from own tests | `booking.py` and `schemas.py` at 100% from their own tests. The booking rules got their own module |
| Lint additions | `BLE`, `PGH`, `TID251` on `contextlib.suppress`, with `B`, `S` and `DTZ` kept |
| Tool pinning | Tools in `uv.lock`; uv pinned in `required-version`, CI and the Dockerfile; images by digest, including PostgreSQL in compose |
| Vulnerability gate | pip-audit with required hashes, in `check` |
| Mutation, report-only | 47 mutants: 42 killed, 5 survived. I checked the survivors: they replace an exception's id argument that nothing reads, so they are equivalent, as its log says |
| Rules lint cannot check | All four copied and worded for the project, plus a fifth of its own (schema changes only through new migrations) |
| Run A's deadlock (500 under contention, flaky test) | The room row is locked before insert. A `test-race` target runs the concurrency tests 20 times inside `check`. It also wrote a 32-writer test that failed 5 of 5 runs with the lock removed |
| Publish gated on `check` only | Fixed, see "Deploy only after every required check" |
| uv floating in CI | Pinned |

## Gates as I ran them

| Where | Gate | Result |
|---|---|---|
| Local | lint, typecheck, test, test-race, audit | All pass: 52 tests, 98.25% total, both critical modules at 100%, 20 of 20 race runs green |
| Local | secrets | Fails with exit 127, because there is no `docker` here. Intended |
| Local | mutation | 42 killed, 5 survived (equivalent) |
| CI | its own `ci.yml`: lint, typecheck, test, test-race, audit, secrets, image, mutation | All pass; `publish` skipped as designed |
| CI | the `make secrets` probes | Working-tree token caught, history-only token caught, `.venv` token ignored |
| CI | actionlint on its `ci.yml` | Clean |

## What building the skill changed or found

These were found while proving the gates on a copy of run A, before the skill was written:
- **Retries don't fix the exclusion-constraint deadlock under contention.** A 3-retry loop still failed 4 of 30 runs. Locking the parent row first gave 0 of 30. The concurrency rule says to order the writers.
- **Parallel mutmut workers inflated the score.** They share one test database, so tests failed for unrelated reasons and mutmut counted those as kills: 72 of 72 "killed", when the true figure was 70 of 72. After deleting a test, 10 mutants should survive, and they show only with `--max-children 1`.
- **mutmut needed three settings for a typical service:** `also_copy` for everything the tests read, `--no-cov`, and the warning filter. It also exits 0 when nothing was tested, so the Makefile checks the count itself.
- **Critical coverage from own tests showed a real difference.** Run A's `service.py` measured 88% from its booking tests against 95% from the whole suite, because room tests covered room code in the same module. The skill now asks for critical rules in a small module of their own.

## Followed up

- **Dependabot and the gitleaks digest: confirmed.** A private scratch repository held only the template's `tools/gitleaks/Dockerfile`, pinned one release behind (`v8.30.0@sha256:691af3c7…`), and a `docker` Dependabot entry for `/tools/gitleaks`. About a minute after the config landed, Dependabot opened "Bump gitleaks/gitleaks from v8.30.0 to v8.30.1 in /tools/gitleaks". It changed the tag and the digest together, to `v8.30.1@sha256:c00b6bd0…`, the digest the template pins.
- **README entry and steps 3 and 4:** done; see the [step 3](2026-12-01-python-step3.md) and [step 4](2026-12-01-python-step4.md) records.
