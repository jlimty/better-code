# better-code

better-code is for projects where AI agents write the code. It's a set of skills, which are instruction files that your coding agent reads. There's one each for TypeScript, Go and Python. They tell the agent how to set up automatic checks, called gates. A gate fails when a change breaks a test, hides an error, leaks a secret or adds too much untested code.

You use a skill once, for the setup. It adds three main things:

- **One check command**, such as `npm run check` or `make check`. It runs the [gates](#the-gates), even after one fails, and says which ones failed and where.
- **A CI job** (continuous integration). Your Git host, such as GitHub, then runs the same gates on every pull request.
- **Rules for agents**, usually in `AGENTS.md`, a file that coding agents read before they start. They tell the agent to run the command after its last edit, never weaken a gate, test every change in behaviour and list the code a person must read line by line.

These stay in your repository and work without the skill. From then on they're yours to maintain, and a newer version of the skill doesn't change them. See [which files setup adds or changes](#files-setup-adds-or-changes).

<p align="center">
  <picture>
    <source media="(prefers-color-scheme: dark)" srcset="docs/assets/concept-dark.svg" />
    <source media="(prefers-color-scheme: light)" srcset="docs/assets/concept-light.svg" />
    <img alt="better-code audits a repository, or sets up a check command, CI and AGENTS.md that stay without the skill. For every later change the gates run. A person should review it, read high-risk code line by line and decide whether to merge. A failed check sends the change back." src="docs/assets/concept-light.svg" width="700" />
  </picture>
</p>

The picture shows the intended path. GitHub doesn't enforce it until [an admin sets that up](#the-gates).

## The gates

The agent uses your project's own tools first. The table names the ones it used in our test setups.

| Gate | What it catches | TypeScript | Go | Python |
|---|---|---|---|---|
| **Types** | The wrong kind of value, such as text where a number belongs | `tsc` | Go compiler, `go vet` | mypy or basedpyright |
| **Tests** | A failing test, or one marked to be skipped | Vitest | `go test` | pytest |
| **Coverage** | New or changed code that tests don't run. The limit counts for each file | Tests must run 80% of the changed lines, and 80% of the `if`/`else` paths in them | 80% of the changed statements | 80% of the changed lines |
| **Ignored errors** | Code that ignores an error, so nobody finds out that something failed | oxlint or ESLint. Also a missing `await` | golangci-lint | Ruff. Also a missing `await` |
| **Secrets** | Passwords and keys in Git history or in any file Git doesn't ignore | gitleaks | gitleaks | gitleaks |
| **Dependencies** | Packages with a known security problem, including one that becomes known later | `npm audit` or `pnpm audit`. Fails on problems rated moderate or higher in packages your app runs with, and high in dev tools | govulncheck. Only problems in code that yours calls | pip-audit or `uv audit`. Problems of any severity |
| **Data races** | Code that changes data while other code uses it, without a lock | – | `go test -race`, in code a test runs | – |
| **Formatting** | Files your formatter would change | Yours, if you have one | `gofmt` | Yours, if you have one |

What the gates don't do:

- **They don't prove that a change is right.** They can miss problems, so a person still has to review it.
- **They don't block a merge by themselves.** On GitHub, an admin (you, if it's your repository) has to make the CI job required on the main branch. [GitHub explains how](https://docs.github.com/en/repositories/configuring-branches-and-merges-in-your-repository/managing-rulesets/creating-rulesets-for-a-repository). In a team, require a review too. A private repository needs a paid GitHub plan for this.
- **They don't stop an agent from weakening them.** `AGENTS.md` forbids it, but your review has to catch it. Read changes to the check script, its settings and CI first.

How they work:

- **The agent tests the gates during setup.** For each one, it makes a bad change, sees the command fail and undoes the change. Its report lists any gate it couldn't test.
- **Old problems don't block you, with two exceptions.** In an existing project, the agent records how many problems of each kind each file has. The command fails if a file gets more, but not if you fix one and add another of the same kind. The exceptions are a password or key that's still in a file, which fails until you remove it, and a file with an old problem, which can fail when you move it. Total coverage can't drop below its level at setup.
- **A gate that can't run fails in CI**, for example when a tool is missing. On your machine it depends on the setup: the command fails too, or it passes and prints `not run`.

## Quick start

1. **[Install the skill](#install)** for your agent. The prompts below use `better-code-typescript`. For Go or Python, substitute `better-code-go` or `better-code-python`. Open your agent in the project folder.

2. **Audit the repository (optional).**

   > Use better-code-typescript to audit this repository's quality gates, CI and review instructions. Don't change anything.

   The skill tells the agent to leave your project unchanged. Don't switch off your agent's sandbox or permission prompts. They limit what it can do on your machine. Its report says which gates and rules you have, which are missing and which are too weak, with file and line references. It also says what the missing gates would find today, such as known vulnerabilities. Here's an [example](docs/example.md).

3. **Set up the gates.** Commit or stash your work and create a branch first, because setup edits your files. Ask for the full set, as below, or for a single gate.

   > Use better-code-typescript to add quality gates, CI and review instructions to this repository.

   The agent keeps your project's choices and lists the open [decisions](#decisions-you-make) in its report. If you'd rather decide first, add "Check with me before changing anything."

4. **[Review the result](#review-the-result).** Read the agent's report and the changes, and answer its open questions. Install [the tools you need](#what-you-need), run the check command, such as `npm run check`, and look at CI.

5. **Ask what could go wrong in your app (optional).** The gates mostly guard new changes. To look for dangers in the code you already have, ask this. It's worded for people who can't read code, and you don't need the skill for it.

   > What could go wrong in this app that would cost me money, lose data or let the wrong person in? Look through the code and tell me the worst ones, in words I can understand. I can't read code. Don't change anything.

   We've tried it on one app so far. The answer can be wrong or miss something. Before the agent fixes a problem, ask it for a test that shows the problem.

### New projects

Ask for the project and its gates together:

> Create a Go room-booking service with better-code-go, including tests, quality gates and CI.

New projects use `make check` for Go and Python or `npm run check` for TypeScript. On GitHub they also get a CI workflow and Dependabot, which opens pull requests to update your packages.

### Recommended baseline models

Use a strong model for the audit and the setup, such as the one we tested. The everyday work after that doesn't need the skill, and a cheaper model may be enough.

So far we've tested two models in Codex, one for each kind of work:

| Work | Model | Result |
|---|---|---|
| Setup in TypeScript, Go and Python | `gpt-6.3-astra`, medium effort | In all 38 setups, the check command stopped [every bad change on our list](docs/contributing.md#plant-bad-changes). The list has 13 for TypeScript, and 14 each for Go and Python. In the latest setups, 148 of 151 harmless changes passed, and [we know why three didn't](docs/results.md#what-can-still-go-wrong) |
| Everyday work in one TypeScript app | `gpt-6-luna`, extra-high (`xhigh`) effort, supervised | [Met all six criteria](docs/results.md#everyday-work-with-gpt-6-luna) in six of six runs. At high effort, it did in two of three |

When you supervise `gpt-6-luna`, read every change and its final report. Run the check command yourself before merging.

Since we rewrote the skills, we haven't tried other agents or models, or everyday work after a Go or Python setup. See [Results](docs/results.md) for all our runs. To test another model, follow [Checking a new model](docs/evals/new-model.md).

## What setup changes

The agent runs your checks first and reports existing failures. It keeps your tools, CI system, job names, deploy settings and instructions. If your `check` command already runs your tests, the agent usually extends it. If it does something different, the agent leaves it alone and gives the new command another name, such as `gates`. `AGENTS.md` says what to run.

### Files setup adds or changes

The agent is told not to change what your code does. When we set up existing projects, it never touched the application code itself. This is what it added or changed. File names vary.

| File | New or changed | What's in it |
|---|---|---|
| `package.json` or `Makefile` | Changed | The check command |
| A script, such as `scripts/check.mjs` | New | The code that runs the gates |
| A list, such as `scripts/findings.json` | New | The problems you already have, so they don't fail the check |
| Tool settings, such as `vitest.config.ts` or `pyproject.toml` | New or changed | The settings the gates need, such as lint rules for ignored errors and missing `await`. In [both projects that already used ESLint](docs/results.md#projects-that-already-use-eslint), all their own rules stayed on |
| A workflow in `.github/workflows/` | New or changed | The CI job that runs the command on every pull request. In a workflow you already have, the command usually replaces the steps it covers, such as the tests |
| `.github/dependabot.yml` | New | Turns on Dependabot, GitHub's tool that opens weekly pull requests to update your packages |
| `AGENTS.md`, `CLAUDE.md` or both | New or changed | The rules for agents. Setup adds 300 words at most and keeps all your own lines |
| A note, such as `docs/adr/001-review.md` | New | What the agent decided, and what you still need to set up on GitHub |
| Dependencies in `package.json`, `pyproject.toml` or `go.mod`, and the lock file | Changed | The tools the gates use (TypeScript and Python), and patch releases that fix known vulnerabilities |
| A test file, such as `concurrent_test.go` | New or changed | A test that changes the same data many times at once and checks that nothing gets lost. The agent may add one if several people can change the same data in your app. If your code fails it, the agent tells you about the bug and leaves the test out of the check command until you decide |
| Extras: `README.md`, `.gitignore`, a pull request template, `CODEOWNERS` (who reviews which files) or a branch rule you can import on GitHub | New or changed | How to run the command, what Git ignores, and what a review needs. The skills don't ask for these, but the agent often adds some. Delete what you don't want |

Expect changes to about 15 files and fewer than 500 new lines, not counting lock files and lists of old problems. On GitHub, the agent pins each action it adds to a commit. In nearly all our setups, it also gave the workflow read-only access to the repository.

### What you need

Setup needs network access to fetch packages and tools, but not Docker. The agent uses no local database, container or other service unless you allow it. If a gate needs one you haven't allowed, check its result in CI.

Everyone who runs the command needs the tools it uses. CI installs its own copies. Our test setups needed:

- **TypeScript:** [gitleaks](https://github.com/gitleaks/gitleaks#installing) for the secret scan. On a Mac, run `brew install gitleaks`. The command failed on a machine without it.
- **Go:** Python 3.9 or later, because the agent wrote the checks in Python. Most also needed gitleaks, [golangci-lint](https://golangci-lint.run/docs/welcome/install/) and [govulncheck](https://pkg.go.dev/golang.org/x/vuln/cmd/govulncheck). Use the versions CI installs.
- **Python:** gitleaks. The command failed without it in six of seven setups. The other prints `not run` for the secret scan until you download it. New Python projects also needed [uv](https://docs.astral.sh/uv/).

### Decisions you make

These decisions stay yours:

- Change a version. The only exception is a patch release, such as 1.2.3 to 1.2.4, that fixes a known vulnerability and passes the tests.
- Add a second linter, type checker or compiler.
- Reverse a deliberate choice, such as ignoring a file, or change how the project deploys.
- Fix a known vulnerability that needs more than a patch release. Until you decide, the gate lets this one pass and the report lists the upgrade.
- Fix old findings or bugs in existing code.
- Rewrite Git history, for example to remove a leaked secret.

How the agent handles them depends on your request:

- **You say you're there to answer**, for example "check with me": it asks about each one before changing anything, recommends keeping the project's choice and waits for your answer.
- **You don't**: it keeps things as they are, carries on and lists the decision in its report.

## Review the result

Read the agent's report before merging. It should cover:

- **Each gate:** its status and the evidence.
- **What the agent found and changed:** checks that failed before setup, the old problems it recorded, any of your own code it touched, and the decisions left to you.
- **Still at risk:** in plain words, where a mistake could cost money, lose data or let the wrong person in, or `none`. It can also offer one extra check that would catch the problem. Say yes if you want it. This is what the agent noticed along the way, not a review of your code. To look further, [ask what could go wrong](#quick-start).

On later changes, `AGENTS.md` asks the agent to end its report with a `High-risk:` list. The list names code that needs close review, such as rounding, time zones or concurrent writes.

| Gate status | Meaning |
|---|---|
| `proven` | The agent made a bad change and saw the gate fail. |
| `not run` | The gate could not run here. Check the reason and verify it in CI. |
| `not available` | The project's choices, such as its versions, can't support this gate. The agent leaves it out and says what it needs and what goes unchecked. |

Replace any password or key the agent found, even if it's only in Git history. It has leaked.

## Install

Choose the skill for your language, then find your agent below. If it isn't there, use the Skills CLI.

| Skill | For |
|---|---|
| [`better-code-typescript`](skills/better-code-typescript/SKILL.md) | TypeScript and Node.js services and command-line tools |
| [`better-code-go`](skills/better-code-go/SKILL.md) | Go services and command-line tools |
| [`better-code-python`](skills/better-code-python/SKILL.md) | Python services and command-line tools |

Each skill is a single `SKILL.md` file, and that's all your agent needs. Any agent that supports those files should be able to load it, but with the current skills we've only [tested Codex](#recommended-baseline-models).

A plugin install may also download the rest of this repository, such as our evaluations and scripts. The skills don't use them, and setup doesn't copy them into your project.

### Install for your agent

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

**Any other agent: Skills CLI (requires Node.js)**

It asks which skills you want and which agents to install them for.

```sh
npx skills add jlimty/better-code
```

### Manual install

These commands leave out our evaluations and scripts. They put a link to the skill in your agent's skills folder, so running `git pull` in `~/GitHub/better-code` updates it. Set `skill` and `dest` for your language and [agent](#skills-folder-by-agent).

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

## Report a problem

[Open an issue](https://github.com/jlimty/better-code/issues/new?template=problem.md) with the skill, agent, model and request you used. Describe what the agent changed or reported incorrectly. Include its final message if you can share it.

Leave out secrets and private code. Describe the language, package manager, test runner and CI system instead.

See [Contributing](docs/contributing.md) to change a skill or run evaluations.
