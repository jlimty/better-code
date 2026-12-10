# better-code

Agent skills for projects whose code is written by AI coding agents and reviewed by a human.

Agents already write idiomatic code and set up a reasonable repository. Each skill adds only what they leave out by default: the controls that make their work safe to review.

The skills follow the open [Agent Skills](https://agentskills.io) format (`SKILL.md` with `name` and `description`), so the same folder works in Claude Code, Codex and other agents that read skills. Nothing in a skill names one agent's tools. Each skill is meant to sit beside whatever else you use (planning, test-first, review skills, the repository's own `AGENTS.md`): it sets up controls in a repository, and stays out of routine feature work and bug fixes.

## Skills

- ✅ **Graded**: passed all four test steps and has regression evals, in this agent.
- 🧪 **Experimental**: passed the first two test steps, checked by an agent rather than a reviewer fluent in the language.
- ⚠️ **Tested, falls short**: tested in this agent, but it does not yet apply the whole contract ("Models tested" below the table says which steps ran and what fell short).
- ❓ **Untested**: should load (it uses the shared Agent Skills format), but nobody has run it in this agent yet.

| Skill | For | Claude Code | Codex | Copilot | Antigravity | DeepSeek Harness | Muse Code |
|---|---|:-:|:-:|:-:|:-:|:-:|:-:|
| [`better-code-go`](skills/better-code-go/SKILL.md) | Go services and tools | ✅ | ✅ | ✅ | ✅ | ✅ | ⚠️ |
| [`better-code-python`](skills/better-code-python/SKILL.md) | Python services and tools (uv, ruff, mypy, pytest) | ✅ | ✅ | ✅ | ✅ | ✅ | ⚠️ |
| [`better-code-typescript`](skills/better-code-typescript/SKILL.md) | TypeScript and Node.js services (npm, ESLint with typescript-eslint, Vitest) | ✅ | ✅ | ✅ | ✅ | ✅ | ✅ |
| [`better-code-rust`](skills/better-code-rust/SKILL.md) | Rust services and tools (cargo, clippy, cargo-deny) | 🧪 | ❓ | ❓ | ❓ | ❓ | ❓ |
| [`better-code-java`](skills/better-code-java/SKILL.md) | Java services with Maven (Error Prone, PMD, JaCoCo, PIT, OSV-Scanner) | 🧪 | ❓ | ❓ | ❓ | ❓ | ❓ |

**Models tested** for the ✅ and ⚠️ results above:

- **Claude Code:** Opus 5.5 at medium effort passes. Sonnet 5.5 at medium effort falls short (regression cases only). In Python and TypeScript it passed 8 of 9 runs each (three per case): one Python final report overstated what it had verified, and one TypeScript feature-work run fell short on the review log, each failed by all three judges. In Go it finished the new project in only 1 of 4 runs: in the other three it stopped when the sandbox blocked Go module downloads, before writing the Makefile or `AGENTS.md`; Opus works around the block. Sonnet 5.5 at high effort does better (regression cases only, three runs per case): it passed every run in Go and Python. In TypeScript it missed one feature-work run, whose high-risk list had an item naming no file or code. Its TypeScript new-project runs passed 3 of 3 on a laptop; in a cloud container where Bash could not write to the workspace, three of six stopped and asked for the sandbox to be fixed.
- **Codex:** `gpt-6.2-sol` at medium effort passes. `gpt-6.1-terra` at high effort fell short: it set up the gates but skipped proving several of them, and named high-risk areas without a line or function.
- **Copilot:** `deepseek-flash` at high effort, through Copilot's bring-your-own-key mode, passes. All four steps ran in each language. Without the skill, both step 1 runs per language built the booking API with almost none of the contract; with it, both step 2 runs closed every gap and passed their check command in CI. Every regression case passed its graders and its check command in CI.
  - `auto`, which picked `mai-code-2-flash` for every run, falls short (regression cases only). In both of its rounds the Go `AGENTS.md` cut the handoff rule to one line, without saying what each part must hold; the TypeScript feature-work high-risk list named areas without a file; and one TypeScript project failed its own check command, which the agent had not run as written.
- **Antigravity:** `gemini-4-neon-high` passes.
- **DeepSeek Harness:** `deepseek-flash` at high effort passes.
- **Muse Code:** `muse-wonder-1.0` at medium effort passes in TypeScript and falls short in Go and Python. Every run that starts from a repository passed, in all three languages (10 runs).
  - TypeScript: all four steps ran. Without the skill, both step 1 runs built the booking API with none of the contract; with it, both step 2 runs closed every gap and passed their check command in CI. On the plain prompt the new project passed 3 of 4 runs; the miss was a final report that called `typecheck` passing without saying what showed it.
  - Go and Python: only the regression cases ran (steps 3 and 4, plus CI setup), so steps 1 and 2 are still to do. On the plain prompt it often builds the project without the skill: the new project passed 4 of 8 runs in Go and 1 of 4 in Python, and 6 of the 7 misses never opened the skill or read only the top of `SKILL.md`. Asking for the skill by name fixes that: with "Use the better-code-python skill." added to the prompt, the Python new project passed 3 of 4 runs, the miss a final report that said `make check` passed and that it stopped at the secrets gate.
  - `muse-ember-1.1` and `muse-spark-1.3` at medium effort fall further short (Go only). On the new project ember passed 1 of 4 runs and spark none: spark read the skill twice and built a plain project anyway, offering the gates as an extra.

A result holds for that model only. A new default model is a reason to rerun.

**Notes**

- **Codex:** its sandbox blocks local ports, so tests that bind one cannot run there. They still run in CI. Python was tested with the sandbox's network access on, so the agent could install its own packages.
- **Antigravity:** the `agy` command line ends a run when a command needs to leave its sandbox, as a database test does, so Python's step 2 and feature work were run in the Antigravity app, with a person approving each command.
- **Muse Code:** its sandbox blocks local ports, like Codex's, and PostgreSQL, so tests that need either run only in CI. With the current skills, the only gate failures in CI were tests the agents had named as not run: a Python concurrency test against PostgreSQL, and a TypeScript coverage bar. Its default network mode reaches package registries, so unlike the Claude runs the agent can download dependencies. It reads a project's `.agents/skills/` only once the workspace is trusted.
- **Copilot:** covers both Copilot CLI and VS Code. It was tested with Copilot CLI on Copilot Free, where `auto` is the only GitHub-hosted model. `deepseek-flash` ran through Copilot's bring-your-own-key mode against DeepSeek's API; Copilot sends no effort setting for it, so DeepSeek's default (high) applies. Copilot CLI has no sandbox of its own, so later rounds were wrapped in macOS `sandbox-exec`, with writes kept to the run's folder and the network on. The sandbox did not change the `auto` results.
- **Experimental skills:** an experimental skill tells the user so when it is applied. It becomes graded once a reviewer fluent in the language runs all four test steps (see "How a skill is tested").
- **Coming next:** C#, as an experimental skill.

## What every skill adds

Each skill has the same four-part contract, in its own language:

- **Rules in `AGENTS.md`**, the file most agents read for project instructions. Each rule makes the agent produce something you can check:

  | The agent must | What it produces | Where you see it |
  |---|---|---|
  | Give each behaviour rule an ID (`BOOK-1`) and write a test named after it | A spec of numbered rules, and tests carrying those IDs | `docs/spec.md` and the test files; the `rules` gate fails if a rule has no test |
  | Show a new gate failing on a deliberate mistake before trusting it | A record of what it broke, what it ran and what failed | The agent's final report (nothing is kept in the repo) |
  | Flag high-risk code (money, time, concurrency, SQL, auth, CI and deploy settings, new dependencies) | A list of files and line ranges for you to read line by line | The `High-risk:` part of the handoff note |
  | End every change with a handoff note | A two-part note: `High-risk:` and `Review log:` | The agent's final message, and the pull request description when there is one |
  | Log its own mistakes | One row per mistake: what went wrong, what caught it, the fix and the guardrail | `docs/ai-review-log.md` |
  | Record decisions whose reasoning must last | One file per decision: context, decision, consequences | `docs/adr/NNNN-title.md` |
  | Follow the language rules that lint cannot check | Code that follows them | Your review; the rules are listed in `AGENTS.md` |

  Claude Code reads `CLAUDE.md` instead of `AGENTS.md`, so a new repository also gets a `CLAUDE.md` containing only `@AGENTS.md`, which loads the same rules. An existing `CLAUDE.md` keeps its content and gains that line.
- **Gates in one check command** (`make check`, or `npm run check` for TypeScript): every spec rule has a test named after it, secrets scanning over git history and the working tree, critical-module coverage measured from each module's own tests, lint rules against discarded errors, a supply-chain check, and concurrency tests run repeatedly (or under Go's race detector) where the project has a concurrency rule. Mutation testing runs as a report, and a run that tested no mutants fails.
- **CI/CD**: one job per gate, named required checks, report-only jobs that never block, deploys gated on every required check, and pinned tools with Dependabot keeping them current.
- **Templates**: the scripts the gates need, the AI review log and an ADR.

Each skill's `SKILL.md` and `references/` give the language specifics.

## Install

Clone the repository once, then link each skill you want into the skills folder your agent reads. A link means edits here take effect everywhere. Copying the folder works too.

```sh
git clone https://github.com/jlimty/better-code.git ~/GitHub/better-code
```

| Agent | Personal skills folder | Project skills folder |
|---|---|---|
| Claude Code | `~/.claude/skills/` | `.claude/skills/` |
| Codex | `~/.agents/skills/` | `.agents/skills/` |
| GitHub Copilot CLI | `~/.copilot/skills/` or `~/.agents/skills/` | `.github/skills/`, `.claude/skills/` or `.agents/skills/` |
| VS Code (Copilot) | `~/.copilot/skills/` | `.github/skills/` |
| Gemini CLI | `~/.gemini/skills/` or `~/.agents/skills/` | `.gemini/skills/` or `.agents/skills/` |
| Antigravity | `~/.gemini/config/skills/` | `.agents/skills/` |
| DeepSeek Harness | `~/.dsh/skills/` or `~/.agents/skills/` | `.dsh/skills/` or `.agents/skills/` |
| Muse Code | `~/.agents/skills/` (it also reads `~/.claude/skills/` and `~/.codex/skills/`) | `.agents/skills/`, once the workspace is trusted |

`.agents/skills/` in a project is read by every tool above except Claude Code and VS Code, so one project folder plus a `.claude/skills/` link covers most teams. These paths come from each tool's documentation in December 2026; for a tool not listed (Cursor, for one), check its documentation for the folder it reads.

```sh
mkdir -p ~/.claude/skills ~/.agents/skills
ln -s ~/GitHub/better-code/skills/better-code-go ~/.claude/skills/better-code-go
ln -s ~/GitHub/better-code/skills/better-code-go ~/.agents/skills/better-code-go
```

Do the same for any other skill in `skills/`. A skill folder holds only `SKILL.md`, `references/` and `templates/`; the eval cases are kept outside it.

An agent loads a skill when the task matches its description: starting a project in that language, or being asked to set up its gates, CI or `AGENTS.md`. To use one explicitly, ask for it by name: `/better-code-go` in Claude Code, Copilot and Antigravity, `$better-code-go` in Codex. For a tool that reads `AGENTS.md` but not skills, point it at the file: "read `~/GitHub/better-code/skills/better-code-go/SKILL.md` and apply it".

## Repository layout

```
skills/better-code-<lang>/
  SKILL.md          the contract and the verify steps
  references/       language and CI/CD detail
  templates/        files agents copy into a project
evals/better-code-<lang>/
                    regression cases and fixtures (graded skills)
shared/
  blocks/           language-neutral text synced into every skill's SKILL.md and references/
  templates/        files copied into every skill's templates/
scripts/            the sync script, the eval scripts and their tests
```

## How a skill is tested

A skill is built test-first, in four steps.

1. **Baseline, no skill.** Fresh agents in empty folders set up a repository and write a small service: an explicit "set up a repository and write a room-booking API with no overlapping bookings" prompt, and a plain "build a to-do list API" prompt. The gaps and mistakes in their output decide what the skill contains.
2. **Skill, explicit prompt.** The same booking prompt with the skill available. Every gap from step 1 must close and the check command must pass.
3. **Skill, plain prompt.** The skill loads from its description alone, with no pointer in `CLAUDE.md`.
4. **Feature work in the generated repository.** A later agent writes rules before code, names tests after rules, flags high-risk lines and logs its own mistakes. Removing a guard makes a test fail.

Experimental skills run steps 1 and 2. Agents run with `claude -p` in Claude Code's sandbox, so nothing they write runs on the maintainer's machine; their gates and the probes (planted tokens, removed locks, mutants) run in GitHub Actions on a short-lived `eval/*` branch.

## Changing a skill

Treat a skill edit like a code change: run the scenario that motivated it without the change, make the change, and run it again. Record what changed and why in the commit message.

### Shared text

The language-neutral parts of every skill live once in `shared/`. Text between `<!-- shared:NAME -->` and `<!-- /shared:NAME -->` in a skill is generated from `shared/blocks/NAME.md`, and each skill's `templates/` gets a copy of every file in `shared/templates/`. Edit the files in `shared/`, not the copies, then run:

```sh
make sync
make check
```

CI runs `make check` and fails when a skill is out of date with `shared/`. A shared change that alters what agents are told to do, rather than only its wording, means running the regression evals for each graded skill.

### Regression evals

Graded skills have eval cases in `evals/<skill>/`, outside the skill folder so an installed skill carries none of them: `plain-prompt`, `ci-setup` and `feature-work` (steps 3 and 4, plus CI setup). Before merging a change that alters what agents are told to do, run them and then check the projects they produced:

```sh
make eval
make eval-gates
```

- `make eval` copies the skill and its cases into `.eval-stage/` (the eval tool wants the cases below the skill) and runs the Go cases with `claude plugin eval`, once each and with the skill only. Set `EVAL_SKILL=skills/better-code-python` (or another skill) for that skill's cases, and pass the same value to `make eval-gates`. `EVAL_CASE=ci-setup` runs one case; `EVAL_RUNS=3` repeats each case. Runs use Opus 5.5 (`EVAL_MODEL`) at medium effort (`EVAL_EFFORT`), whatever your own Claude Code default is.
- `make eval-full` adds the no-skill baseline arm. Run it when you add or change a grader: a grader counts only once it has been seen failing, on the baseline or on a planted bad output.
- `make eval-gates` runs the check command on each project the agent built with the skill, in GitHub Actions with a PostgreSQL service. The eval sandbox has no network and no git, so gates cannot pass there. It copies the projects to a short-lived `eval/<timestamp>` branch, fills in what the sandbox kept the agent from doing (lockfiles, formatting, Go tool pins through the project's own bootstrap script or `go get -tool` Makefile target) and says which projects needed it, then prints a table and deletes the branch.

The eval sandbox is offline. Each Python and TypeScript case seeds a package cache first (`evals/better-code-python/seed-uv-cache.sh`, `evals/better-code-typescript/seed-npm-cache.sh`) so the agent can install the dev tools the skill names and run its own gates. A gate failure that the agent could not have seen in the sandbox (for example one that needs Docker or PostgreSQL) is still a real finding.

Each run's sandbox home is a directory the eval tool keeps in your temp folder, and the agent can use no cache outside it, so every Go run builds its own Go build and module caches (a few hundred MB) and every Python or TypeScript run gets its own seeded uv or npm cache. Once a run is graded these are dead weight, as are the run's temp folder and the dependencies the agent installed in its workspace (`node_modules`, `.venv`), which the CI gate check installs again: `make eval` and `make eval-full` delete them all when they finish (`scripts/eval-clean.sh`), keeping the rest of each workspace, its trace and config for `make eval-gates`. `make eval-clean RESULT=<path>` does the same for an older result.

You need `jq`, and `gh` logged in with push access to this repository and the `workflow` scope (`make eval-gates` pushes a workflow file). Runs use your Claude login. None of these targets runs in CI or in `make check`.

The same cases run in Muse Code:

```sh
make eval-muse
make eval-gates-muse
```

- `make eval-muse` runs each case with `muse exec` (`scripts/muse-eval.sh`) and grades it with `scripts/muse-grade.py`: the same graders, with three Haiku votes for each judged one. Runs use `muse-wonder-1.0` (`MUSE_MODEL`) at medium effort (`MUSE_EFFORT`); `EVAL_SKILL`, `EVAL_CASE` and `EVAL_RUNS` work as for `make eval`. The skill goes in each workspace's `.agents/skills/`, and your own skills and rules from `~/.claude` and `~/.codex` are left out. A skill counts as loaded when Muse reads it with its `read_skill` tool or opens `SKILL.md` itself. Results go to `evals/<skill>/results/muse-latest/`. You need a Muse login (`muse login`, or a key stored with `muse auth set --api-key-stdin`).
- Muse's sandbox stays on, but its default network mode reaches package registries, so the agent can download dependencies and the cases skip their cache-seeding step. Its sandbox blocks listening ports, like Codex's.
- Muse runs with your own home, so its Go, npm and uv caches are your usual ones, shared by every run, and `muse-eval.sh` deletes installed dependencies (`node_modules`, `.venv`) from each workspace once it is graded.
- `make eval-gates-muse` is `make eval-gates` for those projects.

On another agent, check a change by hand: install the skill, give the agent a case's prompt in a copy of its fixture, and compare the result with the case's graders.

A harness script for such runs should keep disk use flat across runs:

- Point `GOCACHE`, `GOMODCACHE`, `npm_config_cache` and `UV_CACHE_DIR` at one cache folder shared by every run, not one per run. Where the agent's sandbox can only reach the run's own folder, delete those caches when the run is graded instead.
- Put per-run home folders under a folder whose name ends in `.noindex` (for example `runs.noindex/`). Some agents copy themselves into the run's home (Copilot CLI puts a copy of its package, app bundle included, in `Library/Caches/copilot`); in an indexed folder Spotlight finds every copy, and Launchpad shows one icon per run.
- Once grading is done, delete each run's `home/Library/Caches`, Go caches and installed dependencies, and keep the workspace, trace, prompt and report.

