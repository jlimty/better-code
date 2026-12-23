# better-code

better-code provides agent skills for adding quality gates, CI and review instructions to an existing TypeScript, Go or Python repository. The gates run locally and in CI. The agent points reviewers to high-risk changes by file and function.

You choose how to plan, write and review code. better-code works alongside workflow skills such as Superpowers. The checks, CI and `AGENTS.md` stay in the repository and keep working without the skill.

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

   The agent makes no edits. It tells you whether each control is present, missing or weaker than described. The report includes file and line references. It also says what the missing checks would find today, such as known vulnerabilities. Here's an [example](docs/example.md).

3. **Adopt the controls you want.** Commit or stash your work and create a branch, because setup edits your files. Ask for a single gate or the full set.

   > Use better-code-typescript to add quality gates, CI and review instructions to this repository.

   To decide each [user decision](#decisions-you-make) yourself, add "Check with me before changing anything."

4. **[Review the result](#review-the-result).** Check the diff, answer any outstanding questions, run the project's check command and review CI.

5. **Ask what could go wrong in your app (optional).** The checks mostly guard new changes. This question asks the agent to look for dangers in the code you already have. You don't need the skill for it.

   > What could go wrong in this app that would cost me money, lose data or let the wrong person in? Look through the code and tell me the worst ones, in words I can understand. I can't read code. Don't change anything.

   We've tried it on one app so far. The answer can be wrong or miss something. Before the agent fixes a problem, ask it for a test that shows the problem.

### Recommended baseline models

Use a stronger model at medium or high effort to audit the repository and set up the checks. Smaller models or `auto` tiers might skip the skill or stop halfway. Once you commit `AGENTS.md` and the check command, a cheaper model can do everyday work under those checks without the skill.

So far we've tested two models in Codex, one for each kind of work:

| Work | Model and effort | Result |
|---|---|---|
| Setup in TypeScript, Go and Python | `gpt-6.3-astra`, medium | In all 36 setups, the project's check stopped every bad change on our list: 13 for TypeScript, 14 for Go and for Python |
| Everyday work in one TypeScript app | `gpt-6-luna`, xhigh, supervised | [Met all our criteria](docs/results.md#everyday-work-with-gpt-6-luna) in six of six runs, and in two of three at high effort |

When supervising `gpt-6-luna`, review each diff and handoff. Run the project's full check yourself before merging.

We haven't tried other agents or models since we rewrote the skills, or everyday work in a Go or Python project. See [Results](docs/results.md) for what we've found so far. To test another model, follow [Checking a new model](docs/evals/new-model.md).

## What changes during adoption

The agent runs your checks first and reports existing failures. It keeps your toolchain, package manager, versions, commands, CI system, job IDs and instruction files. If `check` already does something else, the agent gives the gates a separate command.

The skill says what the checks must catch. The agent builds the checks, using your tools first, and aims to add fewer than 500 lines, not counting lock files and lists of old findings. It records existing findings, so only new ones and secrets still in a file fail the check. `AGENTS.md` grows by 300 words at most.

### Decisions you make

These decisions are yours. The agent does not make them for you.

- Change a version. The only exception is a patch release that fixes an advisory and passes the tests.
- Add a second linter, type checker or compiler.
- Reverse a deliberate choice, such as ignoring a file, or change how the project deploys.
- Fix an advisory that needs more than a patch release. Until you decide, the agent accepts it and lists the upgrade.
- Fix old findings or bugs in existing code.
- Rewrite Git history, for example to remove a leaked secret.

How it handles them depends on your request:

- **You say you're there to answer**, for example "check with me": it asks about each one before changing anything, recommends keeping the project's choice and waits for your answer.
- **You don't**: it keeps the project's choices and carries on.

Its report lists what you still need to decide and what the agent kept for now.

## Review the result

Read the agent's report before merging. It should cover:

- **Gates:** each check, its status and the evidence.
- **Adoption:** earlier failures, accepted and outstanding findings, code changes and decisions.
- **Still at risk:** in plain words, where a mistake could cost money, lose data or let the wrong person in, or `none`. It can also offer one extra check. Say yes if you want it. This is what the agent noticed along the way, not a review of your code. To look further, [ask what could go wrong](#quick-start).

On later changes, `AGENTS.md` asks the agent to end its report with a `High-risk:` list. The list names code that needs close review, such as rounding, time zones or concurrent writes.

| Gate status | Meaning |
|---|---|
| `proven` | The agent showed the gate failing on a deliberate violation. |
| `not run` | The gate could not run here. Check the reason and verify it in CI. |
| `not available` | The project's choices, such as its versions, can't support this gate. The agent leaves it out and says what it needs and what goes unchecked. |

Review the flagged changes and rotate any secrets found in Git history. A repository admin must require the listed jobs on the default branch before they can block merges.

## Install

Choose the skill for your language and one installation method. For a full clone with the test scripts and evaluations, see [Contributing](docs/contributing.md).

| Skill | Role | Supported stacks |
|---|---|---|
| [`better-code-typescript`](skills/better-code-typescript/SKILL.md) | Primary — TypeScript and Node.js services and CLIs | Your package manager, linter and test runner. The agent picks what's missing. |
| [`better-code-go`](skills/better-code-go/SKILL.md) | Go services and CLIs | Go modules, with your task runner and linter. The agent picks what's missing. |
| [`better-code-python`](skills/better-code-python/SKILL.md) | Python services and CLIs | Your package manager, linter and test runner. The agent picks what's missing. |

Any agent that reads `SKILL.md` can load them. See [Recommended baseline models](#recommended-baseline-models) for what we've tested.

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

The agent adds gates to your check command and runs the same checks in CI.

Setup needs network access to fetch packages and tools. No skill requires Docker. The agent uses no local database, container or other service unless you allow it. If a gate needs a service you haven't authorised, verify it in CI.

The check command must catch each of these and name the file or package at fault:

| | TypeScript | Go | Python |
|---|---|---|---|
| Broken code | Type errors and failing tests | Compile errors, `go vet` findings, failing tests and files `gofmt` would change | Type errors and failing tests |
| Ignored errors | Errors the code ignores and promises it doesn't await | Errors the code ignores | Errors the code ignores and coroutines it doesn't await |
| Data races | – | Races in code a test runs | – |
| New or changed code without tests | In each file, tests must run 80% of the changed lines and branches | In each file, tests must run 80% of the changed statements | In each file, tests must run 80% of the changed lines |
| Skipped tests | Skipped or focused tests | Skipped tests | Skipped tests and tests marked to fail |
| Secrets | In Git history or in any file Git doesn't ignore | The same | The same |
| Known vulnerabilities | Moderate or worse in what ships, high or worse in everything else | Those the code can reach, in a dependency or in Go itself | Any, in every package the project installs |
| Checks that couldn't run | Such as when a tool is missing. CI must fail. On your machine, the command may print `not run` instead | The same | The same |

Total coverage can't fall below its level at setup. During setup, the agent makes each bad change, sees the command fail and undoes it.

Everyone who runs the command needs the tools it uses. CI installs its own copies. Our test setups needed:

- **TypeScript:** [gitleaks](https://github.com/gitleaks/gitleaks#installing) for the secret scan. The command failed on a machine without it.
- **Go:** Python 3.9 or later, because the agent wrote the checks in Python. Most also needed gitleaks, [golangci-lint](https://golangci-lint.run/docs/welcome/install/) and [govulncheck](https://pkg.go.dev/golang.org/x/vuln/cmd/govulncheck). Use the versions CI installs.
- **Python:** gitleaks. The command failed without it in six of seven setups. The other prints `not run` for the secret scan until you download it. Both setups of the new project also needed [uv](https://docs.astral.sh/uv/).

### New projects

> Create a Go room-booking service with better-code-go, including tests, quality gates and CI.

New projects use `make check` for Go and Python or `npm run check` for TypeScript, with GitHub Actions and Dependabot.

## Report a problem

[Open an issue](https://github.com/jlimty/better-code/issues/new?template=problem.md) with the skill, agent, model and request you used. Describe what the agent changed or reported incorrectly. Include its final message if you can share it.

Leave out secrets and private code. Describe the language, package manager, test runner and CI system instead.

See [Contributing](docs/contributing.md) to change a skill or run evaluations.
