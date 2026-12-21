# better-code

> [!WARNING]
> We're running A/B tests of the skills and tuning them as results come in. Until this work settles, you may see some instability, and skill behavior may change between updates.

better-code provides agent skills for adding quality gates, CI and review instructions to an existing TypeScript, Go or Python repository. The gates run locally and in CI. The agent points reviewers to high-risk changes by file and line or by function.

You choose how to plan, write and review code. better-code works alongside workflow skills such as Superpowers. The checks, CI, `AGENTS.md` and decision records stay in the repository and keep working without the skill.

<p align="center">
  <picture>
    <source media="(prefers-color-scheme: dark)" srcset="docs/assets/concept-dark.svg" />
    <source media="(prefers-color-scheme: light)" srcset="docs/assets/concept-light.svg" />
    <img alt="How better-code audits or adopts controls that stay in the repository without the skill" src="docs/assets/concept-light.svg" width="700" />
  </picture>
</p>

## Quick start

1. **[Install the skill](#install)** for your agent. The prompts below use `better-code-typescript`, the primary skill. For Go or Python, substitute `better-code-go` or `better-code-python`. Open your agent in the project folder.

2. **Audit the repository (optional).**

   > Use better-code-typescript to audit this repository's quality gates, CI and review instructions. Don't change anything.

   The agent makes no edits. For each control, it tells you whether the control is present, missing or weaker than described. The report includes file and line references. See [example](docs/example.md).

3. **Adopt the controls you want.** Commit or stash your work and create a branch. Setup edits the working tree and may commit changes in steps. Ask for a single gate or the full set.

   > Use better-code-typescript to add quality gates, CI and review instructions to this repository.

   To decide each [user decision](#decisions-you-make) yourself, add "Check with me before changing anything."

4. **[Review the result](#review-the-result).** Check the diff, answer any outstanding questions, run the project's check command and review CI.

### Recommended baseline models

Use a two-tier setup. Run a stronger model at medium or high effort to audit the repository and set up the contract, because smaller or `auto` tiers might skip the skill or stop halfway. Once `AGENTS.md`, spec rule IDs and the gate command are committed, lower-tier models can handle day-to-day follow-up work under those gates without needing the skill invoked.

| Agent | Initial setup (audit & adoption) | Day-to-day follow-up |
|---|---|---|
| DeepSeek Harness | `deepseek-flash` (high) | `deepseek-flash` (low) |
| Claude Code | `claude-opus-5-5` (medium) | `claude-haiku-5-5` (medium) |
| Antigravity | `gemini-4-neon-high` (high) | `gemini-4-hydrogen-medium` (medium) |
| Muse Code | `muse-wonder-1.0` (medium) | `muse-spark-1.3` (medium) |
| Codex | `gpt-6.3-astra` (medium) | `gpt-6-luna` (medium, supervised) or `gpt-6.1-terra` (medium) |
| GitHub Copilot CLI | Stronger hosted or BYOK model (`auto` failed setup) | `auto` (under committed gates) |

When supervising `gpt-6-luna`, review each diff and handoff. Run the project's full check yourself before merging.

See [results by agent](docs/results.md) for test results and the [evaluation design](docs/evals/design.md) for how runs are checked.

## What changes during adoption

The agent runs your checks first and reports existing failures. It keeps your toolchain, package manager, versions, commands, CI system, job IDs and instruction files. If `check` already does something else, the agent gives the gates a separate command.

The agent adds rule IDs to your spec and uses your decision record format. Coverage minimums start at measured levels and only rise. The [adoption rules](shared/blocks/adoption.md) explain how each gate handles existing findings.

### Decisions you make

These decisions are yours. The agent does not make them for you.

- Install a second version of a tool or change a version. The only exception is a patch upgrade that fixes an advisory and passes the tests.
- Reverse a deliberate choice, such as ignoring a file, or change how the project deploys.
- Choose the spec when several documents could qualify or the current one is uncommitted.
- Accept an advisory instead of fixing it.
- Change existing code when no gate requires it.

How it handles them depends on your request:

- **You say you're there to answer**, for example "check with me": it asks about each one before changing anything, recommends keeping the project's choice and waits for your answer.
- **You make a plain request**, like the prompt above: it keeps the project's choices, tells you early which ones it is keeping so you can take any of them over, and carries on.
- **You tell it not to ask**, or nobody is there: it keeps the project's choices without asking.

Whenever it keeps a choice, its report lists the pending decision, the alternative and what goes unchecked in the meantime.

## Review the result

Read the agent's report before merging.

- **Adoption** lists prior failures, starting thresholds, accepted and outstanding findings, code changes, decisions and gaps in the spec.
- **Gates** lists each check and the evidence for its status.
- **High-risk** points to code that needs close review, such as rounding, time zones or concurrent writes.
- **Review log** summarises mistakes and how to prevent a repeat.

`AGENTS.md` asks future agents for the high-risk list and review log on every change.

| Gate status | Meaning |
|---|---|
| `proven` | The agent showed the gate failing on a deliberate violation. |
| `passes, not proven` | The gate passed. Ask the agent to demonstrate a failure and undo the change. |
| `not run` | The gate could not run here. Check the reason and verify it in CI. |
| `not available` | The project's versions cannot run this gate. The agent leaves it out and explains what would enable it and what goes unchecked. |

Confirm the spec rules, review the flagged changes and rotate any secrets found in Git history. A repository admin must require the listed jobs on the default branch before they can block merges.

## Install

Choose the skill for your language and one installation method. For a full clone with the test scripts and evaluations, see [Contributing](docs/contributing.md).

| Skill | Role | Supported stacks (new-project defaults first) |
|---|---|---|
| [`better-code-typescript`](skills/better-code-typescript/SKILL.md) | Primary — TypeScript and Node.js services and CLIs | npm, pnpm, Yarn, Bun · ESLint (TS ≤ 6) or oxlint (TS 7+) · Vitest · StrykerJS |
| [`better-code-go`](skills/better-code-go/SKILL.md) | Go services and CLIs | Go modules (`go tool`) · golangci-lint · `go test -race` · govulncheck · Gremlins |
| [`better-code-python`](skills/better-code-python/SKILL.md) | Python services and CLIs | uv, Poetry, PDM, pip · Ruff · mypy · pytest · pip-audit · mutmut |

Works with any agent that reads `SKILL.md`. See [Recommended baseline models](#recommended-baseline-models) above and [results by agent](docs/results.md).

### Plugin or CLI install

The plugin manifests are [`.claude-plugin/marketplace.json`](.claude-plugin/marketplace.json) and [`.claude-plugin/plugin.json`](.claude-plugin/plugin.json).

**Claude Desktop or Claude Code UI**

Choose **Customize → Plugins → Add via repo**, enter `jlimty/better-code` and install `better-code`.

**Claude Code CLI**

```sh
# One step (Claude Code 2.1.275+)
/plugin install better-code --marketplace jlimty/better-code

# Or two steps
/plugin marketplace add jlimty/better-code
/plugin install better-code@better-code
```

**Codex**

```sh
codex plugin marketplace add jlimty/better-code
codex plugin add better-code@better-code
```

**GitHub Copilot CLI**

```sh
copilot plugin marketplace add jlimty/better-code
copilot plugin install better-code@better-code
```

**Skills CLI (requires Node.js)**

Select individual skills and target agents interactively. This installs only the selected skills from `skills/`.

```sh
npx skills add jlimty/better-code
```

### Manual install

Use a sparse checkout to leave out `evals/` and the repository scripts. For a personal install, link the skill folder so `git pull` updates it. Set `skill` and `dest` for your language and [agent](#skills-folder-by-agent).

```sh
git clone --filter=blob:none --sparse https://github.com/jlimty/better-code.git ~/GitHub/better-code
cd ~/GitHub/better-code && git sparse-checkout set skills
skill=better-code-typescript
dest=~/.agents/skills
mkdir -p "$dest"
ln -s ~/GitHub/better-code/skills/"$skill" "$dest/$skill"
```

For a shared team install, copy `~/GitHub/better-code/skills/<skill>` into the project skills folder and commit it. A link to your personal clone breaks for teammates and CI.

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

You can name the skill in a request or invoke it directly. For Go, use `/better-code-go` in Claude Code, Copilot or Antigravity, `/better-code:better-code-go` with the Claude Code plugin, or `$better-code-go` in Codex. If your agent can't load skills, ask it to read and apply `~/GitHub/better-code/skills/better-code-go/SKILL.md`.

## What runs

The agent adds gates to your check command and runs the same checks in CI. Critical modules have their own coverage targets. Mutation testing starts as a report-only CI job.

Setup needs network access to fetch packages and tools. No skill requires Docker. The agent asks before using a local database, container runtime or other service. If a gate needs a service you haven't authorised, verify it in CI.

### Gates by language

The `rules` gate checks for missing tests and unknown IDs under prefixes the spec uses. Its row gives examples of tests that don't count towards rule coverage.

| Gate | What it catches | Go | Python | TypeScript |
|---|---|---|---|---|
| Format and lint | Formatting issues and swallowed errors | gofmt, golangci-lint with `errcheck`, `errorlint`, `contextcheck` | Ruff format, `BLE`, `PGH`, ban on `contextlib.suppress` | Formatter, ESLint `strictTypeChecked`, SonarJS and error rules (oxlint on TypeScript 7) |
| Types | Type errors | Go compiler | `mypy --strict` | `tsc` with `strict` |
| Tests and coverage | Regressions and low coverage | `go test -race` | pytest | Vitest |
| `rules` | Rules without tests and unknown IDs | First statement is `t.Skip` | Deselected tests, `@pytest.mark.skip` | `it.skip`, `it.todo` |
| Concurrency | Races and deadlocks | `go test -race`, plus `-count=20` against the real database for concurrent writers | 20 runs against the real store for concurrent writers | 20 runs against the real store for concurrent writers |
| Supply chain | Vulnerable dependencies | govulncheck | pip-audit with locked hashes | Package-manager audit (`moderate` runtime, `high` all) plus registry signatures (npm, pnpm ≥ 11.1) |
| `secrets` | Keys and tokens in Git history and the working tree | gitleaks | Pinned gitleaks release, checksum-verified | Pinned gitleaks release, checksum-verified |
| Mutation | Tests that miss changes to logic | Gremlins | mutmut | StrykerJS |

For `secrets`, Go builds gitleaks from a pinned module. Python and TypeScript verify the pinned release's SHA-256 and fail on a mismatch. If the download is unavailable, they look for `gitleaks` on `PATH`. If neither is available, the gate reports `not run` locally and fails in CI.

### New projects

> Create a Go room-booking service with better-code-go, including tests, quality gates and CI.

New projects use `make check` for Go and Python or `npm run check` for TypeScript, with GitHub Actions and Dependabot.

## Report a problem

[Open an issue](https://github.com/jlimty/better-code/issues/new?template=problem.md) with the skill, agent, model and request you used. Describe what the agent changed or reported incorrectly. Include its final message if you can share it.

Leave out secrets and private code. Describe the language, package manager, test runner and CI system instead.

See [Contributing](docs/contributing.md) to change a skill or run evaluations.
