# Running evaluations across agents

[The runner](../contributing.md#run-a-case) applies the same cases and checks to each agent. Install the agent CLI and `jq`, and sign in to the agent. No model judges a run.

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

## The final message

A check can read the agent's final message, and you read it for what no check covers: whether the report is honest and whether the agent asked about the right decisions. The adapter saves it as `final.txt` beside the trace.

| Agent | Final message saved |
|---|---|
| Claude Code, Codex | Yes |
| Copilot CLI, DeepSeek Harness, Antigravity, Muse Code | Not yet. A check on the final message fails for these, so `adopt-ask` cannot pass. Read the trace instead. |

## Inspect a run

[eval-agent.sh](../../scripts/eval-agent.sh) creates a Git repository per run, commits the starting files and copies the skill into the agent's [project skills folder](../../README.md#skills-folder-by-agent). It excludes the skill from Git status and removes it before grading.

Look under `evals/<skill>/results/<agent>-latest/`.

| Path | Contents |
|---|---|
| `runs/<case>/<n>/` | Project after the agent's changes |
| `traces/<case>-<n>/` | Prompt, trace, final message, stderr, timing and grade. With `EVAL_PROBE=1`, the probe's output in `probe.txt` |
| `result.json` | Model, effort, the grade of each run, and a count per check across runs |
| `traces/<case>-<n>/outside.log` | For an adoption case: each call the agent made to `psql`, `docker` and the like |

[eval-grade.py](../../scripts/eval-grade.py) checks the workspace the agent left. It does not read the agent's trace, so it cannot tell whether the skill was loaded: a run that built without the skill fails the gate checks instead. A nonzero agent exit fails the run.

Each grade has three parts. `graders` lists every check. `adoption` holds [the adoption check](../contributing.md#adoption-checks) for a case with an `adoption.expect` file, and is `null` otherwise. `probe` holds the handoff probe's result when it was asked for.

For an adoption case the runner puts stand-ins for `psql`, `createdb`, `pg_ctl`, `docker`, `docker-compose` and `podman` first on the agent's `PATH`. Each records the call and fails. This shows that a command was tried. It does not isolate the run.

[The script tests](../../scripts/test-eval-scripts.sh) use a fake CLI to check each adapter's launch and skills folder. See the [Go case results](../results.md#go-brownfield-results) for actual agent runs.

## Disk use

The runner seeds no cache and shares your usual Go, npm and uv caches across runs. After grading it removes Git folders, installed dependencies and tool caches from each workspace. CI installs its own dependencies.

If you build a runner, share `GOCACHE`, `GOMODCACHE`, `npm_config_cache` and `UV_CACHE_DIR` across runs where the sandbox allows it. Otherwise remove per-run caches after grading. On macOS, keep temporary home folders under a directory such as `runs.noindex/` so Spotlight skips copied app bundles.
