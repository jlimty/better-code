# better-code

Agent skills for projects whose code is written by AI coding agents and reviewed by a human.

Agents already write idiomatic code and set up a reasonable repository. Each skill adds only what they leave out by default: the controls that make their work safe to review.

The skills follow the open [Agent Skills](https://agentskills.io) format (`SKILL.md` with `name` and `description`), so the same folder works in Claude Code, Codex and other agents that read skills. Nothing in a skill names one agent's tools. Each skill is meant to sit beside whatever else you use (planning, test-first, review skills, the repository's own `AGENTS.md`): it sets up controls in a repository, and stays out of routine feature work and bug fixes.

## Skills

| Skill | For | Claude Code | Codex | Copilot | Gemini CLI | Antigravity |
|---|---|---|---|---|---|---|
| [`better-code-go`](skills/better-code-go/SKILL.md) | Go services and tools | Graded | Untested | Untested | Untested | Untested |
| [`better-code-python`](skills/better-code-python/SKILL.md) | Python services and tools (uv, ruff, mypy, pytest) | Graded | Untested | Untested | Untested | Untested |
| [`better-code-typescript`](skills/better-code-typescript/SKILL.md) | TypeScript and Node.js services (npm, ESLint with typescript-eslint, Vitest) | Graded | Untested | Untested | Untested | Untested |
| [`better-code-rust`](skills/better-code-rust/SKILL.md) | Rust services and tools (cargo, clippy, cargo-deny) | Experimental | Untested | Untested | Untested | Untested |
| [`better-code-java`](skills/better-code-java/SKILL.md) | Java services with Maven (Error Prone, PMD, JaCoCo, PIT, OSV-Scanner) | Experimental | Untested | Untested | Untested | Untested |

Each agent column shows how far the skill has been tested in that agent. **Untested** means it uses the shared Agent Skills format and should load there, but nobody has run it yet. Copilot covers both Copilot CLI and VS Code.

C# will follow as an experimental skill.

An **experimental** skill was built from a no-skill baseline and checked by an agent, not by a maintainer fluent in the language. It tells the user so when it is applied. It becomes **graded** once a fluent reviewer runs all four test steps (see "How a skill is tested") and its regression evals, scored by graders, are in place.

## What every skill adds

Each skill has the same four-part contract, in its own language:

- **`AGENTS.md` sections**: spec rule IDs, tests written from rules and named after them, gates shown failing before they are trusted, a list of high-risk changes for line-by-line human review, an AI review log, ADRs, and language rules that lint cannot check. A new repository also gets a `CLAUDE.md` that is only `@AGENTS.md`; an existing `CLAUDE.md` keeps its content and gains that line.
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

- `make eval` copies the skill and its cases into `.eval-stage/` (the eval tool wants the cases below the skill) and runs the Go cases with `claude plugin eval`, once each and with the skill only. Set `EVAL_SKILL=skills/better-code-python` (or another skill) for that skill's cases, and pass the same value to `make eval-gates`. `EVAL_CASE=ci-setup` runs one case; `EVAL_RUNS=3` repeats each case.
- `make eval-full` adds the no-skill baseline arm. Run it when you add or change a grader: a grader counts only once it has been seen failing, on the baseline or on a planted bad output.
- `make eval-gates` runs the check command on each project the agent built with the skill, in GitHub Actions with a PostgreSQL service. The eval sandbox has no network and no git, so gates cannot pass there. It copies the projects to a short-lived `eval/<timestamp>` branch, fills in what the sandbox kept the agent from doing (lockfiles, formatting) and says which projects needed it, then prints a table and deletes the branch.

The eval sandbox is offline. Each Python and TypeScript case seeds a package cache first (`evals/better-code-python/seed-uv-cache.sh`, `evals/better-code-typescript/seed-npm-cache.sh`) so the agent can install the dev tools the skill names and run its own gates. A gate failure that the agent could not have seen in the sandbox (for example one that needs Docker or PostgreSQL) is still a real finding.

You need `jq`, and `gh` logged in with push access to this repository and the `workflow` scope (`make eval-gates` pushes a workflow file). Runs use your Claude login. Neither target runs in CI or in `make check`.

The evals run in Claude Code only. On another agent, check a change by hand: install the skill, give the agent a case's prompt in a copy of its fixture, and compare the result with the case's graders.
