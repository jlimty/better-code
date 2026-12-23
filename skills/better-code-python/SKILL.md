---
name: better-code-python
description: Use when starting a new Python project, service, API or CLI, or when asked to set up or audit a Python repository's quality gates, CI/CD (GitHub Actions, Dependabot, uv, ruff, mypy, pytest), AGENTS.md or review controls for AI-written code. Not for routine feature work or bug fixes; a repository that has these controls carries them in its AGENTS.md.
---

# Better code: Python

## Overview

Set the repository up the way you normally would: uv and `uv.lock`, a `src/` layout, a Makefile, ruff, mypy `--strict`, pytest with a coverage floor, CI, Dependabot. This skill is the part you leave out by default: the controls that make AI-written code safe for a human to review and keep it safe as the project grows.

**When the whole contract applies (see Scope), the repository is not ready until every item below exists.** Each item is an addition to your usual setup, not a replacement. The check command is `make check`, and every target in it calls tools through `uv run`.

<!-- shared:scope -->
## Scope

How much of this skill applies depends on the task:

| Task | What applies |
|---|---|
| A new repository | The whole contract. |
| The user asks to adopt these controls in an existing repository | The whole contract, added to what is there: merge into its check command, CI and instruction files, and keep their content. Read [adoption.md](references/adoption.md) first: each gate starts from the repository's current state. |
| The user asks for one part (CI, one gate, `AGENTS.md`) | That part only, built on the controls the repository already has, and the verify step for each gate you add or change. In an existing repository, first read what [adoption.md](references/adoption.md) says about that part. |
| The user asks for an audit or a review of the controls | A report: each contract item as present, missing or weaker than described, with the file and line. Change nothing unless asked: when you finish, the repository holds the same files as when you started, ignored ones included. Run its checks in a clone outside it (in a scratch folder as Verify says, dependencies installed there) and report what each printed. A check you cannot run that way is `not run`, with the reason. |
| Feature work or a bug fix in a repository that already has the contract | The repository's `AGENTS.md`. Add nothing from here again. |
| Feature work or a bug fix in a repository without the contract | Do the task. Add no contract file, gate, CI job or instruction file. In your final message, say in a line or two which controls are missing and offer to add them. |

The user's request and the repository's own instruction files come first, then any other skill that sets how the work is done (planning, test-first, review). This skill adds controls to a repository and replaces none of those.

Paths under `references/` and `templates/` are relative to the folder this file is in, not to the project you are working on. Copy a template file as it is (`cp`, or your file tools where the shell cannot read this folder), then change only what this skill says to change; do not retype it.
<!-- /shared:scope -->

### Which reference to read

| File | Read it when |
|---|---|
| [python.md](references/python.md) | you add or change a gate |
| [ci-cd.md](references/ci-cd.md) | you add or change CI, Dependabot or a deploy |
| [adoption.md](references/adoption.md) | you add these controls to an existing repository |
| [database.md](references/database.md) | the project's tests use a database or another service |
| [http-server.md](references/http-server.md) | the project serves HTTP requests (an API or web service) |
| [verify.md](references/verify.md) | you are proving gates before reporting done |
| [optional-ci.md](references/optional-ci.md) | the user asks for SonarQube, Semgrep, Trivy/SBOM or browser tests, or the repository already has Sonar config, a browser UI or an SBOM/SAST job |

For an audit, read each one that fits the repository (except `verify.md`). They say what to check for; change nothing.

## The contract

### 1. AGENTS.md and docs/special-cases.md have these sections

<!-- shared:agents-md-sections -->
Keep every line of the project's instructions. Leave its lists as they are; add yours after. New repos get `AGENTS.md` and a `CLAUDE.md` with only `@AGENTS.md`. Add the import to existing `CLAUDE.md` only if it works on a fresh clone ([adoption.md](references/adoption.md)).

`AGENTS.md` loads in every session, so add only what nearly every change needs. The rest goes in `docs/special-cases.md`. Link to it, never `@import` it.

Add this table's rules to `AGENTS.md` in order, each once, as briefly as its meaning allows, using the project's commands, paths, layout and conventions. "Every change" is one numbered list; the language table below adds to it.

| Section | What it must say |
|---|---|
| **Before you write code** | Put this near the top. List each current spec's path to read. If none exists, create one with this change's rules. Then name the `docs/special-cases.md` sections to read, each beside what calls for it (below). |
| **Every change: behaviour** | Check a feature exists before extending it. Build a missing prerequisite only if the request covers it and its contract is clear. Otherwise report the blocker and finish independent work in scope. Write or update a change's rules alongside its code and tests, in any order. Don't stop after writing rules: finish the code and its tests. Behaviour is built when the code works and a test for it passes. Keep existing IDs and tests. Remove new rules, clauses and tests for anything you didn't build, and report it as unfinished. |
| **Every change: tests** | Every rule needs a test with its ID at a word start in the test's own name. Assertions check what the rule says. |
| **Every change: mistakes** | Log every notable AI mistake in `docs/ai-review-log.md`, as its header says. |
| **Every change: verification** | Name the full check command. Run it after the last edit, even if focused tests passed. Fix failures the change caused and rerun. A failure is pre-existing only if the starting state shows it. Never accept advisories or weaken checks, thresholds, baselines or rules to pass. |
| **Data formats** | List stored fields whose format type checks miss (dates, money units, codes, ID shapes) and their schemas; keep it current. Tests build such records with one builder per type that runs its schema. |
| **Final handoff** | For final handoffs (done or blocked) and PR descriptions, not progress notes. Report the command, observed result, unfinished work and why checks failed or didn't run. Claim CI passes only from a run you saw. Then both labels. `High-risk:` lists what needs line-by-line human review before commit: a file and lines or a named function, constraint or migration for each risk in arithmetic and money (overflow, rounding), time and zones, concurrency, SQL and transactions, auth, input validation, CI gates, deploy settings, new dependencies and spec departures, or `none`. `Review log:` gives the logged mistake and guardrail, or "no mistake of mine to log". |

Copy `templates/special-cases.md` to `docs/`, fit it to the project and language (test names, skips), and add the language rules that go there. Name every section in `AGENTS.md`: first what the change does (`- writes to the database: "Database writes"`), then what can come up during the work.

| Section | What calls for it |
|---|---|
| Spec files, rule IDs and skipped tests | Adding a spec file, adding or removing a rule ID prefix, skipping a test |
| Gates, lint and baselines | Adding or changing a check, its settings, a baseline or CI; disabling a lint rule |
| Decisions | Settling something for later changes, or altering what a record in `docs/adr/` settled (name that folder) |
| Merging and deploying | Merging or deploying, or changing how either works |
| Blocked commands | Anything the sandbox blocks (a command, port or network), before trying another way |

Copy `templates/ai-review-log.md` and `templates/adr.md` for new files. Record the first ADR (`0001-*.md`) on setup. If Git ignores `docs/`, keep all three files in a tracked folder.
<!-- /shared:agents-md-sections -->

| Section | What it must say |
|---|---|
| **Every change: errors** | Never swallow an exception. Catch the narrowest type you can handle, and re-raise with `raise ... from exc` or log it with its traceback. `except Exception: pass`, `except Exception: return None` and `contextlib.suppress(...)` are not handling it. |
| **Python rules lint cannot check** | Copy in "Rules for AGENTS.md" from [python.md](references/python.md), each to the file it names. |

### 2. `make check` has these gates

On top of `ruff format --check`, `ruff check`, `mypy --strict` and pytest with a coverage floor:

- **`secrets`**: gitleaks over git history *and* working tree via `templates/secrets.sh`, `templates/gitleaks-worktree.toml` (keep allowlist in step with `.gitignore`) and `tools/gitleaks/checksums.txt` (`templates/gitleaks-checksums.txt`). **No Docker and nothing installed.** Checksum mismatch fails; if unreachable it falls back to `gitleaks` on PATH, else prints `secrets: not run` locally and fails in CI.
<!-- shared:secrets-fixtures -->
- **Test values for secret settings** must not look like real secrets. gitleaks flags a key-like name (`API_KEY`, `token`, `secret`) set to a long random-looking literal, such as 16 mixed hex digits, in tests as well, so `secrets` fails in CI even where you could not run it. Use a low-entropy value such as `"kkkkkkkkkkkkkkkk"`, and do not allowlist test files: a real key pasted into a test must still fail.
<!-- /shared:secrets-fixtures -->
- **`audit`**: pip-audit over the locked dependencies, with hashes required. It is blocking.
- **`rules`**: every spec rule has a test whose own name carries its ID, and no test names an ID the spec lacks under a prefix it uses. Use `templates/rule_names.py`, which lists the tests pytest selects (the same `-m`, `-k` and paths as `make test`), and `templates/rule-coverage.sh`. A test that `make test` deselects or that is marked `@pytest.mark.skip` does not count.
- **Coverage gate with critical modules**: a total minimum, plus a higher bar for the modules where a bug costs most (billing, auth, scheduling rules), each measured from that module's own tests only. Use `templates/coverage_critical.py`. Keep each critical rule in a small module of its own: a module that mixes rooms and bookings can only be measured by both sets of tests.
- **Every gate runs**: `make check` runs each gate even after one fails, prints `check: not run:` for any gate that skipped locally via `CHECK_NOT_RUN`, and fails at the end naming every failed gate (see [python.md](references/python.md#makefile-targets)).
- **Lint additions**: the ruff rules in [python.md](references/python.md) (`BLE`, `PGH`, a `TID251` ban on `contextlib.suppress`), merged into your `[tool.ruff.lint]`.
- **`test-race`**, when requests can write shared state at the same time (a database, a file, an in-memory store): the concurrency tests 20 times in a row, inside `check` and as its own CI job. A tool with no concurrent writers leaves the gate out and says so in `docs/special-cases.md`. A race or deadlock that fails one run in five passes a single run.
- **`test-server`**, when a new project starts a server: the only tests that open a port ([http-server.md](references/http-server.md)).
- **A gate that needs a database or another service** goes through `templates/needs-env.sh` ([database.md](references/database.md)): `test-race`, and `test` too where the whole suite needs it. In CI it always runs.
- **`mutation`** (not in `check`; report-only in CI): mutmut over the critical modules that hold logic (comparisons, arithmetic, boundaries), run under `TZ=Pacific/Kiritimati`. A run that tests zero mutants is a failure, not a score.

Details, commands and tool pinning: [python.md](references/python.md).

### 3. CI/CD follows these rules

- CI runs the same `make` targets as local, one job per gate.
<!-- shared:ci-rules -->
- **Blocking vs report-only is explicit.** `docs/special-cases.md` or the workflow header lists which jobs are required checks. The list only documents them: a branch ruleset on `main` that requires those checks is what blocks a merge, and only a repository admin can set it, so say in your final message that it still has to be set. A report-only job (mutation, Trivy, e2e while it stabilises) must end as success whatever its tool finds, or it blocks deploys; see [ci-cd.md](references/ci-cd.md#report-only-job-pattern) for the pattern and promotion.
- Job ids are the required check names: keep them stable and do not add `name:` to those jobs.
- **Deploy only after every required check passes on `main`.**
<!-- /shared:ci-rules -->
- Tools are pinned and checksum-verified through the package manager: ruff, mypy, pytest, pip-audit and mutmut are dev dependencies in `uv.lock` (sha256 per file), installed with `uv sync --locked`. uv itself is pinned (`required-version` in `pyproject.toml`, `version:` on `astral-sh/setup-uv`). gitleaks is pinned by release and SHA-256 in `tools/gitleaks/checksums.txt`, the one release download, and the script verifies it.
- Dependabot covers `uv` and `github-actions` (plus `docker` for any Dockerfile or compose file of your own). Dependabot does not update `tools/gitleaks/checksums.txt`: replace it with the new release's checksums file by hand (gitleaks now gets security patches only).
- Add jobs from [optional-ci.md](references/optional-ci.md) only when its trigger above holds; pip-audit stays the blocking vulnerability gate.

Snippets for the jobs, the report-only mutation job and deploy gating: [ci-cd.md](references/ci-cd.md).

## Verify before reporting done

Run `make check` and show each new or changed gate failing once on a deliberate violation, then restore: read [verify.md](references/verify.md) for each gate's proof and the full files checklist.

`check` ends with a `check: not run:` line naming each gate that needs something this machine lacks: `test` and `test-race` without their database, `secrets` with no network and no gitleaks. List each as `not run` and show it in CI. Do not remove any of them from `check`, and do not start a database or a container to run one unless the user has said you may.

<!-- shared:verify-report -->
**Scratch work outside the repository goes in a folder you made.** Create it with `mktemp -d "${TMPDIR:-/tmp}/proof.XXXXXX"`, never under a fixed name such as `/tmp/proof`: other sessions share the temp folder. Leave these folders in place: list them in your final message and offer to delete them.

Report what you ran and what each printed. Then give a `Gates:` list with one line for every gate, not only those in [verify.md](references/verify.md): each gate in `check`, mutation, and any that is report-only or was left out. Mark each with one of:

- `proven`: you showed it failing on a deliberate violation, and say which;
- `passes, not proven`: it ran clean but you never showed it failing;
- `not run`: it could not run here, and say why. Add where it has run instead: `not run here, passes in CI` with the CI run you saw, or `not run anywhere` when no CI run exists yet (nothing is pushed, or the job has not run). A gate not run anywhere is written but untested: say that its first CI run is still to be read;
- `not available`: an existing repository's versions cannot run it, so it was left out; say what would make it available and what goes unchecked.

**Your sandbox is not the project**: never work round a sandbox block with stand-ins, skipped tests or config changes; mark the gate `not run` with what was refused, and claim CI only when you saw the run.
<!-- /shared:verify-report -->
