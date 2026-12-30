# better-code

better-code is for projects where AI agents write the code. A skill is an instruction file your agent reads to set up automatic checks called gates. Choose the skill for [TypeScript](skills/better-code-typescript/SKILL.md), [Go](skills/better-code-go/SKILL.md) or [Python](skills/better-code-python/SKILL.md).

A gate fails when a change breaks a test, hides an error, leaks a secret or adds too much code that tests don’t run.

Three things stay in your project and work without the skill.

- **One command** such as `npm run check` or `make check` runs every gate and lists failures.
- **A continuous integration (CI) job** runs the same gates on every pull request (a proposed change).
- **Rules for agents** tell them to test each change in behaviour, run the command after the last edit and never weaken a gate.

<p align="center">
  <picture>
    <source media="(prefers-color-scheme: dark)" srcset="docs/assets/concept-dark.svg" />
    <source media="(prefers-color-scheme: light)" srcset="docs/assets/concept-light.svg" />
    <img alt="An audit reports gaps without changing files. Setup leaves a check command, CI and AGENTS.md. Later changes go through the gates and human review. A failed check sends the change back. You read high-risk code line by line and decide whether to merge." src="docs/assets/concept-light.svg" width="700" />
  </picture>
</p>

[Just one more rule](https://jlimty.github.io/better-code/) tells how we got here: what we tried, what went wrong and why each skill is now a single file.

## The gates

The agent uses your tools first. The table shows examples from our setups.

| Gate | What it catches | TypeScript | Go | Python |
|---|---|---|---|---|
| Types | The wrong kind of value, such as text instead of a number | `tsc` | Go compiler, `go vet` | mypy or basedpyright |
| Tests | Failed or skipped tests | Vitest | `go test` | pytest |
| Coverage | Tests run too little of the new or changed code in a file | Vitest, 80% of changed lines and 80% of the `if`/`else` paths in them | `go test`, 80% of changed statements | coverage.py, 80% of changed lines |
| Ignored errors | Code that hides a failure | oxlint or ESLint | golangci-lint | Ruff |
| Secrets | Passwords or keys of the kinds the scanner knows, in Git history or files Git doesn’t ignore | gitleaks | gitleaks | gitleaks |
| Dependencies | Known security problems in packages | `npm audit` or `pnpm audit`, moderate or worse in what ships, high or worse elsewhere | govulncheck, problems your code can reach, including in Go itself | pip-audit or `uv audit`, any severity |
| Data races | During a test, one part of the code changes data while another uses it without a lock | – | `go test -race` | – |
| Formatting | Files your formatting tool would change | Yours, if present | `gofmt` | Yours, if present |

## Your part

- **Review every change.** The gates can’t tell whether the code does what you asked. Try the change in your app.
- **If your app deals with money, private data, passwords or keys, have a developer confirm that only the right people can reach them.** The skills don’t look for dangers already in your app’s code, so passing gates don’t mean the app is safe.
- **Ask for the old problems in the report to be fixed.** They are still in your app. Start with packages that have known security problems.
- **Inspect changes to the gates**, including scripts, settings and CI. Look for new comments that switch rules off, such as `eslint-disable`, `noqa` or `nolint`. Each must name one rule and give a reason.
- **[Make the CI job required](https://docs.github.com/en/repositories/configuring-branches-and-merges-in-your-repository/managing-rulesets/creating-rulesets-for-a-repository)** on the main branch so a failed check blocks a merge. On GitHub, an admin does this.

## Quick start

[Install the skill](#install) and open your agent in the project folder. For Go or Python, replace `better-code-typescript` with `better-code-go` or `better-code-python`.

### Audit an existing project

> Use better-code-typescript to audit this repository's quality gates, CI and review instructions. Don't change anything.

Keep your agent’s permission prompts on. The [audit report](docs/example.md) identifies weak checks and says what missing ones would find today.

If you can’t read code, type this in the same chat when the audit is done:

> I own this app and I can't read code. In a few sentences, what does this report mean for me, what didn't it check, and what should I ask for first?

### Set up the gates

Save your work in Git and create a branch first. You can ask for one gate or the full set.

> Use better-code-typescript to add quality gates, CI and review instructions to this repository.

To have the agent wait for your [decisions](#decisions-you-make), add “Check with me before changing anything.” Otherwise it keeps your project’s choices and lists open questions in [the report](#read-the-report).

Install [the tools you need](#what-you-need). Run the command in the agent’s instructions and check the CI result.

### Start a new project

> Create a Go room-booking service with better-code-go, including tests, quality gates and CI.

## Recommended models

| Work | Recommended | Also did well |
|---|---|---|
| Setup | `gpt-6.3-astra`, medium effort | `claude-opus-5-6`, medium effort. Gemini Neon High |
| Everyday work, with a developer reviewing | `gpt-6-luna`, extra-high (`xhigh`) effort | `claude-haiku-5-5`, high effort. Gemini Hydrogen High. DeepSeek Flash |

We recommend the two we’ve tested most. See [the results](docs/results.md) for all of them.

[Check another model](docs/evals/new-model.md).

## Files setup adds or changes

In an existing project, the skill tells the agent to add gates without changing what your code does. If `check` already does something else, the agent uses another name such as `gates`.

| Example file | New or changed | Contents |
|---|---|---|
| `package.json` or `Makefile` | Changed | The check command |
| `scripts/check.mjs` | New | Code that runs the gates |
| `scripts/findings.json` | New | A count of existing problems for each rule in each file. The gate fails if any count rises |
| `vitest.config.ts` or `pyproject.toml` | New or changed | Settings for the gates |
| A file in `.github/workflows/` | New or changed | The CI job on GitHub |
| `.github/dependabot.yml` | New | Instructions for GitHub to propose package updates |
| `AGENTS.md`, `CLAUDE.md` or both | New or changed | Rules for agents or a link to them |
| A note in `docs/adr/` or with other project decisions | New | Decisions later work depends on |
| `package.json`, `pyproject.toml` or `go.mod` and the lock file | Changed | Tools for the gates or security updates |
| `concurrent_test.go` | New or changed | A test for lost updates when requests change the same data at once |
| Optional files such as `README.md`, `.gitignore`, a pull request template or `CODEOWNERS` | New or changed | How to run checks, which files Git ignores or who reviews changes |

### What you need

Setup needs network access to fetch tools and packages. Install the tools your command uses, matching the versions in CI.

- **All three languages** used [gitleaks](https://github.com/gitleaks/gitleaks#installing) in our setups. On a Mac, run `brew install gitleaks`.
- **Go** setups used Python 3.9 or later for the check script. Most also needed [golangci-lint](https://golangci-lint.run/docs/welcome/install/) and [govulncheck](https://pkg.go.dev/golang.org/x/vuln/cmd/govulncheck).
- **New Python projects** also used [uv](https://docs.astral.sh/uv/).

### Decisions you make

In an existing project, you decide whether to make these changes.

- Change tools, ignored files or how you release the app.
- Change versions. The agent applies a patch release if it fixes a known security problem and passes the tests. Otherwise it lets that problem through and reports the upgrade you need.
- Add a second linter (a tool that spots code mistakes) in any of the three languages.
- In Python, add a second type checker.
- In TypeScript, add another language, compiler or runtime. A linter can include its own compiler.
- Fix existing bugs or recorded problems. When you fix a recorded problem, ask the agent to lower the count too.
- Rewrite Git history, for example to remove a leaked key.

## Read the report

Check what failed before setup, which problems the agent recorded and what code it changed.

| Gate status | What to look for |
|---|---|
| `proven` | The agent tried a bad change and saw the gate fail. Ask what changed and what failed if the report omits either. |
| `not run` | The agent set up the gate but couldn’t run it here. Check the reason and the CI result. |
| `not available` | The project can’t support the gate. Check what it needs and what goes unchecked. |

Near the end of the setup report, `Can still go wrong:` lists ways an undetected mistake could cost money, lose data or let the wrong person in. If the agent saw no such risk, it writes `none`. You decide whether to add the extra check it offers.

The report ends with `Not checked:`. Setup didn’t look for dangers already in your app’s code, and any old problems it recorded are still there. [Your part](#your-part) says what to do about both.

Replace any password or key the agent finds, even in Git history. Remove it from current files too.

On later changes, `High-risk:` lists files and functions to read line by line, or says `none`. If you can’t read code, ask a developer to review them.

## Works alongside workflow skills

Skills like [Superpowers](https://github.com/obra/superpowers) guide how an agent works, such as planning, writing tests first and reviewing. better-code sets up the checks the agent’s work has to pass. You can use both.

We [tested six models with Superpowers turned on](docs/results.md#with-superpowers) and saw no conflict. Superpowers may ask you to approve a design before the agent builds anything. Reply and it carries on.

## Install

Your agent needs only the `SKILL.md` file for your language.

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

**Other agents via Skills CLI (requires Node.js)**

```sh
npx skills add jlimty/better-code
```

### Manual install

Set `skill` for your language and `dest` for [your agent](#skills-folder-by-agent).

```sh
git clone --filter=blob:none --sparse https://github.com/jlimty/better-code.git ~/GitHub/better-code
cd ~/GitHub/better-code && git sparse-checkout set skills
skill=better-code-typescript
dest=~/.agents/skills
mkdir -p "$dest"
ln -s ~/GitHub/better-code/skills/"$skill" "$dest/$skill"
```

Run `git pull` in the clone to update the linked skill. For a team, copy `skills/<skill>` into the project skills folder and commit it.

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

Here’s how to call the Go skill by name.

- `/better-code-go` in Claude Code, Copilot or Antigravity
- `/better-code:better-code-go` with the Claude Code plugin
- `$better-code-go` in Codex

If your agent can’t load skills, ask it to read and apply the file directly.

## Report a problem

[Open an issue](https://github.com/jlimty/better-code/issues/new?template=problem.md) with the skill, agent, model and request. Describe what the agent changed or reported incorrectly. Leave out secrets and private code.

[Contributing](docs/contributing.md) covers changing skills and running evaluations.
