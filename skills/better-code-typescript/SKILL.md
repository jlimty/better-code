---
name: better-code-typescript
description: Use when starting a new TypeScript or Node.js project or service, or when asked to set up or audit a TypeScript repository's quality gates, CI/CD (GitHub Actions, Dependabot, npm, ESLint, Vitest), AGENTS.md or review controls for AI-written code. Not for routine feature work or bug fixes; a repository that has these controls carries them in its AGENTS.md.
---

# Better code: TypeScript

## Overview

Set the repository up the way you normally would. This skill is the part you leave out by default: the controls that make AI-written code safe for a human to review and keep it safe as the project grows.

**When the whole contract applies (see Scope), the repository is not ready until every item below exists.** Each item is an addition to your usual setup, not a replacement. The check command is `npm run check`.

Two choices are made for a new repository, because the alternatives remove a gate:

- **TypeScript 6.0, not 7.** typescript-eslint supports TypeScript `<6.1` only, and only from 8.58.0. Its type-aware rules are the error-handling gate below, and on TypeScript 7 it cannot lint a file at all. Pin `typescript` exactly to 6.0.x and `typescript-eslint` to 8.58.0 or later, record the choice in an ADR, and move to 7 when typescript-eslint supports it. An existing repository on another version keeps it (adoption.md).
- **ESLint with typescript-eslint for lint, not Biome**, whose stable rules miss most of the dropped-error cases (8 of 10 when tried). Use any formatter you like.

<!-- shared:scope -->
<!-- generated from shared/blocks/scope.md: edit it there, then run scripts/sync-shared.sh -->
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
| [references/optional-ci.md](references/optional-ci.md) | there is a SonarQube organisation and token, a UI to test in a browser, or a need for licence checks, a supply-chain inventory (Trivy) or security patterns (Semgrep) |

For an audit, read each one that fits the repository. They say what to check for; change nothing.

## The contract

### 1. AGENTS.md has these sections

<!-- shared:agents-md-sections -->
<!-- generated from shared/blocks/agents-md-sections.md: edit it there, then run scripts/sync-shared.sh -->
The rules live in `AGENTS.md`, which most agents read directly. A new repository also gets a `CLAUDE.md` containing only `@AGENTS.md`, for Claude Code. An existing `CLAUDE.md` keeps everything it says, plus an `@AGENTS.md` line if it has none. Besides your usual commands, layout and conventions, `AGENTS.md` contains each of these, worded for the project:

| Section | What it must say |
|---|---|
| **Spec and rule IDs** | Where the spec lives. Each behaviour rule has an ID, which starts a list item's bold label (`- **BOOK-1** …`, `- **BOOK-1 Overlaps:** …`) or a table row's first cell (`\| BOOK-1 \| … \|`). If there is no spec yet, create it with the first rules before the code. A fenced code block holds examples, not rules. With the `rules` gate, the header of `scripts/rule-coverage.sh` has the exact format. |
| **Tests from rules** | Tests are written from the rule IDs, not from the implementation: a test that only restates the code proves nothing. Every rule has a test whose own name carries its ID at the start of a word (`TestCreateBooking_BOOK3_RejectsOverlap`, `test_book3_rejects_overlap`, `'BOOK-3: rejects an overlap'`); a comment, a docstring, or a file, class or `describe` name does not count. Neither does a test its runner skips unconditionally (`it.skip`, `it.todo`, `@pytest.mark.skip`, a Go test whose first statement is `t.Skip`). Whether a conditional skip counts depends on the runner (the language reference says), and the `rules` gate cannot see a later skip inside a test body: the reviewer checks both. The gate fails on a test name with an ID the spec does not define, under a prefix it still uses. When a prefix loses its last rule, remove its tests in the same change: the gate cannot see them. |
| **Gates are proven** | A new or changed gate is shown failing on a deliberate violation before it is trusted, including when its own tool is missing or crashes. |
| **Your sandbox is not the project** | When the agent's own sandbox stops a gate (blocked ports or network, a read-only folder, a package that will not install), the agent changes no code, tests, dependencies or config to get round it, and does not run the gate another way: not on a different set of packages from the lock file, against a stand-in, or with a test skipped. The gate is `not run` in the handoff, with the command and what the sandbox refused. A CI pass is claimed only when a CI run was seen. |
| **High-risk changes** | Agents flag these for the human to read line by line before commit: money or numeric arithmetic (overflow, rounding), time and time zones, concurrency, SQL and transactions, auth and input validation, CI gates and deploy settings, new dependencies, any departure from the spec. |
| **AI review log** | Every AI mistake found goes in `docs/ai-review-log.md`: what went wrong, what caught it, the fix, and a guardrail decision. Prefer the strongest that fits: a lint rule, then a test, then an AGENTS.md rule, or "none" with a reason. |
| **Handoff** | Every change ends with a final message (and a pull request description, when there is one) that has two labelled parts, even when one is empty. `High-risk:` each high-risk part as a file with a line range, or a named function, constraint or migration, so the reviewer can open it without searching; `none` when nothing on the list was touched. `Review log:` the mistake and guardrail decision added to `docs/ai-review-log.md`, or "no mistake of mine to log". |
| **Decisions** | `README.md` is the primary documentation, updated in the same change. A decision whose reasoning must survive goes in `docs/adr/NNNN-title.md` (context, decision, consequences). When it is revisited, amend its record or add one that supersedes it, in the same change. |
<!-- /shared:agents-md-sections -->

| Section | What it must say |
|---|---|
| **Errors** | Never drop an error. Every promise is awaited, returned, or given a handler that uses the error. Every `catch` binds the error and uses it: handle a specific case, log it with its stack, or rethrow with `{ cause: error }`. `catch {}`, `catch { return null }` and `.catch(() => {})` do not handle it; lint rejects them. |
| **TypeScript rules lint cannot check** | Copy in "Rules for AGENTS.md" from [references/typescript.md](references/typescript.md). |

### 2. `npm run check` has these gates

On top of your formatter check, `tsc --noEmit` with `strict`, and Vitest with a coverage floor:

- **Every gate runs**: in a new repository `check` is `sh scripts/check.sh <gates>`, which runs them all and names each one that failed or was not run. In a chain of `&&`, a failing test hides what `audit` and `secrets` find. An existing check command stays and gains the gates (adoption.md).
- **`lint`**: the gate is the table of cases under "Lint additions" in [references/typescript.md](references/typescript.md): each row fails when you show it. The linter is how a project meets it. Copy `templates/eslint.config.mjs` (typescript-eslint `strictTypeChecked`, `eslint-plugin-sonarjs` and this skill's error-handling rules). Add to it, never remove from it. An existing repository keeps another linter it already has (adoption.md), or uses oxlint where typescript-eslint does not support its TypeScript (typescript-7.md).
- **`secrets`**: gitleaks over git history *and* the working tree, so a secret is caught before it is committed. `scripts/secrets.sh` downloads the release pinned in `tools/gitleaks/checksums.txt` and checks its SHA-256. **It needs no Docker and nothing installed.** A download that does not match its checksum fails. If the release cannot be fetched, it uses a `gitleaks` already on PATH and says so. With neither, it prints `secrets: not run` locally and fails in CI.
<!-- shared:secrets-fixtures -->
<!-- generated from shared/blocks/secrets-fixtures.md: edit it there, then run scripts/sync-shared.sh -->
- **Test values for secret settings** must not look like real secrets. gitleaks flags a key-like name (`API_KEY`, `token`, `secret`) set to a long random-looking literal, such as 16 mixed hex digits, in tests as well, so `secrets` fails in CI even where you could not run it. Use a low-entropy value such as `"kkkkkkkkkkkkkkkk"`, and do not allowlist test files: a real key pasted into a test must still fail.
<!-- /shared:secrets-fixtures -->
- **`rules`**: every spec rule has a test whose own name carries its ID, and no test names an ID the spec lacks under a prefix it uses. `scripts/rules.sh` runs `scripts/rule-coverage.sh`.
- **`audit`**: `npm audit` over production dependencies at `moderate` and over the whole tree at `high` (a compromised build or test tool runs in CI too), then `npm audit signatures` through `scripts/audit-signatures.sh`. It is blocking. The script is for npm only: for pnpm, Yarn or Bun see adoption.md.
- **Coverage gate with critical modules**: a total minimum in `vitest.config.ts`, plus a higher bar for the modules where a bug costs most (billing, auth, scheduling rules), each measured from that module's own tests only, never from the whole suite. Use `templates/coverage-critical.mjs`. No source file is hidden from coverage by `coverage.exclude` or an ignore comment without a logged reason. Keep each critical rule in a small module of its own, or only a mix of tests can measure it.
- **`test:race`**, when requests can write shared state at the same time (a database, a file, an in-memory store): the concurrency tests 20 times in a row, inside `check` and as its own CI job, because a race or deadlock that fails one run in five passes a single run. They run against the store the project really uses, with truly concurrent callers (for a database, the production engine over separate connections). An in-process stand-in (PGlite, SQLite `:memory:`, a mock) cannot race at all. A tool with no concurrent writers leaves the gate out and says so in `AGENTS.md`.
- **`test:server`**, when a new project starts a server: the only tests that open a port (typescript.md).
- **A gate that needs a database or another service** goes through `scripts/needs-env.sh` (database.md): `test:race`, and `test` too where the whole suite needs it. In CI it always runs.
- **`mutation`** (not in `check`; report-only in CI): StrykerJS over the critical modules that hold logic (comparisons, arithmetic, boundaries), with `scripts/mutation-report.mjs`. A run that tests zero mutants is a failure, not a score. **If your sandbox refuses to install it, set the gate up anyway** (typescript.md): `not run`, not left out.

### 3. CI/CD follows these rules

- CI runs the same `npm run` scripts as local, one job per gate.
<!-- shared:ci-rules -->
<!-- generated from shared/blocks/ci-rules.md: edit it there, then run scripts/sync-shared.sh -->
- **Blocking vs report-only is explicit.** AGENTS.md or the workflow header lists which jobs are required checks. The list only documents them: a branch ruleset on `main` that requires those checks is what blocks a merge, and only a repository admin can set it, so say in your final message that it still has to be set. A report-only job (mutation, Trivy, e2e while it stabilises) never fails on what its tool finds, or it blocks the deploy like a failed gate: the step that runs the tool records the exit status and ends with `exit 0` (an action step gets `continue-on-error: true`). Promote it to required once it has been stable, and change that ending: the step exits with the recorded status, and non-zero when the run produced no score; an action step loses its `continue-on-error`.
- Job ids are the required check names: keep them stable and do not add `name:` to those jobs.
- **Deploy only after every required check passes on `main`.**
<!-- /shared:ci-rules -->
- Each tool is an exact-version dev dependency in `package-lock.json`, installed with `npm ci`, which verifies its checksum. Node is pinned in `.nvmrc` and CI reads it (`node-version-file`). `.npmrc` sets `ignore-scripts=true`.
- Dependabot covers `npm` (with TypeScript majors ignored until typescript-eslint supports them) and `github-actions` (plus `docker` for any Dockerfile or compose file of your own).
- The jobs in optional-ci.md are added by situation. Semgrep, Trivy and browser tests are report-only; `npm audit` stays the blocking vulnerability gate.

## Verify before reporting done

Run `npm run check` and show each new gate failing once, then restore:

| Gate | Deliberate violation |
|---|---|
| `check` runs every gate | the lint violation below: `check` fails, its `check: failed:` line names `lint`, and its output still shows `audit` and the gates after it running |
| `secrets` | a fake token in a common token format in an untracked file such as `.env.example` (delete it afterwards); then change one digit of this platform's line in `tools/gitleaks/checksums.txt` and run it with an empty cache (`GITLEAKS_CACHE=$(mktemp -d "${TMPDIR:-/tmp}/gitleaks.XXXXXX")`): it must fail on the checksum, not fall back (restore the file afterwards) |
| `rules` | add a rule to `docs/spec.md` with no test; then a test whose name carries a number the spec lacks under a prefix it uses (`BOOK-99` when the spec has `BOOK-1`; an unknown prefix is not checked); then break the listing (a test file that does not compile); then make a rule's only test `it.skip` or `it.todo`: each must fail `npm run rules`. A rule ID only in a `describe` title around the test must fail too |
| `audit` | `npm audit` in a scratch folder whose `package.json` holds `"lodash": "4.17.20"` (`npm install --package-lock-only --ignore-scripts` first) |
| coverage gate | raise a critical module's `min` above its current figure |
| `lint` | in a scratch file under `src/`: an unawaited call to an async function, `catch { return null }`, `.catch(() => {})` and `/* v8 ignore next */`; and a `coverage.exclude` entry in `vitest.config.ts` |
| `test:race` | remove the lock or constraint the concurrency tests protect; `npm run test:race` must fail. Where the store is a database, also show the two failures under "Prove the guard" in database.md |
| report-only job | reason through it: a failing step still ends the job as success |

`check` ends with a `check: not run:` line naming each gate that needs something this machine lacks: `test` and `test:race` without their database, `secrets` with no network and no gitleaks. List each as `not run` and show it in CI. Do not remove any of them from `check`, and do not start a database or a container to run one unless the user has said you may.

<!-- shared:verify-report -->
<!-- generated from shared/blocks/verify-report.md: edit it there, then run scripts/sync-shared.sh -->
**Scratch work outside the repository goes in a folder you made.** Create it with `mktemp -d`, as in `mktemp -d "${TMPDIR:-/tmp}/proof.XXXXXX"`, never under a fixed name such as `/tmp/proof`: other sessions share the temp folder. Leave these folders in place: list them in your final message and offer to delete them.

Report what you ran and what each printed. Then give a `Gates:` list with one line for every gate, not only those in the table above: each gate in `check`, mutation, and any that is report-only or was left out. Mark each with one of:

- `proven`: you showed it failing on a deliberate violation, and say which;
- `passes, not proven`: it ran clean but you never showed it failing;
- `not run`: it could not run here, and say why. Add where it has run instead: `not run here, passes in CI` with the CI run you saw, or `not run anywhere` when no CI run exists yet (nothing is pushed, or the job has not run). A gate not run anywhere is written but untested: say that its first CI run is still to be read;
- `not available`: an existing repository's versions cannot run it, so it was left out; say what would make it available and what goes unchecked.

**Your sandbox is not the project.** When your sandbox stops a gate (blocked ports or network, a read-only folder), do not change code, tests, dependencies or config to get round it. That includes another test library, an in-process stand-in and a skipped test. The gate is `not run`, with the command and what was refused. Do not say it passes or will pass in CI unless you saw the run.
<!-- /shared:verify-report -->

## The contract's files

Each of these exists when the whole contract applies. In an existing repository, adoption.md's exceptions come first.

- `scripts/`, each copied from the same name in `templates/`: `audit-signatures.sh` (npm only), `check.sh`, `coverage-critical.mjs`, `mutation-report.mjs`, `rule-coverage.sh`, `rules.sh`, `secrets.sh`, `gitleaks-worktree.toml` (keep its allowlist in step with `.gitignore`), and `needs-env.sh` only where a gate needs a database or another service.
- `eslint.config.mjs` from `templates/eslint.config.mjs`, or the oxlint files where typescript-7.md applies.
- `tools/gitleaks/checksums.txt` from `templates/gitleaks-checksums.txt`.
- `docs/ai-review-log.md` from `templates/ai-review-log.md`.
- `docs/adr/0001-<first decision>.md` from `templates/adr.md`. TypeScript 6.0 for type-aware lint makes a good first one.
