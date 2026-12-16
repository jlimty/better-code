# better-code

better-code provides agent skills for adding checks and review instructions to an existing Go, Python or TypeScript repository. The checks enforce repeatable rules locally and in CI. The agent points reviewers to high-risk changes by file and line or by function.

For example, suppose rule `BOOK-3` forbids overlapping bookings. The `rules` gate fails if no test carries that ID in its name. It can't tell whether the test actually checks for overlaps. Reviewing the logic is still up to you.

You choose how to plan, write and review code. better-code works alongside workflow skills such as Superpowers. The checks, CI, `AGENTS.md` and decision records stay in the repository and keep working when better-code isn't loaded.

## Quick start

1. [Install the skill](#install) for your language and agent.
2. In your project, commit or stash your work.
3. Create a branch.
4. Ask the agent to audit the project first.

   *"Use better-code-typescript to audit this repository's quality gates, CI and review instructions. Don't change anything."*

5. Read the audit report.
6. Ask the agent to make the changes.

   *"Use better-code-typescript to add quality gates, CI and review instructions to this repository."*

7. [Review the result](#review-the-result).
8. Tell the agent what you chose for each decision it lists.
9. Run your check command.

If something goes wrong, [report it](#report-a-problem).

## Adopting better-code

Commit or stash your work and start a branch. Setup edits the working tree and can commit changes in steps. After [installing the skill](#install), open your agent in the project folder. Here's a request for a Go repository.

> Use better-code-go to add quality gates, CI and review instructions to this repository.

You can also ask for just one gate.

### Start with an audit

You can ask for an audit before you make any changes. This step is optional.

> Use better-code-go to audit this repository's quality gates, CI and review instructions. Don't change anything.

The agent makes no edits. For each control, it tells you whether the control is present, missing or weaker than described. The report includes file and line references.

An audit takes much less time than setting up better-code. Read the report. Then ask the agent to make all the changes or just the ones you want.

The skills offer advice. Your project's conventions take precedence. The agent runs your checks first and reports existing failures. It keeps your toolchain, package manager, versions, commands, CI system, job names and instruction files. If your versions can't run a gate, the agent reports it as `not available`.

The agent adds rule IDs to your spec and uses your decision record format. Coverage minimums start at measured levels and only rise. See the [adoption rules](shared/blocks/adoption.md) for how each gate handles existing findings.

### Decisions you make

The agent recommends keeping the project's own choices. It asks you before it takes any of these steps.

- Change a version, except for a patch that fixes an advisory and passes the tests.
- Reverse a deliberate choice, such as ignoring a file.
- Choose the spec when several documents could qualify or the current one is uncommitted.
- Accept an advisory instead of fixing it.

If you tell the agent not to ask or you're unavailable, it keeps your project's choice every time and lists each of these in its report as a decision waiting for you, with what goes unchecked until you decide.

## Skills

| Skill | Role | Supported stacks (new-project defaults first) |
|---|---|---|
| [`better-code-typescript`](skills/better-code-typescript/SKILL.md) | Primary — TypeScript and Node.js services and CLIs | npm, pnpm, Yarn, Bun · ESLint (TS ≤ 6) or oxlint (TS 7+) · Vitest · StrykerJS |
| [`better-code-go`](skills/better-code-go/SKILL.md) | Go services and CLIs | Go modules (`go tool`) · golangci-lint · `go test -race` · govulncheck · Gremlins |
| [`better-code-python`](skills/better-code-python/SKILL.md) | Python services and CLIs | uv, Poetry, PDM, pip · Ruff · mypy · pytest · pip-audit · mutmut |

Works with any agent that reads `SKILL.md` (Claude Code, Codex, Copilot, Antigravity, DeepSeek Harness, Muse Code). Model tier matters more than the harness: frontier models follow the full contract reliably, while smaller or `auto` tiers (such as Copilot `auto`, `gpt-6.1-terra`, `muse-spark-1.3`, or lower effort) often skip gates or proofs. See [tested models and misses](docs/results.md) and the [evaluation design](docs/evals/design.md).

## Install

Most users only need the skills (not the repository's evaluation suite or test scripts). Pick whichever method fits your setup.

### Plugin or CLI install (recommended)

This repository includes `.claude-plugin/marketplace.json` and `.claude-plugin/plugin.json`, so plugin-capable agents can add it straight from GitHub:

- **Claude Desktop / Claude Code UI:** **Customize → Plugins → Add via repo** → `jlimty/better-code` → install `better-code`.
- **Claude Code CLI:**
  ```sh
  # One step (Claude Code 2.1.275+):
  /plugin install better-code --marketplace jlimty/better-code

  # Or two steps:
  /plugin marketplace add jlimty/better-code
  /plugin install better-code@better-code
  ```
- **Codex:**
  ```sh
  codex plugin marketplace add jlimty/better-code
  codex plugin add better-code@better-code
  ```
- **GitHub Copilot CLI:**
  ```sh
  copilot plugin marketplace add jlimty/better-code
  copilot plugin install better-code@better-code
  ```
- **Any agent via the Skills CLI (requires Node.js):**
  ```sh
  npx skills add jlimty/better-code
  ```
  Lets you pick individual skills and target agents interactively; installs only `skills/`.

### Manual install (Git only, or shared team install)

Use a sparse checkout so only `skills/` is checked out (no `evals/` or repo scripts). For a personal install, link the skill folder so `git pull` updates it. Change `skill` and `dest` for your language and agent:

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

Agents can load the skill from a plain request. To invoke one directly, use `/better-code-go` (or `/better-code:better-code-go` when installed as a Claude Code plugin) in Claude Code, Copilot or Antigravity, or `$better-code-go` in Codex. If your agent can't load skills, ask it to read and apply `~/GitHub/better-code/skills/better-code-go/SKILL.md`.

**Developing skills or running evaluations?** Do a full clone (`git clone https://github.com/jlimty/better-code.git`) so you get `shared/`, `scripts/` and `evals/`, then see [Contributing](docs/contributing.md).

## What runs

The agent adds gates to your check command and runs the same checks in CI. Critical modules have their own coverage targets. Mutation testing starts as a report-only CI job.

Setup needs network access to fetch packages and tools. No skill needs Docker. The agent asks before using a local database, container runtime or other service. If a gate needs a service you haven't authorised, verify it in CI.

The `secrets` gate scans Git history and the working tree. Go builds gitleaks from a pinned module. Python and TypeScript download a pinned gitleaks release and check its SHA-256. A checksum mismatch fails the gate. If the download is unavailable, they look for `gitleaks` on `PATH`. If neither is available, the gate reports `not run` locally and fails in CI.

### Gates by language

The `rules` row lists the tests that don't count towards rule coverage.

| Gate | What it catches | Go | Python | TypeScript |
|---|---|---|---|---|
| Format and lint | Formatting issues and swallowed errors | gofmt, golangci-lint with `errcheck`, `errorlint`, `contextcheck` | Ruff format, `BLE`, `PGH`, ban on `contextlib.suppress` | Formatter, ESLint `strictTypeChecked`, SonarJS and error rules (oxlint on TypeScript 7) |
| Types | Type errors | Go compiler | `mypy --strict` | `tsc` with `strict` |
| Tests and coverage | Regressions and low coverage | `go test -race` | pytest | Vitest |
| `rules` | Rules without tests and unknown IDs | First statement is `t.Skip` | `@pytest.mark.skip` | `it.skip`, `it.todo` |
| Concurrency | Races and deadlocks | `go test -race` for data races | 20 runs against the real store for concurrent writers | 20 runs against the real store for concurrent writers |
| Supply chain | Vulnerable dependencies | govulncheck | pip-audit with locked hashes | `npm audit` at moderate for runtime, high for all, plus `npm audit signatures` |
| `secrets` | Keys and tokens in Git history and the working tree | gitleaks | Pinned gitleaks release, checksum-verified | Pinned gitleaks release, checksum-verified |
| Mutation | Tests that miss changes to logic | Gremlins | mutmut | StrykerJS |

### New projects

> Create a Go room-booking service with better-code-go, including tests, quality gates and CI.

New projects use `make check` for Go and Python or `npm run check` for TypeScript, with GitHub Actions and Dependabot.

## Review the result

Read the agent's report before merging.

- **Adoption** lists prior failures, starting thresholds, accepted and outstanding findings, code changes, decisions and gaps in the spec.
- **Gates** lists each check and the evidence for its status.
- **High-risk** points to code to read closely, such as rounding, time zones or concurrent writes.
- **Review log** summarises mistakes and how to prevent a repeat. `AGENTS.md` asks future agents for both the high-risk list and the review log on every change.

| Gate status | Meaning |
|---|---|
| `proven` | The agent showed the gate failing on a deliberate violation. |
| `passes, not proven` | The gate passed. Ask the agent to demonstrate a failure and undo the change. |
| `not run` | The gate could not run here. Check the reason and verify it in CI. |
| `not available` | The project's versions cannot run this gate. The agent leaves it out and explains what would enable it and what goes unchecked. |

Confirm the spec rules, review the flagged changes and rotate any secrets found in Git history. Run your check command and review CI. A repository admin must require the listed jobs on the default branch before they can block merges.

## Report a problem

[Open an issue](https://github.com/jlimty/better-code/issues/new?template=problem.md).

- Name the skill, agent and model you used.
- Include the request you typed.
- Describe what the agent changed or reported incorrectly. For example, a gate might pass when it should fail. Or the agent might change code when no gate required it.
- Include the agent's final message if you can share it.

Don't paste secrets or private code. Describe your repository instead. List the language, package manager, test runner and CI system.

See [Contributing](docs/contributing.md) to learn how to change a skill or run the evaluations.
