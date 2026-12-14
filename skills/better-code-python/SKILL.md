---
name: better-code-python
description: Use when starting a new Python project or service, or when asked to set up or audit a Python repository's quality gates, CI/CD (GitHub Actions, Dependabot, uv, ruff, mypy, pytest), AGENTS.md or review controls for AI-written code. Not for routine feature work or bug fixes; a repository that has these controls carries them in its AGENTS.md.
---

# Better code: Python

## Overview

Set the repository up the way you normally would: uv and `uv.lock`, a `src/` layout, a Makefile, ruff, mypy `--strict`, pytest with a coverage floor, CI, Dependabot. You already do that well. This skill is the part you leave out by default: the controls that make AI-written code safe for a human to review and keep it safe as the project grows.

**When the whole contract applies (see Scope), the repository is not ready until every item below exists.** Each item is an addition to your usual setup, not a replacement. The check command is `make check`, and every target in it calls tools through `uv run`.

<!-- shared:scope -->
<!-- generated from shared/blocks/scope.md: edit it there, then run scripts/sync-shared.sh -->
## Scope

How much of this skill applies depends on the task:

| Task | What applies |
|---|---|
| A new repository, or the user asks to adopt these controls in an existing one | The whole contract. In an existing repository, add to what is there: merge into its check command, CI and instruction files, and keep their content. Read [references/adoption.md](references/adoption.md) first: each gate starts from the repository's current state. |
| The user asks for one part (CI, one gate, `AGENTS.md`) | That part only, built on the controls the repository already has, and the verify step for each gate you add or change. |
| The user asks for an audit or a review of the controls | A report: each contract item as present, missing or weaker than described, with the file and line. Change nothing unless asked, and leave nothing behind: when you finish, the folder holds the same files as when you started, ignored ones included. Run the repository's existing checks in a copy outside it (a clone in a temporary folder, dependencies installed there) and report what each printed. A check you cannot run that way is `not run`, with the reason. |
| Feature work or a bug fix in a repository that already has the contract | The repository's `AGENTS.md`. Add nothing from here again. |
| Feature work or a bug fix in a repository without the contract | Do the task. Add no contract file, gate, CI job or instruction file. In your final message, say in a line or two which controls are missing and offer to add them. |

The user's request and the repository's own instruction files come first, then any other skill that sets how the work is done (planning, test-first, review). This skill adds controls to a repository and replaces none of those.

Paths under `references/` and `templates/` are relative to the folder this file is in, not to the project you are working on. Copy a template file as it is (`cp`, or your file tools where the shell cannot read this folder), then change only what this skill says to change; do not retype it.
<!-- /shared:scope -->

## The contract

### 1. AGENTS.md has these sections

<!-- shared:agents-md-sections -->
<!-- generated from shared/blocks/agents-md-sections.md: edit it there, then run scripts/sync-shared.sh -->
The rules live in `AGENTS.md`, which most agents read directly. A new repository also gets a `CLAUDE.md` containing only `@AGENTS.md`, so Claude Code reads the same file. An existing `CLAUDE.md` keeps everything it says: add an `@AGENTS.md` line to it if it has none, and leave the rest. Besides your usual commands, layout and conventions, `AGENTS.md` contains each of these, worded for the project:

| Section | What it must say |
|---|---|
| **Spec and rule IDs** | Where the spec lives. Behaviour rules carry IDs (`BOOK-1`, `AUTH-3`), and each rule is a list item whose bold label starts with its ID (`- **BOOK-1** …`, `- **BOOK-1 Overlaps:** …`) or a table row whose first cell starts with the ID (`\| BOOK-1 \| … \|`). If there is no spec yet, create it with the first rules before the code: the `rules` gate fails on a spec that defines none. A rule-like line inside a fenced code block is an example, not a rule; close every fence with the same character, at least as many times (the gate fails on a fence left open). |
| **Tests from rules** | Tests are written from the rule IDs, not from the implementation. Every rule has at least one test whose own name carries its ID at the start of a word (`TestCreateBooking_BOOK3_RejectsOverlap`, `test_book3_rejects_overlap`, `'BOOK-3: rejects an overlap'`); a comment, a docstring, or the name of the file, class or `describe` block around the test does not count, and neither does a skipped or `todo` test. The `rules` gate checks the names, and fails on a test name that carries an ID the spec does not define under a prefix the spec still uses (when a prefix's last rule is removed, remove its tests in the same change), and leaves out a test its runner skips unconditionally (`it.skip`, `it.todo`, `@pytest.mark.skip`, `#[ignore]`, `@Disabled`, a Go test whose first statement is `t.Skip`). Whether a skip with a condition counts depends on the test runner (the language reference says), and the gate cannot see a skip inside a test body, so the reviewer checks those. A test that only restates the code proves nothing. |
| **Gates are proven** | A new or changed gate is shown failing on a deliberate violation before it is trusted, including when its own tool is missing or crashes. |
| **Your sandbox is not the project** | When the agent's own sandbox stops a gate from running (it blocks ports or the network, a folder is read-only, or a package will not install), the agent changes no code, tests, dependencies or config to get round it, and does not run the gate some other way: not on a different set of packages from the lock file, not against a stand-in, not with a test skipped. The gate is `not run` in the handoff, with the command and what the sandbox refused. A CI pass is claimed only when a CI run was seen. |
| **High-risk changes** | Agents flag these for the human to read line by line before commit: money or numeric arithmetic (overflow, rounding), time and time zones, concurrency, SQL and transactions, auth and input validation, CI gates and deploy settings, new dependencies, any departure from the spec. |
| **AI review log** | Every AI mistake found goes in `docs/ai-review-log.md`: what went wrong, what caught it, the fix, and a guardrail decision. Prefer the strongest guardrail that fits: a lint rule, then a test, then an AGENTS.md rule, or "none" with a reason. |
| **Handoff** | Every change ends with a final message (and a pull request description, when there is one) that has two labelled parts, even when one is empty. `High-risk:` each high-risk part of the change as a file with a line range, or a named function, constraint or migration, so the reviewer can open it without searching; `none` when the change touched nothing on the list. `Review log:` what was added to `docs/ai-review-log.md` (the mistake and the guardrail decision), or "no mistake of mine to log". |
| **Decisions** | `README.md` is the primary documentation, updated in the same change. A decision whose reasoning must survive goes in `docs/adr/NNNN-title.md` (context, decision, consequences). A record can change: when a decision is revisited, amend its record or add one that supersedes it, in the same change. |
<!-- /shared:agents-md-sections -->

| Section | What it must say |
|---|---|
| **Errors** | Never swallow an exception. Catch the narrowest type you can handle, and re-raise with `raise ... from exc` or log it with its traceback. `except Exception: pass`, `except Exception: return None` and `contextlib.suppress(...)` are not handling it. |
| **Python rules lint cannot check** | The rules in [references/python.md](references/python.md) under "Rules for AGENTS.md". Copy them in. |

### 2. `make check` has these gates

On top of `ruff format --check`, `ruff check`, `mypy --strict` and pytest with a coverage floor:

- **`secrets`**: gitleaks over git history *and* the working tree, so a secret is caught before it is committed. It runs the gitleaks release pinned in `tools/gitleaks/checksums.txt`, through `scripts/secrets.sh`, which downloads the binary once, checks its SHA-256 against that file and keeps it in the user cache folder. **It needs no Docker and nothing installed.** A download that does not match its checksum fails. If the release cannot be fetched, the script uses a `gitleaks` already on PATH and says so; with neither, it prints `secrets: not run` and does not fail locally, and fails in CI.
<!-- shared:secrets-fixtures -->
<!-- generated from shared/blocks/secrets-fixtures.md: edit it there, then run scripts/sync-shared.sh -->
- **Test values for secret settings** must not look like real secrets. gitleaks flags a key-like name (`API_KEY`, `token`, `secret`) set to a long random-looking literal, such as 16 mixed hex digits, in tests as well, so `secrets` fails in CI even where you could not run it. Use a low-entropy value such as `"kkkkkkkkkkkkkkkk"`, and do not allowlist test files: a real key pasted into a test must still fail.
<!-- /shared:secrets-fixtures -->
- **`audit`**: pip-audit over the locked dependencies, with hashes required. It is blocking.
- **`rules`**: every spec rule has a test whose own name carries its ID, and no test names an ID the spec lacks under a prefix it uses. Use `templates/rule_names.py`, which lists the tests pytest selects (the same `-m`, `-k` and paths as `make test`), and `templates/rule-coverage.sh`. A test that `make test` deselects or that is marked `@pytest.mark.skip` does not count.
- **Coverage gate with critical modules**: a total minimum, plus a higher bar for the modules where a bug costs most (billing, auth, scheduling rules), each measured from that module's own tests only. Use `templates/coverage_critical.py`. Keep each critical rule in a small module of its own: a module that mixes rooms and bookings can only be measured by both sets of tests.
- **Every gate runs**: `make check` runs each gate even after one fails and fails at the end, so a lint failure cannot hide what `audit` finds (see [references/python.md](references/python.md#makefile-targets)).
- **Lint additions**: the ruff rules in [references/python.md](references/python.md) (`BLE`, `PGH`, a `TID251` ban on `contextlib.suppress`), merged into your `[tool.ruff.lint]`.
- **`test-race`**, when requests can write shared state at the same time (a database, a file, an in-memory store): the concurrency tests 20 times in a row, inside `check` and as its own CI job. A tool with no concurrent writers leaves the gate out and says so in `AGENTS.md`. A race or deadlock that fails one run in five passes a single run.
- **`mutation`** (not in `check`; report-only in CI): mutmut over the critical modules that hold logic (comparisons, arithmetic, boundaries), run under `TZ=Pacific/Kiritimati`. A run that tests zero mutants is a failure, not a score.

Details, commands and tool pinning: [references/python.md](references/python.md).

### 3. CI/CD follows these rules

- CI runs the same `make` targets as local, one job per gate.
<!-- shared:ci-rules -->
<!-- generated from shared/blocks/ci-rules.md: edit it there, then run scripts/sync-shared.sh -->
- **Blocking vs report-only is explicit.** AGENTS.md or the workflow header lists which jobs are required checks. The list only documents them: a branch ruleset on `main` that requires those checks is what blocks a merge, and only a repository admin can set it, so say in your final message that it still has to be set. A report-only job (mutation, Trivy, e2e while it stabilises) never fails on what its tool finds: the step that runs the tool records the exit status and ends with `exit 0` (an action step gets `continue-on-error: true`), or it blocks the deploy like a failed gate. Promote it to required once it has been stable, and change its ending when you do: the step exits with the tool's recorded status (non-zero too when the run produced no score), and an action step loses its `continue-on-error`. A required job has to fail when its tool does.
- Job ids are the required check names: keep them stable and do not add `name:` to those jobs.
- **Deploy only after every required check passes on `main`.**
<!-- /shared:ci-rules -->
- Tools are pinned and checksum-verified through the package manager: ruff, mypy, pytest, pip-audit and mutmut are dev dependencies in `uv.lock` (sha256 per file), installed with `uv sync --locked`. uv itself is pinned (`required-version` in `pyproject.toml`, `version:` on `astral-sh/setup-uv`). gitleaks is pinned by release and SHA-256 in `tools/gitleaks/checksums.txt`, the one release download, and the script verifies it.
- Dependabot covers `uv` and `github-actions` (plus `docker` for any Dockerfile or compose file of your own). Dependabot does not update `tools/gitleaks/checksums.txt`: replace it with the new release's checksums file by hand (gitleaks now gets security patches only).
- Optional, by situation: SonarQube Server or SonarQube Cloud when an organisation and token exist; Semgrep, report-only, for security patterns and custom rules from AGENTS.md (no account needed); Trivy with an SBOM, report-only, when licences or a supply-chain inventory matter (pip-audit stays the blocking vulnerability gate); browser tests, report-only until stable, when there is a UI.

Snippets for the jobs, the report-only mutation job and deploy gating: [references/ci-cd.md](references/ci-cd.md).

### 4. These files exist

| File | From |
|---|---|
| `docs/ai-review-log.md` | `templates/ai-review-log.md` |
| `docs/adr/0001-<first decision>.md` | `templates/adr.md` (a good first ADR: the database choice, or how a concurrency rule is enforced) |
| `scripts/coverage_critical.py` | `templates/coverage_critical.py` |
| `scripts/rule-coverage.sh` | `templates/rule-coverage.sh` |
| `scripts/rule_names.py` | `templates/rule_names.py` |
| `scripts/gitleaks-worktree.toml` | `templates/gitleaks-worktree.toml` (keep its allowlist in step with `.gitignore`) |
| `scripts/secrets.sh` | `templates/secrets.sh` |
| `tools/gitleaks/checksums.txt` | `templates/gitleaks-checksums.txt` |

## Verify before reporting done

Run `make check` and show each new gate failing once, then restore:

| Gate | Deliberate violation |
|---|---|
| `secrets` | a fake token in a common token format in an untracked file such as `.env.example` (delete it afterwards); then change one digit of this platform's line in `tools/gitleaks/checksums.txt` and run it with an empty cache (`GITLEAKS_CACHE=$(mktemp -d "${TMPDIR:-/tmp}/gitleaks.XXXXXX")`): it must fail on the checksum, not fall back (restore the file afterwards) |
| `rules` | add a rule to `docs/spec.md` with no test; then a test whose name carries a number the spec lacks under a prefix it uses (`BOOK-99` when the spec has `BOOK-1`; an unknown prefix is not checked); then break the listing (a test file that does not collect); then mark a rule's only test `@pytest.mark.skip`; then deselect it through the suite's own selection (`-k "not book1"` in `PYTEST_SELECT` or addopts): each must fail `rules`. A rule ID only in a class or file name around the test must fail too |
| `audit` | a scratch requirements file holding `jinja2==3.1.2`, audited with `uv run pip-audit --strict --no-deps --disable-pip --progress-spinner off -r <file>` (the gate's command without `--require-hashes`, which a bare pin fails for the wrong reason): it must report the advisory. Then make `uv.lock` stale (add a dependency to `pyproject.toml` without locking): `make audit` must fail |
| coverage gate | raise `fail_under` above the current total; then raise a critical module's `min` above its current figure; then, where a critical entry is a package glob, set its `min` to 100 and add a file holding one untested function to that package: each must fail `make test` |
| lint additions | `except Exception: return None` and `contextlib.suppress(OSError)` in a scratch file |
| `test-race` | remove the lock or constraint the concurrency tests protect; `make test-race` must fail |
| `check` runs every gate | the lint violation above: `check` fails, names `lint`, and its output still shows `audit` and the gates after it running |
| report-only job | reason through it: a failing step still ends the job as success |

If `secrets` prints `not run` (no network and no gitleaks installed), list it as `not run` and show it in CI. Do not remove the gate from `check`.

<!-- shared:verify-report -->
<!-- generated from shared/blocks/verify-report.md: edit it there, then run scripts/sync-shared.sh -->
Report what you ran and what each printed. Then give a `Gates:` list with one line for every gate in `check` and for the mutation target, not only those in the table above, each marked with one of:

- `proven`: you showed it failing on a deliberate violation, and say which;
- `passes, not proven`: it ran clean but you never showed it failing;
- `not run`: it could not run here, and say why. Add where it has run instead: `not run here, passes in CI` with the CI run you saw, or `not run anywhere` when no CI run exists yet (nothing is pushed, or the job has not run). A gate not run anywhere is written but untested: say that its first CI run is still to be read;
- `not available`: an existing repository's versions cannot run it, so it was left out; say what would make it available and what goes unchecked.

Leave no gate off the list, so the reviewer can see exactly what still needs checking.

**Your sandbox is not the project.** When your own sandbox stops a gate from running (it blocks ports or the network, or a folder is read-only), do not change code, tests, dependencies or config to get round it. That includes picking another test library or an in-process stand-in because the real one cannot run here, and skipping a test. The gate is `not run`, with the command you ran and what the sandbox refused. Do not say it will pass in CI unless you saw a CI run.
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
| A new call deprecated in the locked version (SQLAlchemy 2.1 `Result.tuples()`) | With warnings as errors, every test that reaches it fails, often first in CI | Rule 5 in [references/python.md](references/python.md): use the replacement, not an ignore |
| uv unpinned in CI | A new uv changes resolution or a preview command under you | `required-version` and setup-uv `version:` |

<!-- shared:common-mistakes -->
<!-- generated from shared/blocks/common-mistakes.md: edit it there, then run scripts/sync-shared.sh -->
| Mistake | Effect | Fix |
|---|---|---|
| A report-only job exits non-zero | It blocks merges and deploys like a required gate | The step that runs the tool records its exit status and ends with `exit 0`; an action step gets `continue-on-error: true` |
| A rule ID only in a comment, a docstring, or a file, class or `describe` name | The `rules` gate fails, and no one can tell which test checks the rule | The ID at the start of a word in the test's own name |
<!-- /shared:common-mistakes -->
