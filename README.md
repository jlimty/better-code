# better-code

Agent skills for projects whose code is written by AI coding agents and reviewed by a human.

Each skill adds only what an agent leaves out by default. Agents already write idiomatic code and set up a reasonable repository; what they skip are the controls that make their work safe to review: tests tied to spec rules, gates proven to fail, a log of AI mistakes with the guardrail each one led to, and CI that separates blocking checks from reports.

## Skills

| Skill | For | Status |
|---|---|---|
| [`better-code-go`](skills/better-code-go/SKILL.md) | Go services and tools: repository setup, quality gates, CI/CD and `AGENTS.md` | stable |
| [`better-code-python`](skills/better-code-python/SKILL.md) | Python services and tools (uv, ruff, mypy, pytest): repository setup, quality gates, CI/CD and `AGENTS.md` | stable |

TypeScript is next, as a stable skill reviewed by a maintainer fluent in it. Rust, Java/Kotlin and C# will follow as experimental skills until someone fluent reviews them.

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

## Install

Clone the repository and link the skills you want into your user skills folder, so edits here take effect everywhere:

```sh
git clone https://github.com/jlimty/better-code.git ~/GitHub/better-code
ln -s ~/GitHub/better-code/skills/better-code-go ~/.claude/skills/better-code-go
ln -s ~/GitHub/better-code/skills/better-code-python ~/.claude/skills/better-code-python
```

Claude Code loads a skill when a task matches its description, for example starting a Go or Python project or setting up its CI. To use it explicitly, ask for it by name.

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

- `make eval` runs every case in `skills/better-code-go/evals/` with `claude plugin eval`, once each and with the skill only. `EVAL_SKILL=skills/better-code-python` runs the Python cases instead (pass the same `EVAL_SKILL` to `make eval-gates`). `EVAL_CASE=ci-setup` runs one case; `EVAL_RUNS=3` repeats each case.
- `make eval-full` adds the no-skill baseline arm. Run it when you add or change a grader: a grader counts only once it has been seen failing, on the baseline or on a run that changes nothing.
- `make eval-gates` runs `make check` on each project the agent built with the skill, in GitHub Actions. The eval sandbox has no network and no git, so gates cannot pass there. The gate check copies the projects to a short-lived `eval/<timestamp>` branch. It fills in what the sandbox kept the agent from doing (Go modules and `go.sum` entries; for Python, `uv.lock` and `ruff format`, which seeded Python runs usually do themselves) and says which projects needed it. Then it runs `make check`, with a PostgreSQL service available, prints a table and deletes the branch.

You need `jq`, and `gh` logged in with push access to this repository (`make eval-gates` pushes a commit that contains a workflow file, so the credential needs the `workflow` scope). Runs use your Claude login. On a subscription they count against your usage limits; with an API key they are billed. On 2026-12-01, a three-case `make eval-full` cost $5.75 at API prices, and `make eval` costs about two-thirds of that. Neither target runs in CI or in `make check`.
