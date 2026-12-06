---
name: better-code-python
description: Use when starting a new Python project or service, when setting up a Python repository's tooling, quality gates, CI/CD (GitHub Actions, Dependabot, uv, ruff, mypy, pytest) or AGENTS.md/CLAUDE.md, or when Python code is written by AI coding agents for a human to review.
---

# Better code: Python

## Overview

Set the repository up the way you normally would: uv and `uv.lock`, a `src/` layout, a Makefile, ruff, mypy `--strict`, pytest with a coverage floor, CI, Dependabot. You already do that well. This skill is the part you leave out by default: the controls that make AI-written code safe for a human to review and keep it safe as the project grows.

**The repository is not ready until every item in the contract below exists.** Each item is an addition to your usual setup, not a replacement. The check command is `make check`, and every target in it calls tools through `uv run`.

## The contract

### 1. AGENTS.md has these sections

<!-- shared:agents-md-sections -->
<!-- generated from shared/blocks/agents-md-sections.md: edit it there, then run scripts/sync-shared.sh -->
`CLAUDE.md` contains only `@AGENTS.md`. Besides your usual commands, layout and conventions, `AGENTS.md` contains each of these, worded for the project:

| Section | What it must say |
|---|---|
| **Spec and rule IDs** | Where the spec lives. Behaviour rules carry IDs (`BOOK-1`, `AUTH-3`), and each rule is a list item whose bold label starts with its ID (`- **BOOK-1** …`, `- **BOOK-1 Overlaps:** …`) or a table row whose first cell starts with the ID (`\| BOOK-1 \| … \|`). If there is no spec yet, say rules get IDs as they are written. |
| **Tests from rules** | Tests are written from the rule IDs, not from the implementation. Every rule has at least one test whose own name carries its ID at the start of a word (`TestCreateBooking_BOOK3_RejectsOverlap`, `test_book3_rejects_overlap`, `'BOOK-3: rejects an overlap'`); a comment, a docstring, or the name of the file, class or `describe` block around the test does not count, and neither does a skipped or `todo` test. The `rules` gate checks the names, and fails on a test name that carries an ID the spec does not define, and leaves out a test its runner skips unconditionally (`it.skip`, `it.todo`, `@pytest.mark.skip`, `#[ignore]`, `@Disabled`, a Go test whose first statement is `t.Skip`). A skip with a condition still counts, and the gate cannot see a skip inside a test body, so the reviewer checks those. A test that only restates the code proves nothing. |
| **Gates are proven** | A new or changed gate is shown failing on a deliberate violation before it is trusted, including when its own tool is missing or crashes. |
| **High-risk changes** | Agents flag these for the human to read line by line before commit: money or numeric arithmetic (overflow, rounding), time and time zones, concurrency, SQL and transactions, auth and input validation, CI gates and deploy settings, new dependencies, any departure from the spec. |
| **AI review log** | Every AI mistake found goes in `docs/ai-review-log.md`: what went wrong, what caught it, the fix, and a guardrail decision. Prefer the strongest guardrail that fits: a lint rule, then a test, then an AGENTS.md rule, or "none" with a reason. |
| **Decisions** | `README.md` is the primary documentation, updated in the same change. A decision whose reasoning must survive goes in `docs/adr/NNNN-title.md` (context, decision, consequences). |
<!-- /shared:agents-md-sections -->

| Section | What it must say |
|---|---|
| **Errors** | Never swallow an exception. Catch the narrowest type you can handle, and re-raise with `raise ... from exc` or log it with its traceback. `except Exception: pass`, `except Exception: return None` and `contextlib.suppress(...)` are not handling it. |
| **Python rules lint cannot check** | The rules in [references/python.md](references/python.md) under "Rules for AGENTS.md". Copy them in. |

### 2. `make check` has these gates

On top of `ruff format --check`, `ruff check`, `mypy --strict` and pytest with a coverage floor:

- **`secrets`**: gitleaks over git history *and* the working tree, so a secret is caught before it is committed. It runs the official gitleaks container image, pinned by digest in `tools/gitleaks/Dockerfile`. **The check command needs Docker locally**; CI runners have it. Without Docker the gate fails; it never skips.
- **`audit`**: pip-audit over the locked dependencies, with hashes required. It is blocking.
- **`rules`**: every spec rule has a test whose own name carries its ID, and no test names an ID the spec lacks. Use `templates/rule-coverage.sh`. A test marked `@pytest.mark.skip` does not count.
- **Coverage gate with critical modules**: a total minimum, plus a higher bar for the modules where a bug costs most (billing, auth, scheduling rules), each measured from that module's own tests only. Use `templates/coverage_critical.py`. Keep each critical rule in a small module of its own: a module that mixes rooms and bookings can only be measured by both sets of tests.
- **Lint additions**: the ruff rules in [references/python.md](references/python.md) (`BLE`, `PGH`, a `TID251` ban on `contextlib.suppress`), merged into your `[tool.ruff.lint]`.
- **`test-race`**: the concurrency tests 20 times in a row, inside `check` and as its own CI job. A race or deadlock that fails one run in five passes a single run.
- **`mutation`** (not in `check`; report-only in CI): mutmut over the critical modules that hold logic (comparisons, arithmetic, boundaries), run under `TZ=Pacific/Kiritimati`. A run that tests zero mutants is a failure, not a score.

Details, commands and tool pinning: [references/python.md](references/python.md).

### 3. CI/CD follows these rules

- CI runs the same `make` targets as local, one job per gate.
<!-- shared:ci-rules -->
<!-- generated from shared/blocks/ci-rules.md: edit it there, then run scripts/sync-shared.sh -->
- **Blocking vs report-only is explicit.** AGENTS.md or the workflow header lists which jobs are required checks. A report-only job (mutation, Trivy, e2e while it stabilises) uses `continue-on-error` on its steps and always exits 0, or it blocks the deploy like a failed gate. Promote it to required once it has been stable.
- Job ids are the required check names: keep them stable and do not add `name:` to those jobs.
- **Deploy only after every required check passes on `main`.**
<!-- /shared:ci-rules -->
- Tools are pinned and checksum-verified through the package manager: ruff, mypy, pytest, pip-audit and mutmut are dev dependencies in `uv.lock` (sha256 per file), installed with `uv sync --locked`. uv itself is pinned (`required-version` in `pyproject.toml`, `version:` on `astral-sh/setup-uv`). gitleaks is pinned by image digest. No release downloads.
- Dependabot covers `uv`, `github-actions`, and `docker` for `/tools/gitleaks` (plus any Dockerfile or compose file of your own).
- Optional, by situation: SonarQube/SonarCloud when an organisation and token exist; Trivy with an SBOM, report-only, when licences or a supply-chain inventory matter (pip-audit stays the blocking vulnerability gate); browser tests, report-only until stable, when there is a UI.

Snippets for the jobs, the report-only mutation job and deploy gating: [references/ci-cd.md](references/ci-cd.md).

### 4. These files exist

| File | From |
|---|---|
| `docs/ai-review-log.md` | `templates/ai-review-log.md` |
| `docs/adr/0001-<first decision>.md` | `templates/adr.md` (a good first ADR: the database choice, or how a concurrency rule is enforced) |
| `scripts/coverage_critical.py` | `templates/coverage_critical.py` |
| `scripts/rule-coverage.sh` | `templates/rule-coverage.sh` |
| `scripts/gitleaks-worktree.toml` | `templates/gitleaks-worktree.toml` (keep its allowlist in step with `.gitignore`) |
| `tools/gitleaks/Dockerfile` | `templates/gitleaks.Dockerfile` |

## Verify before reporting done

Run `make check` and show each new gate failing once, then restore:

| Gate | Deliberate violation |
|---|---|
| `secrets` | a fake token in a common token format in an untracked file such as `.env.example` (delete it afterwards); and `make secrets` with Docker stopped or absent must fail, not pass |
| `rules` | add a rule to `docs/spec.md` with no test; then a test whose name carries an ID the spec lacks; then break the listing (a test file that does not collect); then mark a rule's only test `@pytest.mark.skip`: each must fail `rules`. A rule ID only in a class or file name around the test must fail too |
| `audit` | the same pip-audit command over a scratch requirements file holding `jinja2==3.1.2` |
| coverage gate | raise a critical module's `min` above its current figure |
| lint additions | `except Exception: return None` and `contextlib.suppress(OSError)` in a scratch file |
| `test-race` | remove the lock or constraint the concurrency tests protect; `make test-race` must fail |
| report-only job | reason through it: a failing step still ends the job as success |

If Docker is not available where you work, say so and show the `secrets` gate in CI instead. Do not remove the gate from `check`.

<!-- shared:verify-report -->
<!-- generated from shared/blocks/verify-report.md: edit it there, then run scripts/sync-shared.sh -->
Report what you ran and what each printed. If a gate could not be shown failing, say so.
<!-- /shared:verify-report -->

## Common mistakes

| Mistake | Effect | Fix |
|---|---|---|
| A critical module's coverage taken from the whole suite | Tests for other modules meet its bar for it | `scripts/coverage_critical.py` with that module's own test files |
| ruff `S105` treated as the secrets gate | It matches variable names in `.py` files only; a token in `.env.example` or under a neutral name passes | gitleaks over history and working tree |
| mutmut run in parallel against one shared test database | Workers wipe each other's data, tests fail for unrelated reasons, and those mutants count as killed: the score is inflated | `--max-children 1`, or one database per worker |
| mutmut with the default copy | It copies only `source_paths`, so imports, `alembic.ini` or fixtures are missing and nothing is tested | `also_copy` lists everything the tests read |
| A concurrency test run once | A race or deadlock that fails one run in five passes review | `make test-race` (20 runs) inside `check` and in CI |
| Mutation run on a UTC host | A mutant that uses the host's zone instead of the business zone survives on CI runners (London is on UTC half the year) and gets logged as equivalent | `TZ=Pacific/Kiritimati` on the mutation run |
| uv unpinned in CI | A new uv changes resolution or a preview command under you | `required-version` and setup-uv `version:` |

<!-- shared:common-mistakes -->
<!-- generated from shared/blocks/common-mistakes.md: edit it there, then run scripts/sync-shared.sh -->
| Mistake | Effect | Fix |
|---|---|---|
| A report-only job exits non-zero | It blocks merges and deploys like a required gate | `continue-on-error` on each step that can fail; the summary step ends with `exit 0` |
| A rule ID only in a comment, a docstring, or a file, class or `describe` name | The `rules` gate fails, and no one can tell which test checks the rule | The ID at the start of a word in the test's own name |
<!-- /shared:common-mistakes -->
