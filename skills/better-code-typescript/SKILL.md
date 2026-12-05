---
name: better-code-typescript
description: Use when starting a new TypeScript or Node.js project or service, when setting up a TypeScript repository's tooling, quality gates, CI/CD (GitHub Actions, Dependabot, npm, ESLint, Vitest) or AGENTS.md/CLAUDE.md, or when TypeScript code is written by AI coding agents for a human to review.
---

# Better code: TypeScript

## Overview

Set the repository up the way you normally would: npm and `package-lock.json`, `tsc` with `strict`, a test runner with a coverage floor, a `check` script, CI, Dependabot. You already do that well. This skill is the part you leave out by default: the controls that make AI-written code safe for a human to review and keep it safe as the project grows.

**The repository is not ready until every item in the contract below exists.** Each item is an addition to your usual setup, not a replacement. The check command is `npm run check`. It runs every gate below, in order, and stops at the first failure.

Two choices are made for you, because the alternatives remove a gate:

- **TypeScript 6.0, not 7.** typescript-eslint supports TypeScript `<6.1` only, and its type-aware rules are the error-handling gate below. Pin `typescript` exactly to 6.0.x, record the choice in an ADR, and move to 7 when typescript-eslint supports it.
- **ESLint with typescript-eslint for lint.** Biome has no type-aware rules for these cases: on the same error-handling probe it flagged 2 of 10 shapes, typescript-eslint plus this skill's rules flag all 10. Use any formatter you like.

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
| **Errors** | Never drop an error. Every promise is awaited, returned, or given a handler that uses the error. Every `catch` binds the error and uses it: handle a specific case, log it with its stack, or rethrow with `{ cause: error }`. `catch {}`, `catch { return null }` and `.catch(() => {})` are not handling it; the lint config below rejects them. |
| **TypeScript rules lint cannot check** | The rules in [references/typescript.md](references/typescript.md) under "Rules for AGENTS.md". Copy them in. |

In TypeScript test names the rule ID goes in the test title: `it("BOOK-3: rejects an overlapping booking", …)`.

### 2. `npm run check` has these gates

On top of your formatter check, `tsc --noEmit` with `strict`, and Vitest with a coverage floor:

- **`lint`**: ESLint with typescript-eslint `strictTypeChecked` and the error-handling rules in `templates/eslint.config.mjs`. Copy the template; add to it, never remove from it.
- **`secrets`**: gitleaks over git history *and* the working tree, so a secret is caught before it is committed. It runs the official gitleaks container image, pinned by digest in `tools/gitleaks/Dockerfile`, through `scripts/secrets.sh`. **The check command needs Docker locally**; CI runners have it. Without Docker the gate fails; it never skips.
- **`rules`**: every spec rule has a test whose own name carries its ID, and no test names an ID the spec lacks. Use `templates/rule-coverage.sh`, run through `scripts/rules.sh` (`templates/rules.sh`), which reads the test names from `vitest list --json`. `vitest list` leaves out `it.skip` and `it.todo` tests, so they do not count.
- **`audit`**: `npm audit` over production dependencies at `moderate`, over the whole tree at `high`, and `npm audit signatures`. It is blocking.
- **Coverage gate with critical modules**: a total minimum in `vitest.config.ts`, plus a higher bar for the modules where a bug costs most (billing, auth, scheduling rules), each measured from that module's own tests only. Use `templates/coverage-critical.mjs`. Keep each critical rule in a small module of its own: a module that mixes rooms and bookings can only be measured by both sets of tests.
- **`test:race`**: the concurrency tests 20 times in a row, against the real database engine, inside `check` and as its own CI job. A race or deadlock that fails one run in five passes a single run, and an in-process stand-in (PGlite, an in-memory database, a mock) cannot race at all.
- **`mutation`** (not in `check`; report-only in CI): StrykerJS over the critical modules that hold logic (comparisons, arithmetic, boundaries), with `scripts/mutation-report.mjs`. A run that tests zero mutants is a failure, not a score.

Scripts, configs and tool pinning: [references/typescript.md](references/typescript.md).

### 3. CI/CD follows these rules

- CI runs the same `npm run` scripts as local, one job per gate.
<!-- shared:ci-rules -->
<!-- generated from shared/blocks/ci-rules.md: edit it there, then run scripts/sync-shared.sh -->
- **Blocking vs report-only is explicit.** AGENTS.md or the workflow header lists which jobs are required checks. A report-only job (mutation, Trivy, e2e while it stabilises) uses `continue-on-error` on its steps and always exits 0, or it blocks the deploy like a failed gate. Promote it to required once it has been stable.
- Job ids are the required check names: keep them stable and do not add `name:` to those jobs.
- **Deploy only after every required check passes on `main`.**
<!-- /shared:ci-rules -->
- Tools are pinned and checksum-verified through the package manager: TypeScript, ESLint, typescript-eslint, Vitest and Stryker are exact-version dev dependencies in `package-lock.json` (sha512 `integrity` per package), installed with `npm ci`. Node is pinned in `.nvmrc` and CI reads it (`node-version-file`). `.npmrc` sets `ignore-scripts=true`. gitleaks is pinned by image digest. No release downloads.
- Dependabot covers `npm` (with TypeScript majors ignored until typescript-eslint supports them), `github-actions`, and `docker` for `/tools/gitleaks` (plus any Dockerfile or compose file of your own).
- Optional, by situation: SonarQube/SonarCloud when an organisation and token exist; Trivy with an SBOM, report-only, when licences or a supply-chain inventory matter (`npm audit` stays the blocking vulnerability gate); browser tests, report-only until stable, when there is a UI.

Snippets for the jobs, the report-only mutation job and deploy gating: [references/ci-cd.md](references/ci-cd.md).

### 4. These files exist

| File | From |
|---|---|
| `docs/ai-review-log.md` | `templates/ai-review-log.md` |
| `docs/adr/0001-<first decision>.md` | `templates/adr.md` (a good first ADR: TypeScript 6.0 for type-aware lint, the database choice, or how a concurrency rule is enforced) |
| `eslint.config.mjs` | `templates/eslint.config.mjs` |
| `scripts/coverage-critical.mjs` | `templates/coverage-critical.mjs` |
| `scripts/mutation-report.mjs` | `templates/mutation-report.mjs` |
| `scripts/secrets.sh` | `templates/secrets.sh` |
| `scripts/rule-coverage.sh` | `templates/rule-coverage.sh` |
| `scripts/rules.sh` | `templates/rules.sh` |
| `scripts/gitleaks-worktree.toml` | `templates/gitleaks-worktree.toml` (keep its allowlist in step with `.gitignore`) |
| `tools/gitleaks/Dockerfile` | `templates/gitleaks.Dockerfile` |

## Verify before reporting done

Run `npm run check` and show each new gate failing once, then restore:

| Gate | Deliberate violation |
|---|---|
| `secrets` | a fake token in a common token format in an untracked file such as `.env.example` (delete it afterwards); and `npm run secrets` with Docker stopped or absent must fail, not pass |
| `rules` | add a rule to `docs/spec.md` with no test; then a test whose name carries an ID the spec lacks; then break the listing (a test file that does not compile); then make a rule's only test `it.skip` or `it.todo`: each must fail `npm run rules`. A rule ID only in a `describe` title around the test must fail too |
| `audit` | `npm audit` in a scratch folder whose `package.json` holds `"lodash": "4.17.20"` (`npm install --package-lock-only --ignore-scripts` first) |
| coverage gate | raise a critical module's `min` above its current figure |
| `lint` | in a scratch file under `src/`: an unawaited call to an async function, `catch { return null }`, and `.catch(() => {})` |
| `test:race` | remove the lock or constraint the concurrency tests protect; `npm run test:race` must fail. Run it once with the database unreachable too: it must fail, not pass on a stand-in |
| report-only job | reason through it: a failing step still ends the job as success |

If Docker or the database is not available where you work, say so and show those gates in CI instead. Do not remove them from `check`.

<!-- shared:verify-report -->
<!-- generated from shared/blocks/verify-report.md: edit it there, then run scripts/sync-shared.sh -->
Report what you ran and what each printed. If a gate could not be shown failing, say so.
<!-- /shared:verify-report -->

## Common mistakes

| Mistake | Effect | Fix |
|---|---|---|
| TypeScript 7 installed because it is the latest | typescript-eslint refuses it, and the type-aware rules that catch dropped promises and errors are gone; Biome catches 2 of 10 of those shapes | Pin `typescript` to 6.0.x and ignore its majors in Dependabot until typescript-eslint supports 7 |
| Concurrency tests run on PGlite, SQLite `:memory:` or a mock | One connection: the "simultaneous" requests run one after another, so removing the lock still passes | `test:race` against the real engine with separate connections; the concurrency test file fails when the database is not configured |
| A critical module's coverage taken from the whole suite | Tests for other modules meet its bar for it | `scripts/coverage-critical.mjs` with that module's own test files |
| A placeholder secret the app accepts (`API_KEY=change-me-…` in `.env.example` or the README) | Copying the example gives a running service with a published key | Example values are rejected at startup (empty, or a marker the config check refuses) |
| Stryker run with parallel workers against one shared test database | Workers break each other's tests, and those mutants count as killed: the score is inflated | `"concurrency": 1`, or one database per worker |
| Stryker leaves `.stryker-tmp/` after a crash | Vitest picks up the copied test files, and later runs fail or count twice | `.stryker-tmp/**` in Vitest's `exclude` and in `.gitignore` |
| `npm audit --omit=dev` only | A compromised build or test tool runs in CI with the repository checked out | The whole tree at `high` as well as production at `moderate` |

<!-- shared:common-mistakes -->
<!-- generated from shared/blocks/common-mistakes.md: edit it there, then run scripts/sync-shared.sh -->
| Mistake | Effect | Fix |
|---|---|---|
| A report-only job exits non-zero | It blocks merges and deploys like a required gate | `continue-on-error` on each step that can fail; the summary step ends with `exit 0` |
| A rule ID only in a comment, a docstring, or a file, class or `describe` name | The `rules` gate fails, and no one can tell which test checks the rule | The ID at the start of a word in the test's own name |
<!-- /shared:common-mistakes -->
