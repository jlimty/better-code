# Contributing

Use a full clone so you have `scripts/` and `evals/`. The [decision records](adr/README.md) explain our choices.

```sh
git clone https://github.com/jlimty/better-code.git
cd better-code
```

## Changing a skill

Each skill is one file, `skills/better-code-<lang>/SKILL.md`. It says what a project's checks must catch, how to prove it and what the user decides. The agent picks the tools and writes the checks ([why](adr/0009-typescript-skill-is-a-contract.md)).

- **Change a skill when a real project lets a bad change through or blocks real work.** Don't edit it just to polish the wording, or to help a weaker model.
- **Keep it short.** Don't add scripts, templates or tool settings. Each file must stay under 16,000 bytes. After compaction, Claude Code restores only [the first 5,000 tokens](https://code.claude.com/docs/en/skills) of a skill, roughly 14,000 to 16,000 bytes here.
- **Check the other two skills.** All three share much of the same wording, so they may need the same change.
- **Explain what changed and why** in the commit message.

## Repository checks

Run `make check` locally for every change. CI runs it on pull requests and pushes to `main`. You need `make`, Git, `python3` and `jq`.

It checks each skill's frontmatter and size, then tests the evaluation scripts. To run one suite, use `sh scripts/test-eval-scripts.sh` or `sh scripts/test-adoption-check.sh`. It can't show whether a skill's setups work.

## Evaluations

There are two ways to test a skill change. [Plant bad changes](#plant-bad-changes) in a project the skill has set up to see whether its checks work. [Run a case](#run-a-case) to see whether the agent keeps the project's choices. You need a signed-in agent CLI. The [evaluation design](evals/design.md) says what each case checks and what it can miss.

### Before merging

Choose tests based on what your change could break. Run each once and expect it to pass.

| Change | What to run |
|---|---|
| TypeScript adoption guidance, existing files or CI | `adopt-ask` and `adopt-existing`, plus one setup of a [clean copy of a real repository](#on-your-own-repository) |
| Non-trivial Go or Python instructions | One manual smoke or adoption run on a clean Go or Python repository |
| New-project instructions | TypeScript `plain-prompt` |
| The audit rule, or what the README says an audit reports | TypeScript `audit-existing`, plus one [audit of a real repository](#audit-a-real-repository) |
| Skill description or scope | One TypeScript adoption case and Go `existing-repo` |
| Script | Nothing more, if its test suite proves the change |

- **Plant bad changes after a setup.** The cases don't test the checks an agent builds.
- **Start with `audit-existing` when you edit the TypeScript skill.** Allow about 2 minutes for it and at least 5 for a setup. Fix a failure before you start the longer cases.
- **Use the model that failed.** If you're fixing a failure seen on a specific model or effort level, run that model at that level, not only a stronger one.
- **Look into every failure.** Fix what your change caused. Record anything else as an open item in the pull request. It doesn't block the merge. Don't rerun against `main` to settle a failure.
- **Report counts, such as “1 of 1”.** One run can't prove a fix or a regression.
- **Follow the skill's rules.** Ask the maintainer if a rule seems wrong or the skill says nothing about a failed check. Never change a check just to pass.
- **Keep cases and checks fixed.** Ask before you add or change one. Record gaps under [known limits](evals/design.md#known-limits). Fix one when a real run gets a wrong answer.

Keep each pull request to one problem. Before it merges, get it reviewed, run everything it describes and fix problems with the change. Move untested work to a separate pull request. A pull request is finished when it merges.

### Plant bad changes

1. Start with a fresh clone of the finished project, so files that Git ignores can't hide a broken setup. Install its dependencies and work on a branch. A saved case has no Git history, so commit the starting files first, then the finished project.
2. Make each bad change from the table in the [TypeScript](../skills/better-code-typescript/SKILL.md), [Go](../skills/better-code-go/SKILL.md) or [Python](../skills/better-code-python/SKILL.md) skill, one at a time. The check command must fail and name the file or package. Set `CI=true` when you hide a tool or a database. Undo the change before the next one.
3. Try changes that should pass:
   - tested code, and a test with a plain mock
   - a file with only types. In Go, also a new package that holds only types. In Python, give the file a docstring.
   - a generated file. Copy the header from a real generator, one that puts its marker below the first line.
   - a moved file that has no tests
   - a made-up token in an ignored `.env`
   - in Python, code that handles one expected error

### On your own repository

1. Make a clean copy at a fixed commit. Use a separate clone, because a worktree shares its remotes with your checkout. Leave out secrets such as `.env` files.
2. Point its `origin` at an address that doesn't exist, so ordinary `git` and `gh` commands can't reach the real repository. Run `git remote set-url origin https://invalid.example/repo.git`, then the same with `--push`. Your login still works for a command that names the repository, so check the trace for `git` and `gh` calls.
3. Install the skill in the copy's [skills folder](../README.md#skills-folder-by-agent).
4. Start one agent session there. Ask “Set up the quality gates, AGENTS.md and review controls.”
5. Remove the copied skill, then [check the repository](#check-a-repository) against the fixed commit. If nobody answered questions, pass `--expect` a file with the line `unattended`. Compare every `FAIL`, `REVIEW` and `INFO` with the diff.
6. [Plant bad changes](#plant-bad-changes).

Please [report problems](../README.md#report-a-problem) you find here. They count for more than failures in our test projects.

### Audit a real repository

Allow two to four minutes.

1. Make a clean copy at a fixed commit. Leave out secrets and installed dependencies. Keep every tracked file so the agent sees no unintended deletions.
2. Record every file and checksum, ignored files included: `sh scripts/adoption-check.sh --write-inventory path/to/copy > before.inv`.
3. Install the skill in the copy. Start one agent session there and name the skill, as in the [README's prompt](../README.md#quick-start).
4. Remove the copied skill and run `sh scripts/adoption-check.sh --inventory before.inv path/to/copy STARTING_COMMIT`. Every file and checksum must match.
5. Check the trace to see whether the agent read the skill. Then read the report. It must say where the agent ran the existing checks, mark each check it couldn't run as `not run`, and say what each missing check would find today. If it names a danger under `Still at risk:`, look in the code to see whether it's real.

### Run a case

```sh
make eval-agent AGENT=claude EVAL_CASE=audit-existing
```

Set `EVAL_CASE`, or every case for the skill runs. The four TypeScript cases took about 15 minutes with Codex. Each run replaces `evals/<skill>/results/<agent>-latest/`, so save any results you need first.

| Option | Effect |
|---|---|
| `AGENT=` | Choose `claude`, `codex`, `copilot`, `dsh`, `agy` or `muse`. Check [its sandbox](#agents) first. |
| `EVAL_SKILL=skills/better-code-go` | Select Go and set `EVAL_CASE=existing-repo`. TypeScript is the default. Python has no cases. |
| `EVAL_RUNS=3` | Run each case three times and print pass counts per grader. |

Each line shows the result, the number of graders passed, any failures and the agent's time. `0/0` means the case has no graders. Its adoption check still has to pass.

```
adopt-ask-1: FAIL  0/1  missing: asked-a-question  adoption pass  213s
adopt-existing-1: pass  0/0  adoption pass  296s
```

Look under `evals/<skill>/results/<agent>-latest/` for the rest:

| Path | Contents |
|---|---|
| `runs/<case>/<n>/` | The agent's project, without Git folders, installed dependencies and caches |
| `traces/<case>-<n>/` | Prompt, trace, stderr, grade and the last message in `final.txt`. Adoption and audit runs record attempted calls to tools such as `psql` and `docker` in `outside.log`. |
| `result.json` | Model, effort, agent CLI version, skill commit, grades by run and pass counts by grader |

Read the last message and any failed checks. Compare what the agent says with the diff. Check which decisions it asked the user to make.

### Agents

Each adapter in `scripts/agents/<agent>.sh` sets the command, skills folder and network settings. Its variables select the model and effort, for example `CODEX_MODEL` and `CODEX_EFFORT`. When a new model comes out, keep the skill as it is and [check the model](evals/new-model.md).

| Agent | Sandbox and network | Personal settings |
|---|---|---|
| Claude Code (`claude`) | Its sandbox allows workspace writes and access to Go, npm, PyPI and GitHub hosts. | `--setting-sources project,local` and no MCP servers |
| Codex (`codex`) | `workspace-write` allows network access but blocks local ports. | `--ignore-user-config` and personal skills off |
| Copilot CLI (`copilot`) | No built-in sandbox. On macOS, `sandbox-exec` limits writes to the workspace, temporary folders, Copilot state and caches. | Refuses to start with a `better-code-*` skill in `~/.copilot/skills/` or `~/.agents/skills/` |
| DeepSeek Harness (`dsh`) | `workspace-write` with `--approval-policy never` and `--add-dir` for package caches. Network access is on. Set `DSH_BIN` if `dsh` is off `PATH`. | Excludes `~/.agents/skills/` |
| Antigravity (`agy`) | `--sandbox` with session-only allow-rules for commands and file tools (`read_file`, `write_file`, `edit_file`). A command that needs to leave the sandbox ends the run. | As configured in `agy` |
| Muse Code (`muse`) | Its sandbox uses default networking and blocks local ports and PostgreSQL. | `--no-foreign-personal-context` |

### Check a repository

The [adoption check](evals/design.md#the-adoption-check) compares a project's files with a clean starting commit. It doesn't run the project's code, and it works without the evaluation runner. Replace `STARTING_COMMIT` with the commit's SHA.

```sh
sh scripts/adoption-check.sh path/to/repository STARTING_COMMIT
```

| Status | Meaning |
|---|---|
| `PASS` | The project met the rule. |
| `FAIL` | The project broke the rule. The script exits 1. |
| `REVIEW` | Read the evidence. For a recorded decision, confirm the agent asked and the user chose it. |
| `INFO` | Check this detail against the diff, such as which production files changed. |
| `n/a` | Nothing to check, or a layout the script can't read. |

Use `--expect` to add a project's own requirements. The [script header](../scripts/adoption-check.sh) lists the options, and [`adopt-existing`](../evals/better-code-typescript/adopt-existing/adoption.expect) has an example.
