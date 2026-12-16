# Contributing

Contributors and maintainers need a full clone (not the skills-only install in the [README](../README.md#install)), so you have `shared/`, `scripts/` and `evals/`:

```sh
git clone https://github.com/jlimty/better-code.git
```

## Changing a skill

1. Edit the source below. Run `make sync` after changing shared files. It overwrites generated blocks and shared template copies.
2. Run `make check`.
3. If agent behaviour changed, apply the [pre-merge rule](#before-merging) (run each required case once). Explain the change and the reason in the commit message.

| What to change | Where to edit |
|---|---|
| Description, instructions and verification steps | `skills/better-code-<lang>/SKILL.md` |
| Language and CI details, and text only some projects need | The skill's `references/` |
| Files copied into projects | The skill's `templates/` for one language or `shared/templates/` for all skills |
| Text between `<!-- shared:NAME -->` and `<!-- /shared:NAME -->` | `shared/blocks/NAME.md`. Each skill must include the blocks in [shared/required-blocks](../shared/required-blocks). |

**Keep each `SKILL.md` under 16,000 bytes and each file in `references/` under 18,000 bytes.** When a long session is compacted, Claude Code puts back only [the first 5,000 tokens](https://code.claude.com/docs/en/skills) of each skill (roughly 14,000–16,000 bytes on markdown with tables and inline code). Text that only some projects need, such as the database or HTTP server gates, goes in its own file in `references/`. Link it from `SKILL.md` and say when to read it.

## Gate tests

`make check` runs locally and in CI on pull requests and pushes to `main`. It checks frontmatter and the size of each `SKILL.md`, tests the sync and evaluation scripts, tests the gate templates and checks for drift from `shared/`. Run agent evaluations separately.

You'll need `make`, Git, Go, Node.js, `python3`, `jq` and [uv](https://docs.astral.sh/uv/) 0.11.32. The Python suites install locked dependencies in a temporary directory. The first run needs network access. Later runs can use the uv cache. After editing `scripts/gate-tests/pyproject.toml`, run `uv lock --project scripts/gate-tests`.

Run a single suite with a command such as `sh scripts/test-python-rules.sh`. Each suite tests the shipped files in a disposable directory and fails if a prerequisite is missing.

| Check | Suites in `scripts/` |
|---|---|
| Evaluation scripts | `test-eval-scripts.sh`, `test-adoption-check.sh`, `test-handoff-probe.sh` |
| Rule IDs and skipped tests | `test-rule-coverage.sh`, `test-python-rules.sh`, `test-skipped-tests.sh` |
| Coverage thresholds | `test-go-coverage.sh`, `test-python-coverage.sh`, `test-typescript-coverage.sh` |
| TypeScript check command, service guard, rule listing and audit signatures | `test-typescript-gates.sh` |
| Python and TypeScript secrets | `test-secrets.sh` |
| TypeScript mutation reports | `test-mutation-reports.sh` |
| Lint baselines (oxlint and Ruff) | `test-lint-baseline.sh`, `test-python-lint-baseline.sh` |

Some suites simulate a tool's output and exit status to check how the wrapper responds. Each suite's header lists its test doubles. To check a new project with its real tools, run its case with [the probe on](#run-a-case).

`make check` never contacts the npm registry, so it cannot run a linter. The two TypeScript lint templates have a suite of their own, `make lint-templates`. It installs ESLint on TypeScript 6.0 and oxlint on TypeScript 7.0 in temporary folders, runs each template on one file per case the lint gate must flag, and fails if a case is missed or a clean file is flagged. It also runs the lint baseline script with the real oxlint. It needs network access and takes about a minute. Run it after a change to `eslint.config.mjs`, `oxlintrc.json` or `lint-rules.mjs` in the TypeScript templates, and when you raise a linter version in the skill.

Register each new template in [test-gate-inventory.sh](../scripts/test-gate-inventory.sh). For an executable wrapper, add its suite to [make check](../Makefile) too. List other files as assets.

## Evaluations

An evaluation gives an agent a task, then checks the repository and, for some cases, the final message. No model judges the run. Run evaluations separately from `make check`. You need `jq` and a signed-in agent CLI.

### Before merging

Run `make check` for every change. If you change how an agent should behave, use the table to choose which of the five cases to run. For shared instructions, test TypeScript and each other language where the wording differs.

| Change | Cases to run |
|---|---|
| Adoption guidance, existing files or CI | TypeScript `adopt-ask` and `adopt-existing`, plus one run on a [clean copy of a real repository](#on-your-own-repository) |
| Skill description or scope | One TypeScript adoption case and one routine Go task (`existing-repo`) |
| The audit rule or the README's description of what an audit reports | TypeScript `audit-existing`, plus one [audit of a real repository](#audit-a-real-repository) |
| New-project instructions | TypeScript `plain-prompt` with `EVAL_PROBE=1` |
| Template or script | None if its test suite proves the change |

**Run `audit-existing` first whenever you edit skill text.** It takes about 90 seconds. If it fails, fix the problem before you run the longer cases.

The case checks for changes to the repository. It checks only one fact in the report. A pass does not tell you whether the report is complete. Run the other cases the table calls for even if this case passes.

Run each required case once. It should pass. A single run usually catches frequent failures but can easily miss a failure that occurs one time in five. Report counts such as "1 of 1". One run cannot establish a fix or regression.

- **Investigate failures.** Fix any problem your change caused. Record unrelated failures as open items in the pull request. They do not block the merge. Do not rerun against `main` to settle a failure.
- **Follow the skill's rules.** If a rule seems wrong or the skill says nothing about a failed check, ask the maintainer. Never change a check just to pass.
- **Keep cases and checks fixed.** Ask before adding or changing one. Record gaps under [known limits](evals/design.md#known-limits). Fix a gap when it gives the wrong answer on a real run.

**One pull request should solve one problem completely.** Get it reviewed, run everything it describes and fix problems with the change before merging. Move any untested work to a separate pull request. The pull request is complete when it merges.

### Run a case

```sh
make eval-agent AGENT=claude EVAL_CASE=adopt-ask
```

**Set `EVAL_CASE`.** Otherwise all cases for the skill run. `adopt-existing` alone can take 45 minutes.

| Option | Effect |
|---|---|
| `AGENT=` | Choose `claude`, `codex`, `copilot`, `dsh`, `agy` or `muse`. Check [its sandbox](#agents) first. |
| `EVAL_SKILL=skills/better-code-go` | Run the Go case. TypeScript is the default. Python has no cases. |
| `EVAL_RUNS=3` | Run each case three times and print pass counts per grader. |
| `EVAL_PROBE=1` | After a clean agent exit on `plain-prompt`, install dependencies and run the [handoff probe](#check-a-repository). **This runs code the agent wrote.** Off by default. |

Each line shows the grade, graders passed, any failures and agent time. A pass requires a clean agent exit and success on all applicable checks, including adoption and the probe.

```
plain-prompt-1: FAIL  9/11  missing: mutation, rules  1640s
adopt-existing-1: pass  7/7  adoption pass  840s
```

Save `evals/<skill>/results/<agent>-latest/` before rerunning. `make eval-agent` replaces it.

| Path | Contents |
|---|---|
| `runs/<case>/<n>/` | The agent's project after cleanup removes Git folders, installed dependencies and caches |
| `traces/<case>-<n>/` | Prompt, trace, stderr and grade. Probe runs add `probe.txt`. Adoption runs record attempted calls to tools such as `psql` and `docker` in `outside.log`. |
| `traces/<case>-<n>/final.txt` | Final message, if the adapter saves it |
| `result.json` | Model, effort, grades by run and pass counts by grader |

**Read the final message when available.** Check the agent's claims and which decisions it asked about. Review failed checks too. An agent may have good reason to omit a gate during adoption. See the [evaluation design](evals/design.md) for what each check covers.

### Agents

Each adapter in `scripts/agents/<agent>.sh` sets the command, skills folder and network settings. Use its variables to choose the model and effort, for example `CODEX_MODEL` and `CODEX_EFFORT`.

| Agent | Sandbox and network | Personal settings |
|---|---|---|
| Claude Code (`claude`) | Its sandbox allows workspace writes and access to Go, npm, PyPI and GitHub hosts. | `--setting-sources project,local` and no MCP servers |
| Codex (`codex`) | `workspace-write` allows network access but blocks local ports. | `--ignore-user-config` and personal skills off |
| Copilot CLI (`copilot`) | No built-in sandbox. On macOS, `sandbox-exec` limits writes to the workspace, temporary folders, Copilot state and caches. | Refuses to start with a `better-code-*` skill in `~/.copilot/skills/` or `~/.agents/skills/` |
| DeepSeek Harness (`dsh`) | `workspace-write` with `--approval-policy never` and `--add-dir` for package caches; network on. Set `DSH_BIN` if `dsh` is off `PATH`. | Excludes `~/.agents/skills/` |
| Antigravity (`agy`) | `--sandbox` with a session-only `command(*)` rule. A command that needs to leave the sandbox ends the run. | As configured in `agy` |
| Muse Code (`muse`) | Its sandbox uses default networking and blocks local ports and PostgreSQL. | `--no-foreign-personal-context` |

Only Claude Code, Codex and DeepSeek Harness save a final message. The other three fail any final-message check, so they cannot pass `adopt-ask`. Read their traces.

### Check a repository

You can run both scripts independently of the evaluation runner.

**The adoption check** compares the working tree with the starting commit without running project code.

```sh
sh scripts/adoption-check.sh path/to/repository <starting-commit>
```

| Status | Meaning |
|---|---|
| `PASS` | The project met the rule. |
| `FAIL` | The project broke the rule. The script exits 1. |
| `REVIEW` | Inspect the evidence. For a recorded decision, confirm the agent asked and the user chose it. |
| `INFO` | Check this detail against the diff, such as which production files changed. |
| `n/a` | Nothing to check or an unsupported layout. |

The Node.js checks expect one `package.json` and one lock file at the root. Use `--expect` to add project requirements. The script header lists the options. See the [adopt-existing example](../evals/better-code-typescript/adopt-existing/adoption.expect).

**The handoff probe runs the project's check command, including code the agent wrote.** Read the repository first and install its dependencies.

```sh
sh scripts/handoff-probe.sh --spec docs/spec.md path/to/repository "pnpm run gates"
```

The probe works in copies. It checks that the command passes, then fails and names the rule after the probe removes its ID from test names. For `plain-prompt`, use `EVAL_PROBE=1` during the run. You cannot probe a saved project as is, because cleanup removes its Git folder and dependencies.

#### On your own repository

1. Start with a clean copy at a fixed commit. Exclude secrets such as `.env` files.
2. Install the skill in the copy's [skills folder](../README.md#skills-folder-by-agent).
3. Start one agent session there. Ask plainly, for example "Set up the quality gates, AGENTS.md and review controls."
4. Remove the copied skill so the adoption check skips its files.
5. Run the adoption check against the fixed commit. If nobody answered questions, pass `--expect` a file containing the line `unattended` to fail decisions the agent made for you. Compare every `FAIL`, `REVIEW` and `INFO` with the diff.
6. Run the handoff probe with the gate command from the agent's report.

Please report problems you find here. They carry more weight than fixture failures.

#### Audit a real repository

An audit takes two to three minutes on a real repository. Use it to quickly test changes to the audit rule or the scope table.

1. Start with a clean copy at a fixed commit. Exclude secrets and installed dependencies. Keep every tracked file. The agent reports any tracked file you leave out as deleted.
2. List every file in the copy, including files Git ignores. Record each file's checksum.
3. Install the skill in the copy. Start one agent session there. Ask plainly, for example "Audit the quality gates, CI and review controls. Don't change anything."
4. Remove the copied skill. List the files and their checksums again. Compare the two lists. They should match. The agent must leave nothing behind, including ignored build output and caches.
5. Read the report. Check that it says where the agent ran the existing checks. Make sure it marks each check the agent could not run as `not run`.
