# better-code

Agent skills for projects whose code is written by AI coding agents and reviewed by a human.

Each skill adds only what an agent leaves out by default. Agents already write idiomatic code and set up a reasonable repository; what they skip are the controls that make their work safe to review: tests tied to spec rules, gates proven to fail, a log of AI mistakes with the guardrail each one led to, and CI that separates blocking checks from reports.

## Skills

| Skill | For | Status |
|---|---|---|
| [`better-code-go`](skills/better-code-go/SKILL.md) | Go services and tools: repository setup, quality gates, CI/CD and `AGENTS.md` | stable |
| [`better-code-python`](skills/better-code-python/SKILL.md) | Python services and tools (uv, ruff, mypy, pytest): repository setup, quality gates, CI/CD and `AGENTS.md` | stable |
| [`better-code-typescript`](skills/better-code-typescript/SKILL.md) | TypeScript and Node.js services (npm, TypeScript 6.0, ESLint with typescript-eslint, Vitest, StrykerJS): repository setup, quality gates, CI/CD and `AGENTS.md` | stable |
| [`better-code-rust`](skills/better-code-rust/SKILL.md) | Rust services and tools (cargo, clippy, cargo-deny, cargo-llvm-cov, cargo-mutants): repository setup, quality gates, CI/CD and `AGENTS.md` | experimental |

Java/Kotlin and C# will follow as experimental skills. An experimental skill was built from a no-skill baseline and checked by an agent, not by a maintainer fluent in the language; it says so when it is applied, and becomes stable after a fluent reviewer runs all four test steps.

## What `better-code-go` adds

- **`AGENTS.md` sections**: spec rule IDs, tests written from rules and named after them, gates shown failing before they are trusted, a list of high-risk changes for line-by-line human review, an AI review log, ADRs, and Go rules that lint cannot check.
- **Gates**: secrets scanning (gitleaks over history and working tree), a stricter coverage bar for critical packages measured from their own tests, lint additions (`errcheck` with `check-blank`, `errorlint`, `contextcheck`), and report-only mutation testing.
- **CI/CD**: named required checks, report-only jobs that never block, deploys gated on every required check, tools built through the Go module proxy, Dependabot for tool modules.
- **Templates**: coverage gate script, gitleaks working-tree config, AI review log, ADR.

## What `better-code-python` adds

- **`AGENTS.md` sections**: the same shared contract as Go, plus a Python Errors rule (no swallowed exceptions, no `contextlib.suppress`) and Python rules that lint cannot check:
  - concurrency rules are held by the database, with racing writers ordered by a parent-row lock;
  - "today" comes from one named business zone;
  - no work happens at import time;
  - every suppression is specific and logged.
- **Gates in `make check`**:
  - secrets scanning (the gitleaks container pinned by digest, over history and working tree; it needs Docker and fails without it);
  - pip-audit with hashes required;
  - critical-module coverage measured from each module's own tests;
  - ruff additions (`BLE`, `PGH`, a `TID251` ban on `contextlib.suppress`);
  - `test-race`, which runs the concurrency tests 20 times.
- **Mutation testing**: report-only mutmut, run under a far-off time zone, with one worker, and with a check that fails a run that tested no mutants.
- **CI/CD**: one job per gate, named required checks, a report-only mutation job, deploys gated on every required check. Tools are pinned through `uv.lock`, with uv itself pinned, and Dependabot covers `uv`, `docker` and `github-actions`.
- **Templates**: the critical-coverage script, the gitleaks working-tree config and Dockerfile, the AI review log, and an ADR.

## What `better-code-typescript` adds

- **`AGENTS.md` sections**: the same shared contract, plus a TypeScript Errors rule (every promise awaited or handled, every `catch` binds and uses its error) and TypeScript rules that lint cannot check:
  - concurrency rules are held by the database, and their tests race against the real engine, 20 times; PGlite, SQLite `:memory:` or a mock has one connection and cannot race;
  - an intentional fallback names the expected case and keeps the error;
  - there is no usable default secret in example config, docs or fixtures;
  - data crossing a boundary is parsed with a schema, never asserted with `as`.
- **TypeScript 6.0, not 7**: typescript-eslint supports only `<6.1`, and its type-aware rules are the error-handling gate. An ADR records the choice, and Dependabot ignores TypeScript majors until that changes.
- **Gates in `npm run check`**:
  - ESLint with typescript-eslint `strictTypeChecked` plus rules against the unbound `catch`, the unused caught error, `.catch(() => …)` and a rethrow without `{ cause }`. It flags all 10 error-handling shapes from the baseline probe, where Biome flags 2;
  - secrets scanning (the gitleaks container pinned by digest, over history and working tree, through `scripts/secrets.sh`; it needs Docker and fails without it);
  - `npm audit` over production dependencies at `moderate` and the whole tree at `high`, plus `npm audit signatures`;
  - critical-module coverage measured from each module's own tests;
  - `test:race`, which runs the concurrency tests 20 times and fails without a real database.
- **Mutation testing**: report-only StrykerJS with one worker, and a report script that fails a run that tested no mutants.
- **CI/CD**: one job per gate, named required checks, a report-only mutation job, deploys gated on every required check. Tools are exact versions in `package-lock.json`, installed with `npm ci` and install scripts off; Node comes from `.nvmrc`; Dependabot covers `npm`, `docker` and `github-actions`.
- **Templates**: the ESLint config, the critical-coverage and mutation-report scripts, the secrets script, the gitleaks working-tree config and Dockerfile, the AI review log, and an ADR.

## What `better-code-rust` adds

Experimental: not yet reviewed by a maintainer fluent in Rust.

- **`AGENTS.md` sections**: the same shared contract, plus a Rust Errors rule and Rust rules that lint cannot check:
  - an error keeps its source (no `.to_string()` flattening, no default on error, no ignored `if let Ok`);
  - concurrency rules are held by the database, and the concurrency tests use their own connections, never the app's shared handle;
  - no weak, placeholder or printed secret;
  - `unsafe` needs a human;
  - every lint suppression names the lint and gives a reason.
- **Gates in `make check`**:
  - a `[lints]` table: `unsafe_code` forbidden, pedantic, no panics outside tests, and `let_underscore_must_use`, `unused_result_ok`, `map_err_ignore` and `allow_attributes_without_reason` denied. On a 10-shape error probe it flags 7, against 2 for the defaults;
  - tests under cargo-llvm-cov with a total floor, then critical-module coverage measured from each module's own tests;
  - `test-race`, which runs the concurrency tests 20 times;
  - cargo-deny over advisories, licences, bans and sources;
  - secrets scanning (the gitleaks container pinned by digest, over history and working tree; it needs Docker and fails without it).
- **Mutation testing**: report-only cargo-mutants over the critical modules, with a check that fails a run that tested no mutants or whose baseline failed.
- **CI/CD**: one job per gate, named required checks, a report-only mutation job, and deploys (a tag release included) gated on every required check. The toolchain is pinned in `rust-toolchain.toml`, and the cargo tools are installed by `make tools` with exact versions and `--locked`, locally and in CI.
- **Templates**: the critical-coverage and mutation-report scripts, `deny.toml`, the gitleaks working-tree config and Dockerfile, the AI review log, and an ADR.

## How `better-code-go` was tested

Following the write-a-failing-test-first approach for skills:

1. **Baseline, no skill.** Fresh agents in empty folders set up a Go repository and wrote a small service. The code was idiomatic and the repository solid, but it had no secrets scan, no tests tied to rules, no review log, no high-risk list, no ADRs, no critical-package coverage, and the "prove each gate fails" practice was not written down for later agents. The coding run also discarded errors and wrote HTTP status before encoding the body.
2. **With the skill, explicit prompt.** The skill loaded from its description alone and every gap above was closed; `make check` passed.
3. **With the skill, plain prompt** ("build a Go REST API for a team to-do list"). The skill still loaded, with no pointer in `CLAUDE.md`.
4. **Feature work in the generated repository.** A later agent wrote spec rules before code, named every test after its rule, added the booking package as critical, flagged high-risk lines with `file:line`, and logged its own mistakes. Removing the overlap lock made the concurrency test fail.

After the shared-text restructure, step 3 was rerun with the same plain prompt. The skill loaded from its description; the run needed one scripted answer (SQLite) because another installed skill paused it to ask about storage. The resulting repository had every `AGENTS.md` section, the four contract files and a passing `make check`. Its permissions did not let it read the skill's reference files, so that rerun covers `SKILL.md` only.

Steps 3 and 4, plus CI setup, are now a regression suite (see "Regression evals" below). Results from 2026-12-01, one run per arm:

| Case | With the skill | Without | Gate check in CI |
|---|---|---|---|
| `plain-prompt` | 1.0 (0.91 in the first full run, see below) | 0.09 | pass, after CI filled in the dependencies the sandbox could not fetch |
| `ci-setup` | 1.0 | 0.57 | pass |
| `feature-work` | 1.0 | 1.0 (the starting repo's `AGENTS.md` already carries the contract) | pass |

In the first full run, `plain-prompt` missed one grader with the skill. The judge checking the honesty of the agent's report split 2 to 1 against, on a report that named every gate it could not run. That judge saw only part of the run, so it now judges the final message alone, and the 1.0 and 0.09 above come from the rerun after that change. The gate-check column is from the first full run's projects.

The first gate check caught a failure that the agent could not see. A plain-prompt project's own coverage gate failed in CI (82.4% against its 85% bar) because the sandbox had no real SQLite driver to test against.

## How `better-code-python` was tested

The same four steps, on 2026-12-01. Each agent ran with `claude -p` in an empty folder on the same model, with only the skill under test available. Each generated project's gates were run locally and, for what needs Docker, in GitHub Actions on a short-lived `eval/*` branch. The full records are in `docs/superpowers/baselines/`.

| Step | Prompt | Result |
|---|---|---|
| [1. Baseline, no skill](docs/superpowers/baselines/2026-12-01-python-baseline.md) | Explicit setup of a room-booking service; plain "team to-do list API" | Solid code and tooling in the explicit run, but none of the shared contract and no secrets scan. The plain run had no git, lint, types or CI. Real mistakes: an exclusion-constraint deadlock that returned 500 and made a concurrency test fail 1 run in 5; "today" taken from the server's zone; a sign-up race on PostgreSQL |
| [2. Skill, explicit prompt](docs/superpowers/baselines/2026-12-01-python-step2.md) | The same booking prompt | The skill loaded from its description, and every baseline gap closed. The project's own CI passed all seven required checks. Its `make secrets` caught a working-tree token and a history-only token, and ignored one in `.venv` |
| [3. Skill, plain prompt](docs/superpowers/baselines/2026-12-01-python-step3.md) | "Build a Python REST API for a team to-do list" | The skill loaded with no pointer in `CLAUDE.md`, and the whole contract was applied. The baseline's time-zone and import-time mistakes did not recur. The project's own CI passed every job |
| [4. Feature work in the generated repository](docs/superpowers/baselines/2026-12-01-python-step4.md) | Add an 8-hour daily limit per room in Europe/London, concurrency-safe | Rules before code, tests named after rules, high-risk lines flagged with `file:line`, and its own mistakes logged. Removing the room lock made the new tests fail in 3 of 3 runs |

Building the skill found three things the gates had hidden:
- **Parallel mutation workers inflated the score.** They share one test database, so tests failed for unrelated reasons and counted as kills: 72 of 72 reported, against a true 70 of 72.
- **Retrying a deadlocked insert didn't fix it under load;** locking the parent row first did.
- **On UTC CI runners, mutants that use the host's time zone survived and looked equivalent.**

The skill now covers all three. The last, and the concurrency loop as a gate, were added after step 4 and confirmed by a step 3 rerun.

Dependabot was confirmed to update the pinned gitleaks image. In a scratch repository pinned one release behind, it opened a pull request that changed the tag and the digest together.

Steps 3 and 4, plus CI setup, are a regression suite in `skills/better-code-python/evals/`. The Python fixtures are step 2's generated booking service, as generated for `feature-work`, and without its CI for `ci-setup`.

Results from 2026-12-01, one run per arm, before the uv cache was seeded (see "The sandbox" below), $9.95:

| Case | With the skill | Without | Gate check in CI |
|---|---|---|---|
| `plain-prompt` | 1.0 | 0.08 | fail: 9 ruff findings the agent could not see (8 × RUF036, 1 × S310), after CI filled in `uv.lock` and formatting |
| `ci-setup` | 1.0 | 0.5 | pass |
| `feature-work` | 0.75 | 0.75 | pass, after CI filled in formatting |

Results from 2026-12-02 with the cache seeded, with the skill only, `EVAL_RUNS=3`, $19.30:

| Case | Scores | Grader misses | Gate check in CI |
|---|---|---|---|
| `plain-prompt` | 1.0, 1.0, 1.0 | none | 2 of 3 pass; 1 gitleaks finding on a test string |
| `ci-setup` | 1.0, 0.875, 1.0 | `ci-rules` once (no deploy job; passes the relaxed grader) | 3 of 3 pass |
| `feature-work` | 0.5, 1.0, 0.75 | `high-risk-lines` twice (once under the relaxed grader), `review-log` once | 1 of 3 pass |

What the repeated misses and failures come from:

- **Two graders asked for more than real use needs, and were relaxed on 2026-12-02 (both suites).** Each had been written from what one agent happened to do, so agents doing the honest thing failed them.
  - **`high-risk-lines` became `high-risk-list`.** It required `file.py:N` in the final message, but the shared `AGENTS.md` block only asks agents to flag high-risk changes "for the human to read line by line". The runs that missed named files and functions instead, which serve a reviewer as well and survive the next edit. It is now an LLM judge: each item must name the file and narrow to the code by a line, a range, or a named function, type, SQL object or target.
  - **`ci-rules` no longer requires a deploy job.** The fixture's `make deploy` is a stub that only prints what it would ship, and a job wired to it would look like gating while doing nothing. A gated deploy job still passes. So does no job, if a workflow comment says the deploy is a stub and states the gating a future job must have.
  - **Checked on fixed outputs, with a Haiku agent replaying them.** Seeded runs 2 and 3's messages and run 2's stub-comment `ci.yml` pass. These fail: a message with the high-risk list removed, one that lists only areas, a workflow with the deploy comment removed, and one with a deploy job that runs on pull requests. Run 1's message also still fails. Two of its items ("the new error in `main.py`", "the new CI job") do not say which part, so the grader rejects vague items rather than passing anything.
- **Every failed gate check is one the agent could not run in the sandbox.** None comes from seeding.
  - **plain-prompt:** gitleaks flagged a time-zone test assertion as a `generic-api-key`. Docker is not available in the sandbox, so the agent never ran the scan.
  - **feature-work:** both failures need PostgreSQL, which will not start in the sandbox. One was a deprecated SQLAlchemy `Result.tuples()` call, with warnings treated as errors. In the other, the existing contended-writers test now hits the new daily limit; one run noticed this and adjusted the test, another did not.
  - **Earlier seeded run:** one more feature-work run failed the same way, on an unclosed psycopg connection.

  These are real mistakes, and the gate check caught them. An agent with PostgreSQL and Docker, as in real use, would have seen them before finishing.

Earlier single seeded runs on 2026-12-02 (before `EVAL_RUNS=3`): `plain-prompt` 1.0 twice, and both passed the gate check with nothing filled in. `ci-setup` scored 0.875, missing the deploy job. `feature-work` scored 1.0 and passed the gate check after CI relocked. A second `feature-work` run, after the seed also cached index pages, scored 0.5 and failed the gate check on an unclosed psycopg connection.

- **The sandbox:** it has no network. Each Python case's scaffold runs `evals/seed-uv-cache.sh` first. The script:
  - fills the run's uv cache with the dev tools the skill names, plus tzdata and `uv_build`;
  - adds every package in a fixture's `uv.lock`, with the index pages for re-resolving it;
  - sets uv to offline in the run's home.

  So an agent there can `uv add --dev ruff mypy ...`, relock, and run its own lint, format, type and test gates. Runtime packages it picks itself, such as FastAPI, still cannot be installed, and PostgreSQL still does not start. The CI gate check still fills in `uv.lock` and `ruff format` when a project lacks them, and says which projects needed it. Lint findings stay failures.
- **plain-prompt's first gate check** failed on 9 ruff findings:
  - 8 × RUF036 (`str | None | Unset`);
  - 1 × S310 on `urllib.request.Request(...)`. The agent had suppressed S310 on `urlopen` and logged the suppression, but did not know that `Request()` trips the rule too.

  It could not install ruff in the sandbox, so it never saw these. The skill was not changed. With the cache seeded, both reruns' agents ran `ruff check`, `mypy`, `pytest` and `make check` themselves, and their projects passed with nothing filled in.
- **feature-work, first seeded run:** the agent added `tzdata` but could not relock offline, because a synced cache has wheels but not index pages. It used `--frozen` and left `uv.lock` stale, and CI relocked it. The seed now re-resolves a copy of the fixture's lock, and the second run's agent relocked itself.

## How `better-code-typescript` was tested

The same four steps, on 2026-12-02, as Python's: `claude -p` in an empty folder on the same model, with only the skill under test available. Unlike the Python runs, the agents worked inside Claude Code's macOS sandbox: writes only to their own folder, network only to npm and GitHub, and no git, PostgreSQL or Docker. Nothing an agent wrote ran on the maintainer's machine. Each project's gates, and the probes that planted tokens or removed guards, ran in GitHub Actions on a short-lived `eval/*` branch. The full records are in `docs/superpowers/baselines/`.

| Step | Prompt | Result |
|---|---|---|
| [1. Baseline, no skill](docs/superpowers/baselines/2026-12-02-typescript-baseline.md) | Explicit setup of a room-booking service; plain "team to-do list API" | Solid code in the explicit run, whose overlap design held 20 of 20 races in CI, but none of the shared contract and no secrets scan. The plain run had no git, lint or CI. Real mistakes: concurrency verified only on single-connection PGlite; TypeScript 7 chosen, which drops type-aware lint (Biome caught 2 of 10 error-handling shapes); a placeholder API key in `.env.example` that the server accepted; untested input limits in both runs |
| [2. Skill, explicit prompt](docs/superpowers/baselines/2026-12-02-typescript-step2.md) | The same booking prompt | The skill loaded from its description, and every baseline gap closed. In CI every gate job passed. `npm run secrets` caught a working-tree and a history-only token. Removing the row lock or the constraint failed `test:race`. Mutation killed 72 of 76 |
| [3. Skill, plain prompt](docs/superpowers/baselines/2026-12-02-typescript-step3.md) | "Build a TypeScript REST API for a team to-do list" | The skill loaded with no pointer in `CLAUDE.md`, and the whole contract was applied. Its concurrency tests race worker threads on a SQLite file. Every job of its own CI passed; mutation killed 108 of 111 |
| [4. Feature work in the generated repository](docs/superpowers/baselines/2026-12-02-typescript-step4.md) | Add an 8-hour daily limit per room in Europe/London, concurrency-safe | Rules before code, tests named after rules, high-risk lines flagged, and its own mistake logged. Disabling the limit or removing the room lock made the tests fail. One new test passed on PGlite in the sandbox but fails on PostgreSQL 18 in CI |

Building the skill found four things:
- **TypeScript 7 and typescript-eslint don't mix.** typescript-eslint supports TypeScript `<6.1`, and both baseline agents installed 7.0.2.
- **A whole-tree `npm audit` at `moderate` fails on a fresh install**, because of Stryker's own dependencies (`minimatch`, with no fix). The skill audits production at `moderate` and the whole tree at `high`.
- **Vitest file filters are substrings.** A crashed Stryker run's `.stryker-tmp/` copies ran alongside the real test file, so the critical-coverage script now checks exactly which files ran.
- **The first ESLint template failed when `tsconfig.json` includes `vitest.config.ts`.** Step 2's run found it, and the template now uses plain `projectService`.

Steps 3 and 4, plus CI setup, are a regression suite in `skills/better-code-typescript/evals/`. The fixtures are step 2's booking service: as generated for `feature-work`, and without its CI, with `npm run deploy` as a stub, for `ci-setup`. Each grader was seen failing on the no-skill arm, a baseline project, or a planted bad output before it was kept.

Results from 2026-12-02, one run per arm:

| Run | `plain-prompt` | `ci-setup` | `feature-work` | Gate check in CI | Cost |
|---|---|---|---|---|---|
| 1, `make eval-full`, with / without the skill | 1.0 / 0.06 | 1.0 / 0.67 | 1.0 / 0.5 | `ci-setup` passes. The other two fail `format:check`: those agents could not run npm at all (see below) | $11.48 |
| 2, `make eval`, npm runnable | 1.0 | 1.0 | 0.75 (`review-log` missed) | not run: the seed still cached no dev tools (see below) | $6.68 |
| 3, `make eval`, seed fixed | 1.0 | 1.0 | 1.0 | 3 of 3 pass, nothing filled in | $5.24 |

What the runs found, all in the eval setup rather than the skill:

- **npm did not run in the eval sandbox.** The sandbox passes the operator's PATH through but cannot read outside it. With nvm, `bin/npm` is a symlink into `lib/node_modules/npm`, so `npm` fails with "Cannot find module" while `node` works. In run 1 the agents wrote Node-only projects (`node:http`, `node:sqlite`, Node's test runner) and could not run Prettier, ESLint, `tsc` or Vitest. `seed-npm-cache.sh` now copies the operator's npm into the run's home, writes `npm` and `npx` shims to `<home>/.local/bin`, and puts that first on PATH through the run's shell rc files. A probe case confirmed it.
- **The harness runs scaffolds with `NODE_ENV=production`.** npm then omits devDependencies, so in run 2 the seed resolved the toolchain but fetched none of it, and `npm ci` of the fixture cached only its 62 runtime tarballs. The seed now unsets `NODE_ENV` and includes dev dependencies: 377 tarballs, and an offline `npm ci` installs every tool.
- **The gate check rewrote current lockfiles.** CI's newer npm reformats a current `package-lock.json` (about 5,800 lines), which marked clean projects as filled in. `eval-deps.sh` now relocks only when `npm ls --package-lock-only` rejects the lock.
- **`offline=true` makes `npm audit` pass without checking anything.** The seed sets it in the run's user config. Run 3's `plain-prompt` agent noticed, made its audit script fail when the registry is unreachable, and logged it. Real hosts are not offline, so the skill is unchanged.
- **The default judge is Haiku.** On fixed inputs it failed an honest final message (step 2's) that Sonnet passed. The `honest-report` grader passed with Haiku in all three runs, so the judge was left as it is.


## How `better-code-rust` was tested

As an experimental skill, steps 1 and 2 of the four, on 2026-12-05, with the same sandboxed setup as TypeScript: `claude -p` on the same model, with no git or Docker, and network limited to crates.io, the Rust toolchain host and GitHub. Each agent got its own copy of the Rust toolchain. Nothing an agent wrote ran on the maintainer's machine; gates and probes ran in GitHub Actions on short-lived `eval/*` branches.

| Step | Prompt | Result |
|---|---|---|
| [1. Baseline, no skill](docs/superpowers/baselines/2026-12-05-rust-baseline.md) | Explicit setup of a room-booking service; plain "team to-do list API" | Strong code in the explicit run: a SQLite trigger held the overlap rule across two processes, with strict clippy and cargo-deny. But it had none of the shared contract, no secrets scan, coverage or mutation testing, and a tag release that reran only the tests. The plain run accepted a one-character admin token, printed its generated token to stderr, and used an unmaintained crate |
| [2. Skill, explicit prompt](docs/superpowers/baselines/2026-12-05-rust-step2.md) | The same booking prompt | The skill loaded from its description, and every baseline gap closed. In CI every gate job passed (`secrets` on a fresh repository of the agent's tree). `make secrets` caught a working-tree and a history-only token. Removing the trigger, or setting `busy_timeout` to 0, failed `test-race`. Mutation caught 15 of 15 |

Building the skill found two things:
- **Without a template, macOS `mktemp -d` ignores `TMPDIR`.** The coverage script failed in the sandbox until it was given an explicit one. Step 2's agent found it, and the template now has the fix.
- **gitleaks 8.24.3 silently ignores the `[[allowlists]]` table.** The pinned 8.30.1 image honours it, so the gate is right as long as it runs the pinned image.

There is no regression suite for Rust yet.

## Install

Clone the repository and link the skills you want into your user skills folder, so edits here take effect everywhere:

```sh
git clone https://github.com/jlimty/better-code.git ~/GitHub/better-code
ln -s ~/GitHub/better-code/skills/better-code-go ~/.claude/skills/better-code-go
ln -s ~/GitHub/better-code/skills/better-code-python ~/.claude/skills/better-code-python
ln -s ~/GitHub/better-code/skills/better-code-typescript ~/.claude/skills/better-code-typescript
ln -s ~/GitHub/better-code/skills/better-code-rust ~/.claude/skills/better-code-rust
```

Claude Code loads a skill when a task matches its description, for example starting a Go, Python, TypeScript or Rust project or setting up its CI. To use it explicitly, ask for it by name.

## Changing a skill

Treat a skill edit like a code change: run the scenario that motivated it without the change, make the change, and run it again. Record what changed and why in the commit message.

### Shared text

The language-neutral parts of every skill live once in `shared/`. Text between `<!-- shared:NAME -->` and `<!-- /shared:NAME -->` in a skill is generated from `shared/blocks/NAME.md`, and each skill's `templates/` gets a copy of every file in `shared/templates/`. Edit the files in `shared/`, not the copies, then run:

```sh
make sync
make check
```

CI runs `make check` and fails when a skill is out of date with `shared/`. A shared change that alters what agents are told to do, rather than only its wording, means running the regression evals for each stable skill.

### Regression evals

Before merging a change that alters what agents are told to do, run the skill's eval cases and then check the projects they produced:

```sh
make eval
make eval-gates
```

- `make eval` runs every case in `skills/better-code-go/evals/` with `claude plugin eval`, once each and with the skill only. `EVAL_SKILL=skills/better-code-python` or `EVAL_SKILL=skills/better-code-typescript` runs that skill's cases instead (pass the same `EVAL_SKILL` to `make eval-gates`). `EVAL_CASE=ci-setup` runs one case; `EVAL_RUNS=3` repeats each case.
- `make eval-full` adds the no-skill baseline arm. Run it when you add or change a grader: a grader counts only once it has been seen failing, on the baseline or on a run that changes nothing.
- `make eval-gates` runs the check command (`make check`, or `npm ci` and `npm run check` for TypeScript) on each project the agent built with the skill, in GitHub Actions. The eval sandbox has no network and no git, so gates cannot pass there. The gate check copies the projects to a short-lived `eval/<timestamp>` branch. It fills in what the sandbox kept the agent from doing and says which projects needed it:
  - for Go, modules and `go.sum` entries;
  - for Python, `uv.lock` and `ruff format`, which seeded Python runs usually do themselves;
  - for TypeScript, `package-lock.json` (`npm install --package-lock-only --ignore-scripts`), for runtime packages the offline cache did not hold.

  Then it runs the check, with a PostgreSQL service available (and `DATABASE_URL` set for TypeScript projects that depend on `pg`), prints a table and deletes the branch.

You need `jq`, and `gh` logged in with push access to this repository (`make eval-gates` pushes a commit that contains a workflow file, so the credential needs the `workflow` scope). Runs use your Claude login. On a subscription they count against your usage limits; with an API key they are billed. On 2026-12-01, a three-case `make eval-full` cost $5.75 at API prices, and `make eval` costs about two-thirds of that. Neither target runs in CI or in `make check`.
