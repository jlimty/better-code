# Running evaluations across agents

[The runner](../contributing.md#run-a-case) applies the same cases and graders to each agent. Install the agent CLI and `jq`. Sign in to the agent and the judge CLI. The default judge is Claude Haiku.

## Choose an agent

Check the sandbox before starting. Each adapter in `scripts/agents/<agent>.sh` sets the launch command, project skills folder and network access.

| Agent | Sandbox and network | Personal settings |
|---|---|---|
| Claude Code (`claude`) | Claude Code's sandbox allows writes in the workspace and access to Go, npm, PyPI and GitHub hosts. | `--setting-sources project,local` and no MCP servers |
| Codex (`codex`) | `workspace-write` with network access. Local ports are blocked. | `--ignore-user-config` and personal skills turned off |
| Copilot CLI (`copilot`) | No built-in sandbox. On macOS, `sandbox-exec` limits writes to the workspace, temporary folders, Copilot state and caches. Network access stays on. | The adapter refuses to run with a `better-code-*` skill in `~/.copilot/skills/` or `~/.agents/skills/`. |
| DeepSeek Harness (`dsh`) | **No sandbox.** The adapter uses `danger-full-access` with network access. | Excludes `~/.agents/skills/` and uses a `--patch` overlay for the model. |
| Antigravity (`agy`) | `--sandbox` with a session-only `command(*)` rule. A command that needs to leave the sandbox ends the run. | As configured in `agy` |
| Muse Code (`muse`) | Muse's sandbox with default network mode. Local ports and PostgreSQL are blocked. | `--no-foreign-personal-context` |

Set model and effort with the adapter's variables, such as `CODEX_MODEL` and `CODEX_EFFORT`. Check them against the [models tested](../results.md#models-tested). Codex defaults to your account's model. Copilot defaults to `auto`. For `deepseek-flash`, see `copilot help providers` for the bring-your-own-key variables.

The DeepSeek Harness adapter looks for the desktop app's bundled `dsh` if it isn't on `PATH`. Set `DSH_BIN` to use another binary.

## Choose a judge

`EVAL_JUDGE` selects any of the agent CLIs for `llm` graders. `EVAL_JUDGE_MODEL` selects its model. Claude defaults to `claude-haiku-5-5`. Other judges use their CLI's default model unless you specify one.

```sh
make eval-agent AGENT=codex EVAL_JUDGE=codex
```

Each judge runs in an empty folder with tools disabled or read-only access. Each `llm` grader takes three votes and uses the majority. An agent may favour its own work. Name the judge when reporting results and compare only runs with the same judge.

The grade and `result.json` record the judge CLI and model. With `EVAL_GRADE_FLAGS=--no-judge`, the judge is `null` and `llm` graders remain unjudged.

## Inspect a run

[eval-agent.sh](../../scripts/eval-agent.sh) creates a Git repository per run, commits the starting files and copies the skill into the agent's [project skills folder](../../README.md#skills-folder-by-agent). It excludes the skill from Git status and removes it before grading.

Look under `evals/<skill>/results/<agent>-latest/`.

| Path | Contents |
|---|---|
| `runs/<case>/<n>/` | Project after the agent's changes |
| `traces/<case>-<n>/` | Prompt, trace, stderr, timing and grade |
| `result.json` | Model, effort, judge and grades across runs |
| `traces/<case>-<n>/outside.log` | For an adoption case: each call the agent made to `psql`, `docker` and the like |
| `runs/manifest.json` | Workspaces for [CI checks](../contributing.md#check-the-generated-projects-in-ci) with `make eval-gates-agent`. Adoption cases are left out |

[eval-grade.py](../../scripts/eval-grade.py) reads each agent's trace. It counts a skill load when the agent invokes the skill or reads its `SKILL.md` through a file or shell command. Writing a file does not count. A nonzero agent exit fails the run.

Each grade has three parts. `graders` lists every grader. `judged` lists the `llm` graders apart: they advise and do not decide `passed`. `adoption` holds [the adoption check](../contributing.md#adoption-checks) for a case with an `adoption.expect` file, and is `null` otherwise.

For an adoption case the runner puts stand-ins for `psql`, `createdb`, `pg_ctl`, `docker`, `docker-compose` and `podman` first on the agent's `PATH`. Each records the call and fails. This shows that a command was tried. It does not isolate the run.

[The script tests](../../scripts/test-eval-scripts.sh) use fake CLIs to check adapters, trace formats and judge commands. See the [Go case results](../results.md#go-brownfield-results) for actual agent runs.

## Disk use

The runner skips offline cache seeding and shares your usual Go, npm and uv caches across runs. After grading it removes Git folders, installed dependencies and tool caches from each workspace. CI installs its own dependencies.

If you build a runner, share `GOCACHE`, `GOMODCACHE`, `npm_config_cache` and `UV_CACHE_DIR` across runs where the sandbox allows it. Otherwise remove per-run caches after grading. On macOS, keep temporary home folders under a directory such as `runs.noindex/` so Spotlight skips copied app bundles.
