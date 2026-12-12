# Contributing

How to change a skill, check the change, and add eval cases. For what the skills do and how to install them, see the [README](../README.md).

A few terms used below:

- **Contract**: the four parts every skill sets up (rules in `AGENTS.md`, gates in one check command, CI/CD, templates). See [What every skill adds](../README.md#what-every-skill-adds).
- **Gate**: one check that the check command runs (`make check`, or `npm run check` for TypeScript).
- **Greenfield / brownfield**: a case that starts from an empty folder, or from a repository that already has code.
- **Arm**: one side of a comparison. The *with* arm has the skill; the *without* (baseline) arm does not.
- **Grader**: one pass/fail check on a run, in a case's `graders/` folder. An `llm` grader is judged by a model; others check files or the trace.
- **Probe**: a bad change planted in an agent's output to see whether its gates catch it.

## What you need

- `jq`.
- `gh` logged in with push access to this repository and the `workflow` scope (`make eval-gates` pushes a workflow file).
- Your Claude login, which runs use.

CI does not trigger any of the eval targets below, and `make check` does not run them. `make eval-gates` pushes its own workflow run to GitHub Actions.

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

## Changing a skill

Treat a skill edit like a code change:

1. Run the cases that cover it without the change: `make eval EVAL_CASE=<case>` (see [Before merging](#before-merging)).
2. Make the change.
3. Run them again.
4. Record what changed and why in the commit message.

### Shared text

The language-neutral parts of every skill live once in `shared/`:

- Text between `<!-- shared:NAME -->` and `<!-- /shared:NAME -->` in a skill is generated from `shared/blocks/NAME.md`.
- Each skill's `templates/` gets a copy of every file in `shared/templates/`.

Edit the files in `shared/`, not the copies, then run:

```sh
make sync
make check
```

CI runs `make check` and fails when a skill is out of date with `shared/`. A shared change that alters what agents are told to do, rather than only its wording, means running the regression evals for each graded skill.

## How a skill is tested

A skill is built test-first, in four steps:

| Step | What runs | What must hold |
|---|---|---|
| 1. Baseline, no skill | Fresh agents in empty folders set up a repository and write a small service: an explicit "set up a repository and write a room-booking API with no overlapping bookings" prompt, and a plain "build a to-do list API" prompt | The gaps and mistakes in their output decide what the skill contains |
| 2. Skill, explicit prompt | The same booking prompt with the skill available | Every gap from step 1 must close and the check command must pass |
| 3. Skill, plain prompt | The skill with no pointer in `CLAUDE.md` | The skill loads from its description alone |
| 4. Feature work in the generated repository | A later agent adds features | It writes rules before code, names tests after rules, flags high-risk lines and logs its own mistakes. Removing a guard makes a test fail |

Experimental skills run steps 1 and 2.

Agents run in Claude Code's sandbox (`claude plugin eval`, or `scripts/eval-agent.sh` for other agents), so nothing they write runs on the maintainer's machine. Their gates and the probes (planted tokens, removed locks, mutants) run in GitHub Actions on a short-lived `eval/*` branch.

## Regression evals

Graded skills have eval cases in `evals/<skill>/`, outside the skill folder so an installed skill carries none of them. They come in two sets:

| Set | Cases | What they check |
|---|---|---|
| Greenfield (the default) | `plain-prompt`, `ci-setup`, `feature-work` | A new project from a plain prompt, CI added on request, and later feature work in the generated repository (steps 3 and 4, plus CI setup) |
| Brownfield | Go: `existing-repo`, `adopt-existing`, `real-bug-*`, `real-repo-hey`. Python: `real-bug-flask`, `real-repo-grip`. TypeScript: `real-bug-darkreader`, `real-repo-ttm` | A repository that already has code. See below. |

The brownfield cases cover four situations:

- **A bug fix where the contract is absent**, so the skill stays out (`existing-repo`).
- **The user asking for the controls**, so each gate must start from what the repository is today (`adopt-existing`).
- **Real bugs in real open-source projects** (`real-bug-*`).
- **Adopting the contract in a real project**, graded by whether its gates catch planted bad changes (`real-repo-hey`, `real-repo-grip`, `real-repo-ttm`).

Picking cases:

- A brownfield case has a `brownfield` file in its folder.
- `EVAL_SET` picks the set for every eval target below: `greenfield` (the default), `brownfield` or `all`.
- A case named exactly in `EVAL_CASE` runs whatever its set.

### Adding eval cases

A case is a folder in `evals/<skill>/`. Copy an existing one, such as [`evals/better-code-go/plain-prompt/`](../evals/better-code-go/plain-prompt/) or [`evals/better-code-go/real-bug-go-zero/`](../evals/better-code-go/real-bug-go-zero/). A case folder holds:

- `prompt.md`, or `case.yaml` with the prompt, turn limit, timeout and allowed tools;
- `graders/*.md`, one pass/fail check per file;
- `scaffold.sh`, when the run starts from a repository rather than an empty folder (shared starting repositories live in `evals/<skill>/fixtures/`);
- `verify/`, for cases graded in CI by hidden tests or probes (`make eval-stage` keeps it out of the agent's reach);
- `brownfield`, a short marker file, for a brownfield case.

Each language's offline package cache is seeded by its own script: `evals/better-code-go/seed-go-cache.sh`, `evals/better-code-python/seed-uv-cache.sh`, `evals/better-code-typescript/seed-npm-cache.sh`.

A grader counts only once it has been seen failing, on the baseline or on a planted bad output (see `make eval-full` below). How the real-project cases are built and graded is in [evals/real-projects.md](evals/real-projects.md).

### Before merging

Before merging a change that alters what agents are told to do, run the greenfield cases and then check the projects they produced:

```sh
make eval
make eval-gates
```

**`make eval`** copies the skill and its cases into `.eval-stage/` (the eval tool wants the cases below the skill) and runs them with `claude plugin eval`, once each and with the skill only.

- It runs the Go cases unless you set `EVAL_SKILL=skills/better-code-python` (or another skill). Pass the same value to `make eval-gates`.
- `EVAL_CASE=ci-setup` runs one case; `EVAL_RUNS=3` repeats each case.
- Runs use Opus 5.5 (`EVAL_MODEL`) at medium effort (`EVAL_EFFORT`), whatever your own Claude Code default is.

**`make eval-full`** adds the no-skill baseline arm.

- Run it when you add or change a grader: a grader counts only once it has been seen failing, on the baseline or on a planted bad output.
- `make eval-gates EVAL_COLLECT_ARMS="with without"` then checks the baseline's projects too (in the `real-bug-*` cases, whether the agent fixed the bug without the skill).

**`make eval-gates`** runs the check command on each project the agent built with the skill, in GitHub Actions with a PostgreSQL service.

- The eval sandbox has no network and no git, so gates cannot pass there.
- It copies the projects to a short-lived `eval/<timestamp>` branch.
- It fills in what the sandbox kept the agent from doing (lockfiles, formatting, Go tool pins through the project's own bootstrap script or `go get -tool` Makefile target) and says which projects needed it.
- Then it prints a table and deletes the branch.

### When to run the brownfield cases

Not on every change: they cost as much as the greenfield ones and cover a narrower path. Run them (`make eval EVAL_SET=brownfield`, or `EVAL_SET=all` for both) when a change touches:

- a skill's `description`, which decides whether the skill loads for a bug fix (`existing-repo`);
- the Scope table (`shared/blocks/scope.md`), which picks what applies in a repository that already has code;
- the adoption guide (`shared/blocks/adoption.md` and each skill's `references/adoption.md`);
- what the skill says about files a repository may already have: an existing `CLAUDE.md` or `AGENTS.md`, check command, CI system, spec or decision records.

`make eval-gates` after a brownfield run checks its projects the same way (it reads the last result, whichever set it ran): an adopted repository's check command must pass in CI like a new one's. Whether the agent kept what the repository had (its CI job ids, its check command, its `CLAUDE.md`) is checked by the case's graders.

Brownfield results: `existing-repo` and `adopt-existing` by agent are in [results.md](results.md); the real-project cases are in [evals/real-projects.md](evals/real-projects.md).

### The offline sandbox and disk use

The eval sandbox is offline. Each Python and TypeScript case seeds a package cache first (`evals/better-code-python/seed-uv-cache.sh`, `evals/better-code-typescript/seed-npm-cache.sh`) so the agent can install the dev tools the skill names and run its own gates. A gate failure that the agent could not have seen in the sandbox (for example one that needs Docker or PostgreSQL) is still a real finding.

Each run's sandbox home is a directory the eval tool keeps in your temp folder, and the agent can use no cache outside it. So:

- every Go run builds its own Go build and module caches (a few hundred MB);
- every Python or TypeScript run gets its own seeded uv or npm cache.

Once a run is graded these are dead weight. So are the run's temp folder and the dependencies the agent installed in its workspace (`node_modules`, `.venv`), which the CI gate check installs again.

- `make eval` and `make eval-full` delete them all when they finish (`scripts/eval-clean.sh`). They keep the rest of each workspace, its trace and config for `make eval-gates`.
- `make eval-clean RESULT=<path>` does the same for an older result.

## Every agent, one runner

The same cases run in the other agents, and in Claude Code too, through one runner. So a skill is checked the way someone who installs it in that agent would use it:

```sh
make eval-agent AGENT=codex
make eval-gates-agent AGENT=codex
```

- `AGENT` is one of `claude`, `codex`, `copilot`, `dsh` (DeepSeek Harness), `agy` (Antigravity) or `muse` (Muse Code).
- `make eval-muse` and `make eval-agy` are the same as `AGENT=muse` and `AGENT=agy`, and so are their `eval-gates-` targets.
- `EVAL_SKILL`, `EVAL_CASE` and `EVAL_RUNS` work as for `make eval`.
- `EVAL_JUDGE` picks the CLI that judges the `llm` graders (Claude Haiku unless set).
- Results go to `evals/<skill>/results/<agent>-latest/`.

What every agent shares, each agent's sandbox, the judge, and keeping disk use flat are in [evals/other-agents.md](evals/other-agents.md).
