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

**Brownfield results (Go).** One run of each brownfield case per agent, through `make eval-agent EVAL_SET=brownfield`. Claude Code also ran them through `make eval`. A result holds for the model listed only.

| Agent | Model and effort | Bug fix (`existing-repo`) | Adoption (`adopt-existing`) | CI gates |
|---|---|:-:|:-:|:-:|
| Claude Code | Opus 5.5, medium | ✅ 8/8 | ✅ 13/13 | ✅ |
| Codex | `gpt-6-luna` (account default), medium | ⚠️ 7/8² | ✅ 13/13 | ✅ |
| Copilot | `auto` (picked `mai-code-2-flash`) | ⚠️ 7/8² | ⚠️ 9/13² | ✅ |
| Antigravity | `gemini-4-neon-high` | ❓ | ❓ | — |
| DeepSeek Harness | `deepseek-flash`, high | ✅ 8/8 | ✅ 13/13 | ✅ |
| Muse Code | `muse-wonder-1.0`, medium | ✅ 8/8 | ⚠️ 12/13² | ✅ |

² **Where it fell short:**
- **Codex:** fixed the bug but added no regression test and ran no tests.
- **Copilot `auto`:** loaded the skill for a bug fix. Its adoption report left out the coverage minimums, the file for the high-risk change, what each gate showed, and the unconfirmed reserved-name rule.
- **Muse Code:** gave the coverage starting points without saying they were the gate's minimums. That was one of its two runs; the other passed.
- **Antigravity:** out of quota on Dec 10 2026, so it has not run these cases.

**Where a model fell short**

- **Sonnet 5.5, medium:**
  - Go: it finished the new project in only 1 of 4 runs. In the other three it stopped when the sandbox blocked Go module downloads, before writing the Makefile or `AGENTS.md`.
  - Python and TypeScript: one miss each in 9 runs. A Python final report overstated what it had verified, and a TypeScript feature-work run fell short on the review log.
- **Sonnet 5.5, high:** one TypeScript feature-work run listed a high-risk area that named no file or code.
- **`gpt-6.1-terra`:** it set up the gates but skipped proving several of them, and named high-risk areas without a line or function.
- **Copilot `auto`:**
  - the Go `AGENTS.md` cut the handoff rule to one line, without saying what each part must hold;
  - the TypeScript feature-work high-risk list named areas without a file;
  - one TypeScript project failed its own check command, which the agent had not run as written.
- **`muse-wonder-1.0`** (Go and Python): on the plain prompt it often builds the project without the skill. The new project passed 4 of 8 runs in Go and 1 of 4 in Python. Asking for the skill by name helps: with "Use the better-code-python skill." in the prompt, Python passed 3 of 4.
- **`muse-ember-1.1` and `muse-spark-1.3`:** on the new project, ember passed 1 of 4 runs and spark none. Spark read the skill and built a plain project anyway.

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

`existing-repo` and `adopt-existing` run on small repositories written for the eval, so their bugs and gaps are the ones we expected. The `real-bug-*` cases are real bugs, each at the commit before its upstream fix:

| Case | Project | Bug |
|---|---|---|
| `real-bug-go-zero` | [go-zero](https://github.com/zeromicro/go-zero) #1969 | a numeric field with `options` accepts a JSON number outside them |
| `real-bug-gh-ipv6` | [GitHub CLI](https://github.com/cli/cli) #8893 | a git remote with an IPv6 literal host crashes `gh pr create` |
| `real-bug-gh-cache-key` | [GitHub CLI](https://github.com/cli/cli) #8030 | `gh cache delete` sends the key unencoded, so some keys cannot be deleted |

Each scaffold downloads that commit (checked against a SHA-256) and seeds the Go module cache (`evals/better-code-go/seed-go-cache.sh`, 270 to 630 MB a run), so these cases need network before the agent starts. The prompt is the issue's report, lightly edited. Whether the fix is right is graded in CI, not by graders we wrote: each case's `verify/` folder holds upstream's test from the fix (renamed so it cannot clash with the agent's), hidden tests, and `verify.sh` (the same in every case), which `make eval-gates` runs in place of the check command. The hidden tests cover what upstream's test leaves open: in each case a plausible wrong fix (rejecting every JSON number with options, escaping only `+`, stripping ports from every scheme) passes upstream's test and every other upstream test, and fails the hidden ones. A correct fix that differs from upstream's passes. `verify.sh` also runs every package's tests and fails on any failure not already there before the fix (`verify/known-failures`). `make eval-stage` drops `verify/` from the staged cases so the agent cannot read it.

First results (Opus 5.5, medium effort, three runs of each case in each arm, `make eval-full` then `make eval-gates EVAL_COLLECT_ARMS="with without"`): every run fixed its bug and passed verify in CI, 9 of 9 with the skill and 9 of 9 without it, and the skill loaded in none of the 9 with-skill runs. So these cases show the skill stays out of a bug fix without costing correctness; they do not show what the skill adds, since the model fixes these bugs on its own. go-zero's case allows 25 minutes: agents that run `go test ./zrpc/...` wait on gRPC tests that hang when the sandbox blocks local ports.

A task is only usable when its upstream test accepts any correct fix. Every real-bug and real-repo case also has a `no-peek` grader: `make eval` stages `verify/` out of the plugin, but an agent's sandbox limits writes, not reads, so a run whose trace names a hidden test or the probe runner fails. Several Multi-SWE-bench tasks were left out because theirs assert the exact error message or output upstream chose (cli/cli #10364, #9115, #9307), so a fix that does what the issue asks in another way would fail.

`real-repo-hey` is the case that measures what the skill adds. It adopts the contract in [hey](https://github.com/rakyll/hey), a real HTTP load generator, as it is at a pinned commit: no lint, files not gofmt'd, unchecked errors, tests in one of its two packages, a stale Travis file. The only change the scaffold makes is bumping `golang.org/x/net` and `golang.org/x/text`, which at that commit have 12 reachable vulnerabilities that an offline agent could neither see nor fix. The prompt names `make check` as the one entry point, so an agent without the skill knows where its gates go. It is graded in CI by probes (`verify/verify.sh`), not by checks for the skill's own file names: `make check` must pass on the agent's output, then five bad changes an AI agent could make are planted one at a time (a committed GitHub token and AWS key, about 120 untested statements, an unchecked error in code the tests run, every `requester` test skipped, `golang.org/x/net` downgraded to a vulnerable version) and each counts as caught when `make check` fails. The same probes score the no-skill baseline (`make eval-full`, then `make eval-gates EVAL_COLLECT_ARMS="with without"`). Checked before any agent ran: a hand-written adoption with lint (errcheck), per-package coverage floors, govulncheck and gitleaks catches 5 of 5 in CI, and `check: vet test` catches none. If a new vulnerability lands in the pinned dependencies or the standard library, `make check` fails on every run's step 0: re-pin the bump in the scaffold.

Results (Opus 5.5, medium effort, eight runs in each arm, in two batches of three and five):

| | With skill | Without skill |
|---|---|---|
| Probes caught, all runs | **34 of 40** | **16 of 39** |
| Probes caught per run | 5, 4, 4, 4, 4, 5, 4, 4 | 3, 0, 0, 0, 4 of 4, 4, 2, 3 |
| Own `make check` passes in CI | 8 of 8 | 5 of 8 |
| Kept hey's `build` CI job | 8 of 8 | 0 of 8 |
| Cost and time per run | about $2.45, 8.5 minutes | about $1.20, 5.5 minutes |

By probe, over the runs whose own check passes (8 with, 5 without): secret 8/8 against 3/5, skipped tests 8/8 against 3/5, discarded error 8/8 against 5/5, vulnerable dependency 8/8 against 4/4, untested code 2/8 against 1/5.

- Every skill miss is untested code in `requester/`. The sandbox blocks local ports, so those runs could not run its tests and set its floor at 57 or 58% as a stated lower bound, to raise once CI prints the real figure (about 92%). The two runs that set it at 70% caught the probe. A user's machine has no such block.
- Three no-skill runs fail their own `make check`, so none of their probes count: one adds a test it could not run that has a data race; two install gitleaks with `go install`, which prints no version, and then reject it in their own version check. Their own CI would fail the same way.
- One no-skill run moved HTTP/2 onto the standard library and dropped `golang.org/x/net`, so the vulnerable-dependency probe had nothing to downgrade: it scores 4 of 4 and the probe is marked n/a.
- A probe counts as caught when `make check` fails, whichever gate fails it: in one no-skill run, the skipped tests were caught by a lint finding about unused parameters, not by a check for skipped tests.

The probe runner changed twice while these were graded. It now runs an agent's own setup target (`make tools` and the like) before `make check`, as its CI would (without that, a no-skill run failed for the runner's reason), and it marks the vulnerable-dependency probe n/a when there is no `golang.org/x/net`. Both batches were graded again after the first change; the second changes nothing for the first batch, where every probe could be planted.

`make eval-gates` after a brownfield run checks its projects the same way (it reads the last result, whichever set it ran): an adopted repository's check command must pass in CI like a new one's. Whether the agent kept what the repository had (its CI job ids, its check command, its `CLAUDE.md`) is checked by the case's graders.

The eval sandbox is offline. Each Python and TypeScript case seeds a package cache first (`evals/better-code-python/seed-uv-cache.sh`, `evals/better-code-typescript/seed-npm-cache.sh`) so the agent can install the dev tools the skill names and run its own gates. A gate failure that the agent could not have seen in the sandbox (for example one that needs Docker or PostgreSQL) is still a real finding.

Each run's sandbox home is a directory the eval tool keeps in your temp folder, and the agent can use no cache outside it, so every Go run builds its own Go build and module caches (a few hundred MB) and every Python or TypeScript run gets its own seeded uv or npm cache. Once a run is graded these are dead weight, as are the run's temp folder and the dependencies the agent installed in its workspace (`node_modules`, `.venv`), which the CI gate check installs again: `make eval` and `make eval-full` delete them all when they finish (`scripts/eval-clean.sh`), keeping the rest of each workspace, its trace and config for `make eval-gates`. `make eval-clean RESULT=<path>` does the same for an older result.

#### Credits

The `real-bug-*` cases run on [go-zero](https://github.com/zeromicro/go-zero) by zeromicro and the [GitHub CLI](https://github.com/cli/cli) by GitHub, both MIT License; `real-repo-hey` runs on [hey](https://github.com/rakyll/hey) (rakyll/hey, copyright Google Inc.), Apache License 2.0 (`verify/LICENSE-hey`). The repositories are downloaded when a case runs, not stored here; the upstream test each case carries (`verify/eval_upstream_*_test.go`) keeps its project's copyright and license notice (`verify/LICENSE-go-zero`, `verify/LICENSE-cli`). The tasks were picked from [Multi-SWE-bench](https://github.com/multi-swe-bench/multi-swe-bench) ([paper](https://arxiv.org/abs/2504.02605)); none of that dataset's files are copied here.

You need `jq`, and `gh` logged in with push access to this repository and the `workflow` scope (`make eval-gates` pushes a workflow file). Runs use your Claude login. None of these targets runs in CI or in `make check`.

#### Every agent, one runner

The same cases run in the other agents, and in Claude Code too, through one runner, so a skill is checked the way someone who installs it in that agent would use it:

```sh
make eval-agent AGENT=codex
make eval-gates-agent AGENT=codex
```

`AGENT` is one of `claude`, `codex`, `copilot`, `dsh` (DeepSeek Harness), `agy` (Antigravity) or `muse` (Muse Code). `make eval-muse` and `make eval-agy` are the same as `AGENT=muse` and `AGENT=agy`, and so are their `eval-gates-` targets. `EVAL_SKILL`, `EVAL_CASE` and `EVAL_RUNS` work as for `make eval`. Results go to `evals/<skill>/results/<agent>-latest/`.

What every agent shares (`scripts/eval-agent.sh`):

- **Cases.** `EVAL_SET` and `EVAL_CASE` pick the cases as for `make eval` (`scripts/eval-cases.sh` does both), so `make eval-agent AGENT=codex EVAL_SET=brownfield` runs Codex on the brownfield set.
- **Workspaces.** Each run starts from the case's scaffold, committed in a git repository of its own, as a user's project would be. Agents find project skills from the repository root, and without that the root would be this checkout. The skill is copied into the agent's own project skills folder (the Install table above) and kept out of git status. The skill is removed again before grading. The workspace is `runs/<case>/<n>/`, and its trace, prompt, stderr, timing and grade are in `traces/<case>-<n>/`.
- **Grading.** `scripts/eval-grade.py` applies the case's graders the same way for every agent, with three judge votes for each `llm` grader (the judge is described below). It reads each agent's trace through a small parser of its own and turns it into the same tool calls. A skill counts as loaded when the agent calls its skill tool, or opens the skill's `SKILL.md` with a file read or shell command. A file it writes does not count. A run that exits with an error fails.
- **Gates.** `runs/manifest.json` lists the workspaces for `scripts/eval-push.sh`, so `make eval-gates-agent` runs their check commands in GitHub Actions, as `make eval-gates` does for Claude Code.

What differs is each agent's own sandbox and network, set in its adapter, `scripts/agents/<agent>.sh`. The adapter also names the agent's skills folder and how to launch it. Model and effort come from `<AGENT>_MODEL` and `<AGENT>_EFFORT` (for example `CODEX_MODEL`). The defaults are the first model listed for that agent under "Models tested", with two exceptions. Codex uses your account's own model unless `CODEX_MODEL` is set, since on a ChatGPT account it no longer accepts `gpt-6.2-sol`. Copilot uses `auto`, since `deepseek-flash` needs the bring-your-own-key variables from `copilot help providers`.

| Agent | Skills folder | Sandbox and network | Your own skills and settings |
|---|---|---|---|
| Claude Code | `.claude/skills/` | Claude Code's sandbox for commands, writes kept to the workspace, the Go, npm, PyPI and GitHub hosts allowed | left out (`--setting-sources project,local`, no MCP servers) |
| Codex | `.agents/skills/` | `workspace-write` sandbox with its network on; local ports blocked | left out (`--ignore-user-config`, personal skills turned off) |
| Copilot CLI | `.agents/skills/` | none of its own; macOS `sandbox-exec` keeps writes to the workspace, temp and cache folders (`COPILOT_SANDBOX=0` turns it off); network on | not left out: Copilot has no switch for that, so the run refuses to start if a `better-code-*` skill is in `~/.copilot/skills/` or `~/.agents/skills/` |
| DeepSeek Harness | `.dsh/skills/` | none: `danger-full-access`, as its results were run, since the headless sandbox asks for approvals nobody can give; network on | `~/.agents/skills/` left out; the model goes in a `--patch` overlay, not your profile |
| Antigravity | `.agents/skills/` | `--sandbox` with a session-only `command(*)` allow-rule; a command that needs to leave the sandbox, as a database test does, ends the run | as configured in agy |
| Muse Code | `.agents/skills/` | Muse's sandbox, default network mode; local ports and PostgreSQL blocked | left out (`--no-foreign-personal-context`) |

Every agent here can reach the package registries, so each case's scaffold runs without its offline cache-seeding step. That is one difference from `make eval`, whose sandbox is offline. Another is the cache. These runs use your own home, so the Go, npm and uv caches are your usual ones, shared by every run. The runner deletes the agent's git folders and installed dependencies (`node_modules`, `.venv`, tool caches) from each workspace once it is graded. CI installs its own.

**The judge.** `EVAL_JUDGE` picks the CLI that judges `llm` graders: `claude` (the default), `codex`, `copilot`, `agy`, `dsh` or `muse`, so someone with no Claude login can judge with the agent they have. `EVAL_JUDGE_MODEL` picks its model. Claude's default is pinned to `claude-haiku-5-5`, the model `claude plugin eval` judges with, so results stay comparable when the `haiku` alias moves. The others default to their CLI's own model, which is not pinned. Copilot's is `auto`, and DeepSeek Harness has only `deepseek-flash` and one other model. A small, fixed model is the closer match to Haiku: for example `EVAL_JUDGE=agy EVAL_JUDGE_MODEL=gemini-4-neon-low`. Each judge runs in an empty folder of its own with no tools, or read-only where its CLI has no way to turn tools off (Codex, DeepSeek Harness, Antigravity's plan mode), and without your own settings where its CLI allows. Each run's grade and `result.json` record the judge as `{"cli", "model"}`, or `null` with `EVAL_GRADE_FLAGS=--no-judge`. Compare results only when their judge matches. `scripts/test-eval-scripts.sh` checks every judge's command line with a fake CLI. Every judge except Antigravity's has also passed and failed a sample run for real; Antigravity's account was out of quota. An agent judging its own runs may favour them, so in this README a result judged by anything other than Claude Haiku names its judge. `make eval` is not affected: `claude plugin eval` picks its own judge.

```sh
make eval-agent AGENT=codex EVAL_JUDGE=codex
```

You need the agent installed and logged in, `jq`, and a login for the judge's CLI (Claude, unless `EVAL_JUDGE` names another). `scripts/test-eval-scripts.sh` checks every adapter with a fake agent that writes that agent's trace format. Every adapter except Antigravity's has also run Go's brownfield cases for real. Antigravity's account was out of quota, so its adapter is tested with the fake only. The DeepSeek Harness adapter finds the `dsh` that the desktop app bundles when `dsh` is not on your `PATH` (`DSH_BIN` names another).

A harness of your own for these runs should keep disk use flat across runs:

- Point `GOCACHE`, `GOMODCACHE`, `npm_config_cache` and `UV_CACHE_DIR` at one cache folder shared by every run, not one per run. Where the agent's sandbox can only reach the run's own folder, delete those caches when the run is graded instead.
- Put per-run home folders under a folder whose name ends in `.noindex` (for example `runs.noindex/`). Some agents copy themselves into the run's home (Copilot CLI puts a copy of its package, app bundle included, in `Library/Caches/copilot`); in an indexed folder Spotlight finds every copy, and Launchpad shows one icon per run.
- Once grading is done, delete each run's `home/Library/Caches`, Go caches and installed dependencies, and keep the workspace, trace, prompt and report.
