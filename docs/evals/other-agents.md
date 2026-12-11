# Running the evals in other agents

How `make eval-agent` and `make eval-gates-agent` (see [Contributing](../contributing.md#every-agent-one-runner)) run the same cases in each agent, and how its `llm` graders are judged.

What every agent shares (`scripts/eval-agent.sh`):

- **Cases.** `EVAL_SET` and `EVAL_CASE` pick the cases as for `make eval` (`scripts/eval-cases.sh` does both), so `make eval-agent AGENT=codex EVAL_SET=brownfield` runs Codex on the brownfield set.
- **Workspaces.** Each run starts from the case's scaffold, committed in a git repository of its own, as a user's project would be. Agents find project skills from the repository root, and without that the root would be this checkout. The skill is copied into the agent's own project skills folder (the Install table in the [README](../../README.md#skills-folder-by-agent)) and kept out of git status. The skill is removed again before grading. The workspace is `runs/<case>/<n>/`, and its trace, prompt, stderr, timing and grade are in `traces/<case>-<n>/`.
- **Grading.** `scripts/eval-grade.py` applies the case's graders the same way for every agent, with three judge votes for each `llm` grader (the judge is described below). It reads each agent's trace through a small parser of its own and turns it into the same tool calls. A skill counts as loaded when the agent calls its skill tool, or opens the skill's `SKILL.md` with a file read or shell command. A file it writes does not count. A run that exits with an error fails.
- **Gates.** `runs/manifest.json` lists the workspaces for `scripts/eval-push.sh`, so `make eval-gates-agent` runs their check commands in GitHub Actions, as `make eval-gates` does for Claude Code.

What differs is each agent's own sandbox and network, set in its adapter, `scripts/agents/<agent>.sh`. The adapter also names the agent's skills folder and how to launch it. Model and effort come from `<AGENT>_MODEL` and `<AGENT>_EFFORT` (for example `CODEX_MODEL`). The defaults are the first model listed for that agent under "Models tested", with two exceptions. Codex uses your account's own model unless `CODEX_MODEL` is set, since on a ChatGPT account it no longer accepts `gpt-6.2-sol`. Copilot uses `auto`, since `deepseek-flash` needs the bring-your-own-key variables from `copilot help providers`.

| Agent | Skills folder | Sandbox and network | Your own skills and settings |
|---|---|---|---|
| Claude Code | `.claude/skills/` | Claude Code's sandbox for commands, writes kept to the workspace, the Go, npm, PyPI and GitHub hosts allowed | left out (`--setting-sources project,local`, no MCP servers) |
| Codex | `.agents/skills/` | `workspace-write` sandbox with its network on; local ports blocked | left out (`--ignore-user-config`, personal skills turned off) |
| Copilot CLI | `.agents/skills/` | none of its own; macOS `sandbox-exec` keeps writes to the workspace, temp and cache folders (`COPILOT_SANDBOX=0` turns it off); network on | not left out: Copilot has no switch for that, so the run refuses to start if a `better-code-*` skill is in `~/.copilot/skills/` or `~/.agents/skills/` |
| DeepSeek Harness | `.dsh/skills/` | none: `danger-full-access`, as its results were run, since the headless sandbox asks for approvals nobody can give; network on | `~/.agents/skills/` left out; the model goes in a `--patch` overlay, not your profile |
| Antigravity | `.agents/skills/` | `--sandbox` with a session-only `command(*)` allow-rule; a command that needs to leave the sandbox, as a database test does, ends the run | as configured in agy |
| Muse Code | `.agents/skills/` | Muse's sandbox, default network mode; local ports and PostgreSQL blocked | left out (`--no-foreign-personal-context`) |

Every agent here can reach the package registries, so each case's scaffold runs without its offline cache-seeding step. That is one difference from `make eval`, whose sandbox is offline. Another is the cache. These runs use your own home, so the Go, npm and uv caches are your usual ones, shared by every run. The runner deletes the agent's git folders and installed dependencies (`node_modules`, `.venv`, tool caches) from each workspace once it is graded. CI installs its own.

**The judge.** `EVAL_JUDGE` picks the CLI that judges `llm` graders: `claude` (the default), `codex`, `copilot`, `agy`, `dsh` or `muse`, so someone with no Claude login can judge with the agent they have. `EVAL_JUDGE_MODEL` picks its model. Claude's default is pinned to `claude-haiku-5-5`, the model `claude plugin eval` judges with, so results stay comparable when the `haiku` alias moves. The others default to their CLI's own model, which is not pinned. Copilot's is `auto`, and DeepSeek Harness has only `deepseek-flash` and one other model. A small, fixed model is the closer match to Haiku: for example `EVAL_JUDGE=agy EVAL_JUDGE_MODEL=gemini-4-neon-low`. Each judge runs in an empty folder of its own with no tools, or read-only where its CLI has no way to turn tools off (Codex, DeepSeek Harness, Antigravity's plan mode), and without your own settings where its CLI allows. Each run's grade and `result.json` record the judge as `{"cli", "model"}`, or `null` with `EVAL_GRADE_FLAGS=--no-judge`. Compare results only when their judge matches. `scripts/test-eval-scripts.sh` checks every judge's command line with a fake CLI. Every judge except Antigravity's has also passed and failed a sample run for real; Antigravity's account was out of quota. An agent judging its own runs may favour them, so in the README and these documents a result judged by anything other than Claude Haiku names its judge. `make eval` is not affected: `claude plugin eval` picks its own judge.

```sh
make eval-agent AGENT=codex EVAL_JUDGE=codex
```

You need the agent installed and logged in, `jq`, and a login for the judge's CLI (Claude, unless `EVAL_JUDGE` names another). `scripts/test-eval-scripts.sh` checks every adapter with a fake agent that writes that agent's trace format. Every adapter except Antigravity's has also run Go's brownfield cases for real. Antigravity's account was out of quota, so its adapter is tested with the fake only. The DeepSeek Harness adapter finds the `dsh` that the desktop app bundles when `dsh` is not on your `PATH` (`DSH_BIN` names another).

A harness of your own for these runs should keep disk use flat across runs:

- Point `GOCACHE`, `GOMODCACHE`, `npm_config_cache` and `UV_CACHE_DIR` at one cache folder shared by every run, not one per run. Where the agent's sandbox can only reach the run's own folder, delete those caches when the run is graded instead.
- Put per-run home folders under a folder whose name ends in `.noindex` (for example `runs.noindex/`). Some agents copy themselves into the run's home (Copilot CLI puts a copy of its package, app bundle included, in `Library/Caches/copilot`); in an indexed folder Spotlight finds every copy, and Launchpad shows one icon per run.
- Once grading is done, delete each run's `home/Library/Caches`, Go caches and installed dependencies, and keep the workspace, trace, prompt and report.
