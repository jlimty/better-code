---
name: better-code-typescript
description: Use when starting a new TypeScript or Node.js project, service, API or CLI, or when asked to set up or audit a TypeScript repository's quality gates, CI/CD (GitHub Actions, Dependabot, npm, pnpm, ESLint, oxlint, Vitest), AGENTS.md or review controls for AI-written code. Not for routine feature work or bug fixes; a repository that has these controls carries them in its AGENTS.md.
---

# Better code: TypeScript

## Overview

Set the repository up the way you normally would. This skill is the part you leave out by default: the controls that make AI-written code safe for a human to review and keep it safe as the project grows.

**When the whole contract applies (see Scope), the repository is not ready until every item below exists.** The check command is `npm run check`.

For a new repository, two choices protect the error-handling gate (an existing repository keeps its own version and linter; see [references/adoption.md](references/adoption.md#typescript-specifics)):

- **TypeScript 6.0.x exact** (`typescript-eslint` ≥ 8.58.0 supports `<6.1` only; record in an ADR).
- **ESLint with typescript-eslint** for lint, not Biome (which misses most dropped-error cases); any formatter is fine.

<!-- shared:scope -->
## Scope

How much of this skill applies depends on the task:

| Task | What applies |
|---|---|
| A new repository | The whole contract. |
| The user asks to adopt these controls in an existing repository | The whole contract, added to what is there: merge into its check command, CI and instruction files, and keep their content. Read [references/adoption.md](references/adoption.md) first: each gate starts from the repository's current state. |
| The user asks for one part (CI, one gate, `AGENTS.md`) | That part only, built on the controls the repository already has, and the verify step for each gate you add or change. In an existing repository, first read what [references/adoption.md](references/adoption.md) says about that part. |
| The user asks for an audit or a review of the controls | A report: each contract item as present, missing or weaker than described, with the file and line. Change nothing unless asked: when you finish, the repository holds the same files as when you started, ignored ones included. Run its checks in a clone outside it (in a scratch folder as Verify says, dependencies installed there) and report what each printed. A check you cannot run that way is `not run`, with the reason. |
| Feature work or a bug fix in a repository that already has the contract | The repository's `AGENTS.md`. Add nothing from here again. |
| Feature work or a bug fix in a repository without the contract | Do the task. Add no contract file, gate, CI job or instruction file. In your final message, say in a line or two which controls are missing and offer to add them. |

The user's request and the repository's own instruction files come first, then any other skill that sets how the work is done (planning, test-first, review). This skill adds controls to a repository and replaces none of those.

Paths under `references/` and `templates/` are relative to the folder this file is in, not to the project you are working on. Copy a template file as it is (`cp`, or your file tools where the shell cannot read this folder), then change only what this skill says to change; do not retype it.
<!-- /shared:scope -->

### Which reference to read

| File | Read it when |
|---|---|
| [references/typescript.md](references/typescript.md) | you add or change a gate |
| [references/ci-cd.md](references/ci-cd.md) | you add or change CI, Dependabot or a deploy |
| [references/adoption.md](references/adoption.md) | you add these controls to an existing repository |
| [references/typescript-7.md](references/typescript-7.md) | typescript-eslint does not support that repository's `typescript` (7.0 or later) |
| [references/database.md](references/database.md) | the project's tests use a database or another service |
| [references/http-server.md](references/http-server.md) | the project serves HTTP requests (an API or web service) |
| [references/verify.md](references/verify.md) | you are proving gates before reporting done |
| [references/optional-ci.md](references/optional-ci.md) | the user asks for SonarQube, Semgrep, Trivy/SBOM or browser tests, or the repository already has Sonar config, a browser UI or an SBOM/SAST job |

For an audit, read each one that fits (except `verify.md`). They say what to check for; change nothing.

## The contract

### 1. AGENTS.md has these sections

<!-- shared:agents-md-sections -->
Keep every line of the project's instructions. New repos get `AGENTS.md` and a `CLAUDE.md` containing only `@AGENTS.md`. Add the import to existing `CLAUDE.md` only if it works on a fresh clone ([adoption.md](references/adoption.md)).

Merge both tables' guidance using the project's commands, paths, layout and conventions. Lead additions with one short section on the first four rows. Group the rest by when it applies.

| Section | What it must say |
|---|---|
| **Behaviour** | List each current spec's path. If none exists, create one with this change's rules. Check a feature exists before extending it. Build a missing prerequisite only if the request covers it and its contract is clear. Otherwise report the blocker and finish independent work in scope. Write or update a change's rules alongside its code and tests, in any order. Don't stop after writing rules: finish the code and its tests. Behaviour is built when the code works and a test for it passes. Keep existing IDs and tests. For behaviour you didn't build, drop its new rule or clause and its new tests, and report it as unfinished. |
| **Tests** | Assertions check what the rules say. Every rule needs a test whose own name has its ID at a word start. Comments, docstrings, files, classes, suites, subtests and unconditional skips don't count (see language reference). Review conditional and in-body skips. |
| **Data formats** | List stored fields whose format type checks miss (dates, money units, codes, ID shapes) and their schemas; keep it current. Tests build such records with one builder per type that runs its schema. |
| **Verification** | Name the full check command. Run it after the last edit, even if focused tests passed. Fix failures the change caused and rerun. A failure is pre-existing only if the starting state shows it. Never accept advisories or weaken checks, thresholds, baselines or rules to pass. Report the command, observed result, unfinished work and why checks failed or didn't run. |
| **Rule IDs** | A stable ID starts a bold list label (`- **BOOK-1** …`) or a table row's first cell. Fenced examples don't count. See `scripts/rule-coverage.sh` where installed. Unknown IDs under active prefixes fail. Remove a prefix's tests with its last rule. |
| **Gate changes** | Prove each new or changed gate fails on deliberate violations and missing or crashing tools. Restore and show a pass. |
| **Sandbox** | Never bypass sandbox blocks by changing code, tests, config or dependencies, using substitutes or skipping tests. Report `not run` with the command and refusal. Claim CI passes only from a run you saw. |
| **High-risk** | Flag arithmetic and money (overflow, rounding), time and zones, concurrency, SQL and transactions, auth, input validation, CI gates, deploy settings, new dependencies, and spec departures for line-by-line human review before commit. |
| **AI review log** | Log every notable AI mistake in `docs/ai-review-log.md` with its cause, detection, fix and guardrail decision. Prefer lint, then a test, then an instruction, or explain why none fits. |
| **Handoff** | Final handoffs (done or blocked) and PR descriptions carry both labels, not progress notes. `High-risk:` lists a file and lines or a named function, constraint or migration for each risk, or `none`. `Review log:` gives the logged mistake and guardrail, or "no mistake of mine to log". |
| **Decisions** | Record lasting decisions in `docs/adr/NNNN-title.md` (context, decision, consequences). Amend or supersede revisited records in the same change. |

Copy `templates/ai-review-log.md` and `templates/adr.md` for new files. Record the first ADR (`0001-*.md`) on setup.
<!-- /shared:agents-md-sections -->

| Section | What it must say |
|---|---|
| **Errors** | Never drop an error. Every promise is awaited, returned, or given a handler that uses the error. Every `catch` binds the error and uses it: handle a specific case, log it with its stack, or rethrow with `{ cause: error }`. Lint rejects `catch {}`, `catch { return null }` and `.catch(() => {})`. |
| **TypeScript rules lint cannot check** | Copy in "Rules for AGENTS.md" from [references/typescript.md](references/typescript.md). |

### 2. `npm run check` has these gates

On top of your formatter check, `tsc --noEmit` with `strict`, and Vitest with coverage:

- **Every gate runs**: in a new repository `check` is `sh scripts/check.sh <gates>` (copy `templates/check.sh`), which runs them all and names each one that failed or was not run. An existing check command stays and gains the gates ([references/adoption.md](references/adoption.md#typescript-specifics)).
- **`lint`**: every row under "Lint additions" in [references/typescript.md](references/typescript.md#lint-additions) must fail when shown. Copy `templates/eslint.config.mjs` (add to it, never remove). Existing repositories keep their linter ([references/adoption.md](references/adoption.md#typescript-specifics)) or use oxlint on TypeScript 7 ([references/typescript-7.md](references/typescript-7.md)).
- **`secrets`**: gitleaks over git history *and* working tree via `templates/secrets.sh`, `templates/gitleaks-worktree.toml` (keep allowlist in step with `.gitignore`) and `tools/gitleaks/checksums.txt` (`templates/gitleaks-checksums.txt`). **No Docker and nothing installed.** Checksum mismatch fails; if unreachable it falls back to `gitleaks` on PATH, else prints `secrets: not run` locally and fails in CI.
<!-- shared:secrets-fixtures -->
- **Test values for secret settings** must not look like real secrets. gitleaks flags a key-like name (`API_KEY`, `token`, `secret`) set to a long random-looking literal, such as 16 mixed hex digits, in tests as well, so `secrets` fails in CI even where you could not run it. Use a low-entropy value such as `"kkkkkkkkkkkkkkkk"`, and do not allowlist test files: a real key pasted into a test must still fail.
<!-- /shared:secrets-fixtures -->
- **`rules`**: every spec rule has a test whose own name carries its ID, and no test names an unknown ID under a used prefix. Copy `templates/rules.sh` and `templates/rule-coverage.sh`.
- **`audit`**: `npm audit` over production dependencies at `moderate` and the whole tree at `high`, then `npm audit signatures` via `templates/audit-signatures.sh` (npm only; for pnpm, Yarn or Bun see [references/adoption.md](references/adoption.md#typescript-specifics)). Blocking.
- **Coverage report with critical modules**: the total, plus a higher bar for critical modules (billing, auth, scheduling rules), each measured from its own tests only via `templates/coverage-critical.mjs`. A floor miss is reported, never failing `test`, locally or in CI. No source file is hidden by `coverage.exclude` or an ignore comment without a logged reason. Keep each critical rule in its own small module.
- **`test:race`**, when requests can write shared state concurrently: the concurrency tests 20 times in a row, in `check` and CI, against the real store over separate connections (PGlite, SQLite `:memory:` or a mock cannot race). Leave out and say so in `AGENTS.md` when nothing writes shared state concurrently.
- **`test:server`**, when a new project starts a server: the only tests that open a port ([references/http-server.md](references/http-server.md)).
- **A gate that needs a database or another service** goes through `templates/needs-env.sh` ([references/database.md](references/database.md)): `test:race`, and `test` too where the whole suite needs it. In CI it always runs.
- **`mutation`** (not in `check`; report-only in CI): StrykerJS over critical modules that hold logic (comparisons, arithmetic, boundaries), with `templates/mutation-report.mjs`. Zero tested mutants is a failure, not a score. **If your sandbox refuses to install it, set the gate up anyway** ([references/typescript.md](references/typescript.md#toolchain-and-pinning)): `not run`, not left out.

### 3. CI/CD follows these rules

- CI runs the same `npm run` scripts as local, one job per gate.
<!-- shared:ci-rules -->
- **Blocking vs report-only is explicit.** AGENTS.md or the workflow header lists which jobs are required checks. The list only documents them: a branch ruleset on `main` that requires those checks is what blocks a merge, and only a repository admin can set it, so say in your final message that it still has to be set. A report-only job (mutation, Trivy, e2e while it stabilises) must end as success whatever its tool finds, or it blocks deploys; see [references/ci-cd.md](references/ci-cd.md#report-only-job-pattern) for the pattern and promotion.
- Job ids are the required check names: keep them stable and do not add `name:` to those jobs.
- **Deploy only after every required check passes on `main`.**
<!-- /shared:ci-rules -->
- Each tool is an exact-version dev dependency in `package-lock.json`, installed with `npm ci`, which verifies its checksum. Node is pinned in `.nvmrc` and CI reads it (`node-version-file`). `.npmrc` sets `ignore-scripts=true`.
- Dependabot covers `npm` (with TypeScript majors ignored until typescript-eslint supports them) and `github-actions` (plus `docker` for any Dockerfile or compose file of your own).
- Add jobs from [references/optional-ci.md](references/optional-ci.md) only when its trigger above holds; `npm audit` stays the blocking vulnerability gate.

## Verify before reporting done

Run `npm run check` and show each new or changed gate failing once on a deliberate violation, then restore: read [references/verify.md](references/verify.md) for each gate's proof and the full files checklist.

`check` ends with `check: not run:` naming each gate that needs something this machine lacks: `test` and `test:race` without their database, `secrets` with no network and no gitleaks. List each as `not run` and show it in CI. Do not remove any from `check`, and do not start a database or a container to run one unless the user says you may.

<!-- shared:verify-report -->
**Scratch work outside the repository goes in a folder you made.** Create it with `mktemp -d`, as in `mktemp -d "${TMPDIR:-/tmp}/proof.XXXXXX"`, never under a fixed name such as `/tmp/proof`: other sessions share the temp folder. Leave these folders in place: list them in your final message and offer to delete them.

Report what you ran and what each printed. Then give a `Gates:` list with one line for every gate, not only those in [references/verify.md](references/verify.md): each gate in `check`, mutation, and any that is report-only or was left out. Mark each with one of:

- `proven`: you showed it failing on a deliberate violation, and say which;
- `passes, not proven`: it ran clean but you never showed it failing;
- `not run`: it could not run here, and say why. Add where it has run instead: `not run here, passes in CI` with the CI run you saw, or `not run anywhere` when no CI run exists yet (nothing is pushed, or the job has not run). A gate not run anywhere is written but untested: say that its first CI run is still to be read;
- `not available`: an existing repository's versions cannot run it, so it was left out; say what would make it available and what goes unchecked.

**Your sandbox is not the project** (see section 1): never work round a sandbox block with stand-ins, skipped tests or config changes; mark the gate `not run` with what was refused, and claim CI only when you saw the run.
<!-- /shared:verify-report -->
