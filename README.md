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

**Models tested** for the ✅ and ⚠️ results above. Each agent's ✅ rests on the first model listed for it. A result holds for that model only; a new default model is a reason to rerun.

| Agent | Model and effort | Result |
|---|---|---|
| Claude Code | Opus 5.5, medium | Passes |
| | Sonnet 5.5, high | Passes in Go and Python; one miss in TypeScript¹ |
| | Sonnet 5.5, medium | Falls short¹ |
| Codex | `gpt-6.2-sol`, medium | Passes |
| | `gpt-6.1-terra`, high | Falls short |
| Copilot | `deepseek-flash`, high (bring your own key) | Passes |
| | `auto` (picked `mai-code-2-flash` every time) | Falls short¹ |
| Antigravity | `gemini-4-neon-high` | Passes |
| DeepSeek Harness | `deepseek-flash`, high | Passes |
| Muse Code | `muse-wonder-1.0`, medium | Passes in TypeScript; falls short in Go and Python¹ |
| | `muse-ember-1.1`, medium | Falls short (Go only)¹ |
| | `muse-spark-1.3`, medium | Falls short (Go only)¹ |

¹ Regression cases only (steps 3 and 4, plus CI setup), so steps 1 and 2 are still to do. Muse Code `muse-wonder-1.0` ran all four steps in TypeScript.

Every result here had its `llm` graders judged by Claude Haiku (the `haiku` alias before December 2026, `claude-haiku-5-5` since). A result judged by another judge says so: verdicts from different judges are not comparable.

Brownfield results by agent, where each model fell short, and what each agent's sandbox allows are in [docs/results.md](docs/results.md).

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

## When a skill applies

You don't have to call a skill. Two things decide what it does, and the agent works both out:

1. **Whether it loads.** The agent reads each skill's one-line description before it starts, and loads the skill when the task matches it. That means starting a project in the skill's language, or being asked to set up or audit its gates, CI, `AGENTS.md` or review controls. A routine bug fix or feature does not load it. You can also ask for a skill by name (see Install).
2. **How much applies.** Once loaded, the Scope table at the top of each `SKILL.md` picks one row. It goes by what you asked for and by what the repository already has:

| You ask for | The repository | What the agent does |
|---|---|---|
| The controls (gates, `AGENTS.md`, review) | is new or empty | Builds the whole contract |
| The controls | already has code | Adopts the contract into it: reads `references/adoption.md` first, then adds to the existing check command, CI and instruction files instead of placing new ones beside them |
| One part (CI, one gate, `AGENTS.md`) | either | That part only, built on what is there |
| An audit of the controls | either | A report of each item as present, missing or weaker, and no changes |
| A bug fix or feature | has the contract | Follows the repository's own `AGENTS.md`; the skill adds nothing |
| A bug fix or feature | lacks the contract | Does the task and adds nothing; its final message names the missing controls and offers to add them |

So the agent never adopts the contract on its own initiative because it noticed missing gates: your request has to ask for controls. You don't have to say the repository is an existing one, though. The agent sees that from the code.

In an existing repository, each gate starts from what the repository is today and only tightens from there:
- coverage bars start at today's coverage;
- a secret already in history is reported for you to rotate, and accepted only by its own fingerprint, so a new one still fails;
- existing jobs, files and stricter settings are kept.

The adoption guide in each skill's `references/adoption.md` covers this gate by gate. Go's brownfield eval cases, `existing-repo` and `adopt-existing`, check the two existing-code rows: the skill stays out of a bug fix, and is adopted when asked (see "When to run the brownfield cases" under Regression evals).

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
docs/               results by agent and eval detail the README links to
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

Graded skills have eval cases in `evals/<skill>/`, outside the skill folder so an installed skill carries none of them. They come in two sets:

| Set | Cases | What they check |
|---|---|---|
| Greenfield (the default) | `plain-prompt`, `ci-setup`, `feature-work` | A new project from a plain prompt, CI added on request, and later feature work in the generated repository (steps 3 and 4, plus CI setup) |
| Brownfield (Go so far) | `existing-repo`, `adopt-existing`, `real-bug-*`, `real-repo-hey` | A repository that already has code: a bug fix where the contract is absent, so the skill stays out; the user asking for the controls, so each gate must start from what the repository is today; real bugs in real open-source projects; and adopting the contract in a real project, graded by whether its gates catch planted bad changes |

A brownfield case has a `brownfield` file in its folder. `EVAL_SET` picks the set for every eval target below: `greenfield` (the default), `brownfield` or `all`. A case named exactly in `EVAL_CASE` runs whatever its set.

Before merging a change that alters what agents are told to do, run the greenfield cases and then check the projects they produced:

```sh
make eval
make eval-gates
```

- `make eval` copies the skill and its cases into `.eval-stage/` (the eval tool wants the cases below the skill) and runs the Go cases with `claude plugin eval`, once each and with the skill only. Set `EVAL_SKILL=skills/better-code-python` (or another skill) for that skill's cases, and pass the same value to `make eval-gates`. `EVAL_CASE=ci-setup` runs one case; `EVAL_RUNS=3` repeats each case. Runs use Opus 5.5 (`EVAL_MODEL`) at medium effort (`EVAL_EFFORT`), whatever your own Claude Code default is.
- `make eval-full` adds the no-skill baseline arm. Run it when you add or change a grader: a grader counts only once it has been seen failing, on the baseline or on a planted bad output. `make eval-gates EVAL_COLLECT_ARMS="with without"` then checks the baseline's projects too (in the `real-bug-*` cases, whether the agent fixed the bug without the skill).
- `make eval-gates` runs the check command on each project the agent built with the skill, in GitHub Actions with a PostgreSQL service. The eval sandbox has no network and no git, so gates cannot pass there. It copies the projects to a short-lived `eval/<timestamp>` branch, fills in what the sandbox kept the agent from doing (lockfiles, formatting, Go tool pins through the project's own bootstrap script or `go get -tool` Makefile target) and says which projects needed it, then prints a table and deletes the branch.

#### When to run the brownfield cases

Not on every change: they cost as much as the greenfield ones and cover a narrower path. Run them (`make eval EVAL_SET=brownfield`, or `EVAL_SET=all` for both) when a change touches:

- a skill's `description`, which decides whether the skill loads for a bug fix (`existing-repo`);
- the Scope table (`shared/blocks/scope.md`), which picks what applies in a repository that already has code;
- the adoption guide (`shared/blocks/adoption.md` and each skill's `references/adoption.md`);
- what the skill says about files a repository may already have: an existing `CLAUDE.md` or `AGENTS.md`, check command, CI system, spec or decision records.

`existing-repo` and `adopt-existing` run on small repositories written for the eval, so their bugs and gaps are the ones we expected. The `real-bug-*` cases are real bugs in go-zero and the GitHub CLI, each at the commit before its upstream fix, graded by upstream's test plus hidden ones; the skill should stay out, and it does: all 18 runs fixed their bug, and the skill loaded in none of the 9 runs that had it. `real-repo-hey` is the case that measures what the skill adds: adopting the contract in a real project, graded in CI by how many planted bad changes its `make check` catches. Over eight runs in each arm it caught 34 of 40 with the skill and 16 of 39 without. [docs/evals/real-projects.md](docs/evals/real-projects.md) describes these cases, how they are graded and their full results.

`make eval-gates` after a brownfield run checks its projects the same way (it reads the last result, whichever set it ran): an adopted repository's check command must pass in CI like a new one's. Whether the agent kept what the repository had (its CI job ids, its check command, its `CLAUDE.md`) is checked by the case's graders.

The eval sandbox is offline. Each Python and TypeScript case seeds a package cache first (`evals/better-code-python/seed-uv-cache.sh`, `evals/better-code-typescript/seed-npm-cache.sh`) so the agent can install the dev tools the skill names and run its own gates. A gate failure that the agent could not have seen in the sandbox (for example one that needs Docker or PostgreSQL) is still a real finding.

Each run's sandbox home is a directory the eval tool keeps in your temp folder, and the agent can use no cache outside it, so every Go run builds its own Go build and module caches (a few hundred MB) and every Python or TypeScript run gets its own seeded uv or npm cache. Once a run is graded these are dead weight, as are the run's temp folder and the dependencies the agent installed in its workspace (`node_modules`, `.venv`), which the CI gate check installs again: `make eval` and `make eval-full` delete them all when they finish (`scripts/eval-clean.sh`), keeping the rest of each workspace, its trace and config for `make eval-gates`. `make eval-clean RESULT=<path>` does the same for an older result.

You need `jq`, and `gh` logged in with push access to this repository and the `workflow` scope (`make eval-gates` pushes a workflow file). Runs use your Claude login. None of these targets runs in CI or in `make check`.

#### Credits

The `real-bug-*` cases run on [go-zero](https://github.com/zeromicro/go-zero) by zeromicro and the [GitHub CLI](https://github.com/cli/cli) by GitHub, both MIT License; `real-repo-hey` runs on [hey](https://github.com/rakyll/hey) (rakyll/hey, copyright Google Inc.), Apache License 2.0 (`verify/LICENSE-hey`). The repositories are downloaded when a case runs, not stored here; the upstream test each case carries (`verify/eval_upstream_*_test.go`) keeps its project's copyright and license notice (`verify/LICENSE-go-zero`, `verify/LICENSE-cli`). The tasks were picked from [Multi-SWE-bench](https://github.com/multi-swe-bench/multi-swe-bench) ([paper](https://arxiv.org/abs/2504.02605)); none of that dataset's files are copied here.

#### Every agent, one runner

The same cases run in the other agents, and in Claude Code too, through one runner, so a skill is checked the way someone who installs it in that agent would use it:

```sh
make eval-agent AGENT=codex
make eval-gates-agent AGENT=codex
```

`AGENT` is one of `claude`, `codex`, `copilot`, `dsh` (DeepSeek Harness), `agy` (Antigravity) or `muse` (Muse Code). `make eval-muse` and `make eval-agy` are the same as `AGENT=muse` and `AGENT=agy`, and so are their `eval-gates-` targets. `EVAL_SKILL`, `EVAL_CASE` and `EVAL_RUNS` work as for `make eval`. Results go to `evals/<skill>/results/<agent>-latest/`.

What every agent shares, each agent's sandbox, the judge, and keeping disk use flat are in [docs/evals/other-agents.md](docs/evals/other-agents.md).
