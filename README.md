# better-code

Agent skills for projects whose code is written by AI coding agents and reviewed by a human.

Agents already write idiomatic code and set up a reasonable repository. Each skill adds only what they leave out by default: the controls that make their work safe to review. Concretely:

- numbered spec rules, each with a test named after it;
- one check command (`make check`, or `npm run check` for TypeScript) that runs every gate: secrets, coverage, error-handling lint, supply chain and more ([the full list](#gates-in-one-check-command));
- CI that blocks deploys on those gates;
- a handoff note at the end of every change that lists the high-risk lines for you to read.

**Does it make a difference?** In three real open-source projects (Go, Python, TypeScript), an agent set up the gates with the skill and without it, then five bad changes were planted one at a time: a committed secret, untested code, a discarded error, skipped tests and a vulnerable dependency. The gates caught 64 of 70 with the skill and 35 of 69 without; the secret was caught in every run with the skill and in 3 of the 11 runs without it whose own check passed. Details: [docs/evals/real-projects.md](docs/evals/real-projects.md).

- **Works in many agents.** The skills follow the open [Agent Skills](https://agentskills.io) format (`SKILL.md` with `name` and `description`), so the same folder works in Claude Code, Codex and other agents that read skills. Nothing in a skill names one agent's tools.
- **Sits beside what you already use.** Planning, test-first, review skills, the repository's own `AGENTS.md`: a skill is meant to sit beside them.
- **Sets up controls, then stays out.** A skill sets up controls in a repository, and stays out of routine feature work and bug fixes.

## Quick start

1. Clone the repository once:

   ```sh
   git clone https://github.com/jlimty/better-code.git ~/GitHub/better-code
   ```

2. Link the skill you want into your agent's skills folder (folders for every agent are under [Install](#install)). The example uses Go; replace `go` with `python` or `typescript` (or `rust` or `java`, which are experimental):

   ```sh
   mkdir -p ~/.claude/skills ~/.agents/skills
   ln -s ~/GitHub/better-code/skills/better-code-go ~/.claude/skills/better-code-go
   ln -s ~/GitHub/better-code/skills/better-code-go ~/.agents/skills/better-code-go
   ```

3. Commit or stash your work, and start a branch: the skill edits your working tree (see [Before you run it](#before-you-run-it)).

4. Open the agent in the project's folder and ask for what you want. The skill loads on its own. For example:

   - **New project:** "Set up a Go service for room bookings, with quality gates and CI."
   - **Existing project, everything:** "Set up quality gates, CI and `AGENTS.md` for this repository."
   - **Audit only, no changes:** "Audit this repository's quality gates and CI against better-code."

   Asking for one part ("set up CI") gets that part only. To call it by name: `/better-code-go` in Claude Code, Copilot and Antigravity, `$better-code-go` in Codex. In other agents, name it in your request ("use the better-code-go skill").

5. Read the agent's final report (see [What you get at the end](#what-you-get-at-the-end)), then do the steps it leaves to you.

### What it needs

- **The language's own toolchain**: Go; Python with uv; Node.js with npm; Rust with cargo; or a JDK for Java (the Maven wrapper fetches Maven). The agent installs the project's packages and pulls the gitleaks image, so it needs network access to the package registry and to `ghcr.io` (Go builds gitleaks from the Go module proxy instead).
- **Docker locally** for the Python, TypeScript, Rust and Java secrets gate (gitleaks runs in a pinned container), and for Java's dependency scan (OSV-Scanner). CI runners have it; without Docker those gates fail rather than skip.
- **A test database**, when the project uses a database server and requests write to it at the same time: the concurrency tests run against it (`TEST_DATABASE_URL` in Python, a database whose name ends in `_test`; `DATABASE_URL` in TypeScript and Rust) and fail, not skip, without one. CI starts one as a service.
- **GitHub Actions** for the CI it writes in a new project (an existing project keeps its own CI system), with Dependabot keeping tools current. A repository admin still has to set the branch ruleset that makes the checks required; the agent says so.
- **Optional, by situation:** SonarQube or SonarCloud when an organisation and token exist; Semgrep and Trivy as report-only jobs.
- **Solid today:** Go, Python and TypeScript. Rust and Java are experimental and have run only in Claude Code (see the table below).

### Before you run it

- **It changes your repository.** About ten new files (`AGENTS.md`, `docs/spec.md`, the review log, an ADR, gate scripts, CI workflow, Dependabot), plus edits to your build file (`Makefile` or `package.json`), lint config and `.gitignore`. In an existing project it may also fix code the new gates flag; each such change is listed in its report. Run it on a branch and review it as one pull request. The agent commits each step where it can; before you drop the branch to undo, check `git status` for anything it left uncommitted.
- **In an existing project, it uses what is there.** Your check command, spec file, decision-record folder and CI system stay, and gain the gates; `make check`, `docs/spec.md` and GitHub Actions on this page are the defaults for a new project. The `Adoption:` list says where each part went.
- **It can change your toolchain.** Tools are pinned to exact versions. In TypeScript it pins TypeScript 6.0, because typescript-eslint does not support 7 yet, and records why in an ADR.
- **It takes a while.** In the real-project evals, setting up the gates took 8 to 14 minutes. The first `check` is the slow part: it installs tools, pulls the gitleaks image and, where requests write shared state at the same time, runs the concurrency tests 20 times.
- **No gate is skipped.** Without Docker or a test database, those gates fail locally. The agent says so and proves them in CI instead; it does not take them out of the check command.

### What you get at the end

The agent's final message ends with:

- a `Gates:` list, one line per gate: `proven` (shown failing on a deliberate mistake, and passing after), `passes, not proven`, or `not run`, with the reason;
- in an existing project, an `Adoption:` list: what failed before, where each gate starts, every change to existing code, and what you must do.

It worked when every gate is `proven`, or `not run` locally and green in CI. Ask the agent to prove any gate marked `passes, not proven`, then run the check command yourself.

Then it is up to you to:

1. **Set the branch ruleset** on your default branch (Settings → Rules → Rulesets on GitHub, or your CI system's equivalent) requiring the CI jobs it lists as required checks. Until then, a green check command does not block a bad merge.
2. **Rotate any secret** it found in your git history; it is accepted only by its fingerprint, so a new one still fails.
3. **Confirm the spec rules** it wrote (in `docs/spec.md`, or your existing spec); they decide what the tests must cover. In an existing project, the `Adoption:` list also names the code that has no rules yet.

## Skills

| Skill | For | Claude Code | Codex | Copilot | Antigravity | DeepSeek Harness | Muse Code |
|---|---|:-:|:-:|:-:|:-:|:-:|:-:|
| [`better-code-go`](skills/better-code-go/SKILL.md) | Go services and tools | ✅ | ✅ | ✅ | ✅ | ✅ | ⚠️ |
| [`better-code-python`](skills/better-code-python/SKILL.md) | Python services and tools (uv, ruff, mypy, pytest) | ✅ | ✅ | ✅ | ✅ | ✅ | ⚠️ |
| [`better-code-typescript`](skills/better-code-typescript/SKILL.md) | TypeScript and Node.js services (npm, ESLint with typescript-eslint, Vitest) | ✅ | ✅ | ✅ | ✅ | ✅ | ✅ |
| [`better-code-rust`](skills/better-code-rust/SKILL.md) | Rust services and tools (cargo, clippy, cargo-deny) | 🧪 | ❓ | ❓ | ❓ | ❓ | ❓ |
| [`better-code-java`](skills/better-code-java/SKILL.md) | Java services with Maven (Error Prone, PMD, JaCoCo, PIT, OSV-Scanner) | 🧪 | ❓ | ❓ | ❓ | ❓ | ❓ |

What the marks mean:

- ✅ **Graded**: with this agent's first model in [Models tested](docs/results.md#models-tested), passed all four [test steps](docs/contributing.md#how-a-skill-is-tested) and has regression evals that are rerun when the skill changes.
- 🧪 **Experimental**: passed the first two test steps, checked by an agent rather than a reviewer fluent in the language.
- ⚠️ **Tested, falls short**: tested in this agent, but it does not yet set up everything in [What every skill adds](#what-every-skill-adds) ([Models tested](docs/results.md#models-tested) says which steps ran and what fell short).
- ❓ **Untested**: should load (it uses the shared Agent Skills format), but nobody has run it in this agent yet.

An experimental skill tells the user so when it is applied. It becomes graded once a reviewer fluent in the language runs all four test steps (see [How a skill is tested](docs/contributing.md#how-a-skill-is-tested)).

The model matters: in Codex the ✅ is for `gpt-6.2-sol` at medium effort (`gpt-6.1-terra` falls short), and in Copilot for `deepseek-flash` with your own key (its `auto` setting falls short). Which model each result holds for, and where each fell short, is in [docs/results.md](docs/results.md#models-tested). A ✅ holds for the model tested, not for whatever model the agent picks by default.

## What every skill adds

Each skill sets up the same four parts, in its own language. The rest of this page calls them the contract:

| Part | In short |
|---|---|
| [Rules in `AGENTS.md`](#rules-in-agentsmd) | Rules that make the agent produce something you can check |
| [Gates in one check command](#gates-in-one-check-command) | `make check`, or `npm run check` for TypeScript |
| [CI/CD](#cicd) | One job per gate, with deploys gated on every required check |
| [Templates](#templates) | The scripts the gates need, the AI review log and an ADR |

Each skill's `SKILL.md` and `references/` give the language specifics.

### Rules in `AGENTS.md`

`AGENTS.md` is the file most agents read for project instructions. Each rule makes the agent produce something you can check:

| The agent must | What it produces | Where you see it |
|---|---|---|
| Give each behaviour rule an ID (`BOOK-1`) and write a test named after it | A spec of numbered rules, and tests carrying those IDs | `docs/spec.md` and the test files; the `rules` gate fails if a rule has no test |
| Show a new gate failing on a deliberate mistake before trusting it | A record of what it broke, what it ran and what failed | The agent's final report (nothing is kept in the repo) |
| Flag high-risk code (money, time, concurrency, SQL, auth, CI and deploy settings, new dependencies) | A list of files and line ranges for you to read line by line | The `High-risk:` part of the handoff note |
| End every change with a handoff note | A two-part note: `High-risk:` and `Review log:` | The agent's final message, and the pull request description when there is one |
| Log its own mistakes | One row per mistake: what went wrong, what caught it, the fix and the guardrail | `docs/ai-review-log.md` |
| Record decisions whose reasoning must last | One file per decision: context, decision, consequences | `docs/adr/NNNN-title.md` |
| Follow the language rules that lint cannot check | Code that follows them | Your review; the rules are listed in `AGENTS.md` |

Claude Code reads `CLAUDE.md` instead of `AGENTS.md`. So a new repository also gets a `CLAUDE.md` containing only `@AGENTS.md`, which loads the same rules. An existing `CLAUDE.md` keeps its content and gains that line.

### Gates in one check command

A gate is one automated check that must pass. One command (`make check`, or `npm run check` for TypeScript) runs every gate. The skills add the same gates in each language, with that language's tools:

| Gate | What it catches | Go | Python | TypeScript | Rust 🧪 | Java 🧪 |
|---|---|---|---|---|---|---|
| Format and lint | Swallowed or discarded errors, plus the usual lint | gofmt, golangci-lint with `errcheck`, `errorlint`, `contextcheck` | ruff format, ruff with `BLE`, `PGH`, a ban on `contextlib.suppress` | formatter, ESLint `strictTypeChecked`, `sonarjs`, error-handling rules | `cargo fmt`, clippy `-D warnings`, no `unsafe`, no panics outside tests, no ignored results | Spotless, Error Prone, NullAway, PMD (empty `catch`, dropped causes, catching `Exception`) |
| Types | Type errors | the compiler | `mypy --strict` | `tsc` with `strict` | the compiler | `javac -Xlint:all` as errors |
| Tests and coverage | Untested code | `go test -race`; a total floor, plus a higher one per critical package, measured from its own tests | pytest; the same two floors | Vitest; the same two floors | `cargo llvm-cov`; the same two floors | JaCoCo over unit and integration tests; the same two floors |
| `rules` | A spec rule with no test, a test silenced by a skip, or a test naming a rule the spec lacks | a test that starts with `t.Skip` does not count | `@pytest.mark.skip` does not count (`skipif` and an in-body `pytest.skip()` still do) | `it.skip` and `it.todo` do not count | `#[ignore]` does not count | `@Disabled` and `@Ignore` do not count |
| Concurrency | Races and deadlocks | `go test -race` (data races) | concurrency tests 20 times in a row against the real store, when requests share writable state | as Python | concurrency tests 20 times in a row against the real database | as Rust |
| Supply chain | Known-vulnerable dependencies | govulncheck | pip-audit over hash-locked dependencies | `npm audit` (runtime at moderate, all at high) and `npm audit signatures` | cargo-deny: advisories, licences, bans, sources | OSV-Scanner over a CycloneDX SBOM of the resolved tree |
| `secrets` | Committed keys and tokens | gitleaks over git history and the working tree | the same, in a pinned container | the same | the same | the same |
| Mutation (report-only, outside the check command) | Tests that run code without checking it | Gremlins | mutmut | StrykerJS | cargo-mutants | PIT |

- **`rules`** checks test names only against prefixes the spec uses, so a test named after an unknown prefix passes it; a conditional skip still counts. Read those in review.
- **Supply chain, existing projects:** a vulnerability with no fix yet is accepted by advisory ID with the reason. Go's govulncheck has no ignore list, so there `vuln` leaves the check command and runs report-only in CI until a fix lands; the report says so.
- **Critical modules** are the ones where a bug costs most (billing, auth, scheduling rules). Each gets a higher coverage bar, measured from its own tests only, so other tests passing through it do not count.
- **Mutation testing** is not in the check command and runs in CI as report-only, until you promote it to a required check once it is stable. It runs over the critical modules, and a run that tests no mutants fails.
- 🧪 Rust and Java are experimental (see [Skills](#skills)).

### CI/CD

- One job per gate, with named required checks.
- Report-only jobs that never block.
- Deploys gated on every required check.
- Pinned tools, with Dependabot keeping them current.

### Templates

The scripts the gates need, the AI review log and an ADR.

## When a skill applies

You don't have to call a skill. Two things decide what it does, and the agent works both out.

**1. Whether it loads.** The agent reads each skill's one-line description before it starts, and loads the skill when the task matches it. That means:

- starting a project in the skill's language; or
- being asked to set up or audit its gates, CI, `AGENTS.md` or review controls.

A routine bug fix or feature does not load it. You can also ask for a skill by name (see [Install](#install)).

**2. How much applies.** Once loaded, the Scope table at the top of each `SKILL.md` picks one row. It goes by what you asked for and by what the repository already has:

| You ask for | The repository | What the agent does |
|---|---|---|
| The controls (gates, `AGENTS.md`, review) | is new or empty | Builds the whole contract |
| The controls | already has code | Adopts the contract into it: reads `references/adoption.md` first, then adds to the existing check command, CI and instruction files instead of placing new ones beside them |
| One part (CI, one gate, `AGENTS.md`) | either | That part only, built on what is there |
| An audit of the controls | either | A report of each item as present, missing or weaker, and no changes |
| A bug fix or feature | has the contract | Follows the repository's own `AGENTS.md`; the skill adds nothing |
| A bug fix or feature | lacks the contract | Does the task and adds nothing; its final message names the missing controls and offers to add them |

So the agent never adopts the contract on its own initiative because it noticed missing gates: your request has to ask for controls. You don't have to say the repository is an existing one, though. The agent sees that from the code.

### In an existing repository

Each gate starts from what the repository is today and only tightens from there:

- coverage bars start at today's coverage;
- a secret already in history is reported for you to rotate, and accepted only by its own fingerprint, so a new one still fails;
- existing jobs, files and stricter settings are kept.

The adoption guide in each skill's `references/adoption.md` covers this gate by gate.

In 15 bug-fix runs on real Go, Python and TypeScript projects, the skill never loaded, and every run fixed its bug ([details](docs/evals/real-projects.md)).

## Install

Clone the repository once, then link each skill you want into the skills folder your agent reads, as in [Quick start](#quick-start). A link means edits here take effect everywhere. For a project skills folder that you commit, copy the folder instead: a link points at your own clone, so it breaks for teammates and CI.

### Skills folder by agent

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

- `.agents/skills/` in a project is read by every tool above except Claude Code and VS Code. So one copied project folder, plus a copy in `.claude/skills/`, covers most teams.
- These paths come from each tool's documentation in December 2026. For a tool not listed (Cursor, for one), check its documentation for the folder it reads.

### Link a skill

Link each skill you want with `ln -s`, as in [Quick start](#quick-start). A skill folder holds only `SKILL.md`, `references/` and `templates/`.

### Use it

An agent loads a skill when the task matches its description: starting a project in that language, or being asked to set up its gates, CI or `AGENTS.md`.

- **By name:** `/better-code-go` in Claude Code, Copilot and Antigravity, `$better-code-go` in Codex.
- **In a tool that reads `AGENTS.md` but not skills:** point it at the file: "read `~/GitHub/better-code/skills/better-code-go/SKILL.md` and apply it".

## Contributing

To change a skill, run the regression evals before merging, add eval cases or run them in other agents, see [docs/contributing.md](docs/contributing.md). It covers the repository layout, shared text, every `make eval*` target and what you need to run them.

## Credits

The `real-bug-*` cases run on [go-zero](https://github.com/zeromicro/go-zero) by zeromicro and the [GitHub CLI](https://github.com/cli/cli) by GitHub, both MIT License; `real-repo-hey` runs on [hey](https://github.com/rakyll/hey) (rakyll/hey, copyright Google Inc.), Apache License 2.0 (`verify/LICENSE-hey`), `real-repo-grip` on [grip](https://github.com/joeyespo/grip) by Joe Esposito, MIT License (`verify/LICENSE-grip`), and `real-repo-ttm` on [tweet-to-markdown](https://github.com/kbravh/tweet-to-markdown) by Karey Higuera, MIT License (`verify/LICENSE-tweet-to-markdown`). The repositories are downloaded when a case runs, not stored here; the upstream test each case carries (`verify/eval_upstream_*_test.go`) keeps its project's copyright and license notice (`verify/LICENSE-go-zero`, `verify/LICENSE-cli`). `real-bug-flask` runs on [Flask](https://github.com/pallets/flask) by Pallets, BSD 3-Clause License (`verify/LICENSE-flask`), and `real-bug-darkreader` on [Dark Reader](https://github.com/darkreader/darkreader) by Dark Reader Ltd., MIT License (`verify/LICENSE-darkreader`); each carries its upstream test (`verify/test_eval_upstream_5010.py`, `verify/eval-upstream-7241.tests.ts`) with that notice. The tasks were picked from [Multi-SWE-bench](https://github.com/multi-swe-bench/multi-swe-bench) ([paper](https://arxiv.org/abs/2504.02605)) and, for Flask, [SWE-bench](https://github.com/SWE-bench/SWE-bench); none of those datasets' files are copied here.
