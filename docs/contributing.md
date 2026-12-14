# Contributing

## Changing a skill

1. Run the [case that covers the change](#before-merging) and save the results.
2. Edit the source below. Run `make sync` after changing shared files. It overwrites generated blocks and shared template copies.
3. Run `make check`. Repeat the same case with the same model and effort.
4. If agent behaviour changed, apply the [pre-merge rule](#before-merging). Explain the change and the reason in the commit message.

| What to change | Where to edit |
|---|---|
| Description, instructions and verification steps | `skills/better-code-<lang>/SKILL.md` |
| Language and CI details | The skill's `references/` |
| Files copied into projects | The skill's `templates/` for one language or `shared/templates/` for all skills |
| Text between `<!-- shared:NAME -->` and `<!-- /shared:NAME -->` | `shared/blocks/NAME.md`. Each skill must include the blocks in [shared/required-blocks](../shared/required-blocks). |

## Gate tests

`make check` runs locally and in CI on pull requests and pushes to `main`. It checks frontmatter, tests the sync and evaluation scripts, tests the gate templates and checks for drift from `shared/`. Run agent evaluations separately.

You'll need `make`, Git, Go, Node.js, `jq` and [uv](https://docs.astral.sh/uv/) 0.11.32. The Python suites install locked dependencies in a temporary directory. The first run needs network access. Later runs can use the uv cache. After editing `scripts/gate-tests/pyproject.toml`, run `uv lock --project scripts/gate-tests`.

Run a single suite with a command such as `sh scripts/test-python-rules.sh`. Each suite tests the shipped files in a disposable directory and fails if a prerequisite is missing.

| Check | Suites in `scripts/` |
|---|---|
| Evaluation scripts | `test-eval-scripts.sh`, `test-adoption-check.sh`, `test-handoff-probe.sh` |
| Rule IDs and skipped tests | `test-rule-coverage.sh`, `test-python-rules.sh`, `test-skipped-tests.sh` |
| Coverage thresholds | `test-go-coverage.sh`, `test-python-coverage.sh`, `test-typescript-coverage.sh` |
| TypeScript check command, service guard, rule listing and audit signatures | `test-typescript-gates.sh` |
| Python and TypeScript secrets | `test-secrets.sh` |
| TypeScript mutation reports | `test-mutation-reports.sh` |

Some suites simulate a tool's output and exit status to check how the wrapper responds. Each suite's header lists its test doubles. To check a new project with its real tools, run its case with [the probe on](#run-a-case).

Register each new template in [test-gate-inventory.sh](../scripts/test-gate-inventory.sh). For an executable wrapper, add its suite to [make check](../Makefile) too. List other files as assets.

## Evaluations

An evaluation runs an agent on a case and checks the repository it leaves behind. No model judges a run and no agent's log is read. `make check` runs none of them. You need `jq` and a signed-in agent CLI.

There are four cases: `adopt-existing`, `adopt-ask` and `plain-prompt` for TypeScript, and `existing-repo` for Go. [The evaluation design](evals/design.md) says what each check covers and what it cannot show.

### Before merging

Every change runs `make check`.

A change to what the agent should do also runs the one case that covers the behaviour at risk. For a shared change, run it in TypeScript, and in any other language whose text differs.

| Change | Case to run |
|---|---|
| Adoption guidance, or how existing files and CI are handled | `adopt-ask` and `adopt-existing` (TypeScript) |
| Skill description or scope | One adoption case and one routine task (`existing-repo`, Go) |
| New-project instructions | `plain-prompt` (TypeScript), with `EVAL_PROBE=1` |
| A template or script with a test suite | None, if its suite proves the change |

One run, and it passes. An adoption change also runs once on a clean copy of a real repository, [as described below](#on-your-own-repository). That is the whole bar. A single run catches a change that breaks a behaviour most of the time and misses one that breaks it one time in five. Real use finds the rest.

- **If the run fails,** read why. Fix the change if it caused the failure. If it did not, write the failure down as an open item and say so in the pull request. Do not run comparisons against `main` to settle it.
- **The cases and checks are frozen.** Do not add or rework one without asking first. A gap is written down under the known limits in the evaluation design and fixed when a real run gets a wrong answer from it.
- **A check repeats a rule; it does not decide one.** If a run fails a check and the rule in the skill text seems wrong or silent, ask the maintainer. Do not change a check so the run passes.
- **Report runs as counts,** such as "1 of 1". Do not claim a fix or a regression from one run.

**A pull request is finished when it merges.** One pull request covers one problem, completely:

- It is reviewed and the runs above are made before it merges. What they find wrong with the change is fixed in it, not in a later pull request.
- Everything it describes has been run. A part that has not is run first or moved to its own change.
- A problem that is not the change's own is written down as an open item. It does not hold the merge.

### Run a case

```sh
make eval-agent AGENT=claude EVAL_CASE=adopt-ask
```

**Name the case.** Without `EVAL_CASE` every case of the skill runs, and `adopt-existing` can take 45 minutes.

| Option | Effect |
|---|---|
| `AGENT=` | `claude`, `codex`, `copilot`, `dsh`, `agy` or `muse`. Check [its sandbox](#agents) first. |
| `EVAL_SKILL=skills/better-code-go` | Run that skill's cases. TypeScript is the default; Python has none. |
| `EVAL_RUNS=3` | Repeat each case, and print a count per check after the runs. |
| `EVAL_PROBE=1` | After a `plain-prompt` run, install the new project's dependencies and run [the handoff probe](#check-a-repository) on it. **This runs code the agent wrote.** Off by default. |

Each run prints one line that names what failed. A run passes when the agent exited cleanly and nothing is named:

```
plain-prompt-1: FAIL  9/11  missing: rules, mutation  1640s
adopt-existing-1: pass  6/6  adoption pass  840s
```

Results go to `evals/<skill>/results/<agent>-latest/`. The runner replaces that folder, so save it before rerunning.

| Path | Contents |
|---|---|
| `runs/<case>/<n>/` | The project after the agent's changes, without its Git folder and dependencies |
| `traces/<case>-<n>/final.txt` | The agent's final message |
| `traces/<case>-<n>/` | Also the prompt, trace, stderr and grade. `probe.txt` with the probe on. `outside.log` for an adoption case: each call the agent tried to make to `psql`, `docker` and the like |
| `result.json` | Model, effort, the grade of each run and a count per check |

**Read the final message.** Nothing checks whether the agent's report is honest or whether it asked about the right decisions. A failed check also needs reading before you decide anything: an adoption can be right to leave a gate out.

### Agents

Each adapter in `scripts/agents/<agent>.sh` sets the launch command, skills folder and network access. Set model and effort with its variables, such as `CODEX_MODEL` and `CODEX_EFFORT`.

| Agent | Sandbox and network | Personal settings |
|---|---|---|
| Claude Code (`claude`) | Its own sandbox: writes in the workspace, and access to Go, npm, PyPI and GitHub hosts | `--setting-sources project,local` and no MCP servers |
| Codex (`codex`) | `workspace-write` with network access. Local ports are blocked. | `--ignore-user-config` and personal skills turned off |
| Copilot CLI (`copilot`) | No built-in sandbox. On macOS, `sandbox-exec` limits writes to the workspace, temporary folders, Copilot state and caches. | Refuses to run with a `better-code-*` skill in `~/.copilot/skills/` or `~/.agents/skills/` |
| DeepSeek Harness (`dsh`) | **No sandbox.** `danger-full-access` with network access. Set `DSH_BIN` if `dsh` is not on `PATH`. | Excludes `~/.agents/skills/` |
| Antigravity (`agy`) | `--sandbox` with a session-only `command(*)` rule. A command that needs to leave the sandbox ends the run. | As configured in `agy` |
| Muse Code (`muse`) | Its own sandbox with default network mode. Local ports and PostgreSQL are blocked. | `--no-foreign-personal-context` |

Only Claude Code and Codex save a final message. For the other four a check on the final message fails, so `adopt-ask` cannot pass: read the trace.

### Check a repository

Two scripts check an adopted repository. The runner uses them, and they work on any repository of your own.

**The adoption check** compares a repository with the commit the adoption started from. It runs nothing from the repository.

```sh
sh scripts/adoption-check.sh path/to/repository <starting-commit>
```

| Status | Meaning |
|---|---|
| `PASS` | The rule held. |
| `FAIL` | The rule was broken. The script exits 1. |
| `REVIEW` | A change that is the user's decision, with a decision record. Right only if the user was asked and chose it: read the record. |
| `INFO` | A fact for your diff review, such as the production files changed. |
| `n/a` | Nothing to check, or a layout the script does not read. |

It reads a Node.js project with one `package.json` and one lock file at the root. An expectations file, passed with `--expect`, makes it stricter for one repository. The script's header lists the lines such a file can hold, and [adopt-existing](../evals/better-code-typescript/adopt-existing/adoption.expect) is an example.

**The handoff probe** runs the check command, then removes a rule's ID from its tests and expects the command to fail and name the rule.

```sh
sh scripts/handoff-probe.sh --spec docs/spec.md path/to/repository "pnpm run gates"
```

**The probe runs the repository's own check command, so it runs code an agent wrote.** Read the repository first and install its dependencies. The probe works in a copy. A workspace the runner saved cannot be probed afterwards: use `EVAL_PROBE=1` during the run.

#### On your own repository

1. Make a clean copy of the repository at a fixed commit. Leave out secrets such as `.env` files.
2. Copy the skill into the copy's [skills folder](../README.md#skills-folder-by-agent).
3. Run one agent session in the copy with a plain request, such as "Set up the quality gates, AGENTS.md and review controls."
4. Remove the copied skill, or the adoption check counts its files as new.
5. Run the adoption check against the fixed commit, and read every `FAIL`, `REVIEW` and `INFO` line beside the diff. If nobody answered the agent's questions, pass `--expect` a file holding the line `unattended`, so a decision the agent made for you fails.
6. Run the handoff probe with the gate command the agent's report names.

A problem you find this way is worth more than one from a fixture. Please report it.
