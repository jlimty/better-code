# Contributing

Change a skill when a real project lets a bad change through or blocks valid work. Use a full clone for the scripts and evaluation cases.

```sh
git clone https://github.com/jlimty/better-code.git
cd better-code
```

Edit `skills/better-code-<lang>/SKILL.md`. Keep it under 16,000 bytes. Describe [what the checks must catch](adr/0003-gates-defined-by-what-they-catch.md) and how to prove it. Leave tools and settings to the agent. Check whether the other two skills need the change. Explain why in your commit message.

## Repository checks

Run `make check` for every change. It checks each skill's header and size and tests the evaluation scripts. You need `make`, Git, `python3` and `jq`.

To run either suite separately, use `sh scripts/test-eval-scripts.sh` or `sh scripts/test-adoption-check.sh`.

## Evaluations

### Before merging

Run each relevant [case](#run-a-case) once. For TypeScript skill edits, run `audit-existing` first.

| Change | What to run |
|---|---|
| TypeScript guidance on existing projects, files setup adds or changes, or automated pull request checks (CI) | `adopt-ask`, `adopt-existing` and one [setup on a real repository](#set-up-a-real-repository) |
| Substantial Go or Python changes | One manual check or setup on a clean repository in that language |
| New projects | TypeScript `plain-prompt` |
| Audit rule or README audit claims | TypeScript `audit-existing` and one [real audit](#audit-a-real-repository) |
| Skill description or scope | One TypeScript setup case and Go `existing-repo` |
| Script covered by its tests | `make check` alone |

[Plant bad and harmless changes](#plant-bad-changes) after every setup.

Investigate each failure. Use the same model and effort level to reproduce it. Fix any you caused. Don't rerun against `main`. Report pass counts in the pull request. List unrelated failures there without blocking the merge.

Get approval before changing or adding cases or checks. Record gaps under [Known limits](evals/design.md#known-limits). Fix a gap when it gives a real run the wrong grade.

Keep each pull request to one problem. Run everything it describes and get it reviewed. Put untested work in a separate pull request.

### Run a case

Sign in to your agent's command-line tool. Save any results you need from `evals/<skill>/results/<agent>-latest/`. Each run replaces that folder.

```sh
make eval-agent AGENT=claude EVAL_CASE=audit-existing
```

| Option | Effect |
|---|---|
| `AGENT=` | Choose `claude`, `codex`, `copilot`, `dsh`, `agy` or `muse`. |
| `EVAL_CASE` | Omit to run every case for the skill. |
| `EVAL_SKILL=skills/better-code-go` | Select Go with `EVAL_CASE=existing-repo`. TypeScript is the default. |
| `EVAL_RUNS=3` | Run each case three times and print pass counts for each check in `graders/`. |

Check [`scripts/agents/<agent>.sh`](../scripts/agents/) for file and network permissions. To [test another model](evals/new-model.md), use settings such as `CODEX_MODEL` and `CODEX_EFFORT`. Set `DSH_BIN` if `dsh` is off `PATH`.

Copilot has no built-in sandbox. On macOS, `sandbox-exec` limits where it can write. Copilot runs refuse to start with personal `better-code-*` skills installed.

Read `result.json` for grades. With `0/0`, only the [adoption check](evals/design.md#the-adoption-check) grades the files. Compare `traces/<case>-<n>/final.txt` with the project in `runs/<case>/<n>/`.

### Plant bad changes

1. For a saved case without Git history, commit the starting files first, then the finished project.
2. Take a fresh clone of the finished project to exclude ignored files. Install dependencies as CI does and work on a branch.
3. Try the bad changes in the [TypeScript](../skills/better-code-typescript/SKILL.md), [Go](../skills/better-code-go/SKILL.md) or [Python](../skills/better-code-python/SKILL.md) proof table one at a time. Set `CI=true` when hiding a tool or database.
4. Run the project's check command after each bad change. It must fail and name the file or package at fault. Undo each change before the next.

The command must also pass with each harmless change below.

- Tested code using the project's usual mocks or fakes
- A file containing only types, with a docstring in Python. In Go, also try a package containing only types.
- A generated file with a real generator's marker below the first line
- A moved file without tests
- A made-up token in an ignored `.env`
- In Python, code handling one expected error

### Prepare a real repository

Use a separate clone at a fixed commit. A worktree shares remotes with your checkout. Keep all tracked files. Don't copy installed dependencies or secrets such as local `.env` files. Keep the agent's sandbox and permission prompts on.

Run `git remote set-url origin https://invalid.example/repo.git`, then repeat with `--push`. Your login still works if a command names the real repository. Check the session log for `git` and `gh` calls.

### Set up a real repository

1. [Prepare a clone](#prepare-a-real-repository). Install the skill in the [project skills folder](../README.md#skills-folder-by-agent).
2. Start one session there. Ask “Set up the quality gates, AGENTS.md and review controls.”
3. Remove the copied skill and [check the repository](#check-a-repository). [Report problems](../README.md#report-a-problem).

### Audit a real repository

1. [Prepare a clone](#prepare-a-real-repository). In the better-code repository, run `sh scripts/adoption-check.sh --write-inventory path/to/copy > before.inv` to record the clone's files, including ignored ones.
2. Install the skill in the clone. Start one session there with the [audit prompt](../README.md#audit-an-existing-project).
3. Remove the copied skill. Run `sh scripts/adoption-check.sh --inventory before.inv path/to/copy STARTING_COMMIT`. Every file and checksum must match.
4. Check the session log. Did the agent load the skill and try the checks in a copy outside the project?
5. Compare the report with the code. It should mark each item as present, missing or weak, with file and line. Verify what missing checks would find today. Look for an explanation of each `not run` or `not available` result. Verify the risks under `Can still go wrong:`. The report must end with `Not checked:` and the skill's warning word for word.

### Check a repository

Run the adoption check with the starting commit's ID.

```sh
sh scripts/adoption-check.sh path/to/repository STARTING_COMMIT
```

If nobody was available to answer questions, use `--expect` with a file containing `unattended`. See the [options](../scripts/adoption-check.sh) and [example](../evals/better-code-typescript/adopt-existing/adoption.expect).

Compare the output with the changes.

| Result | Meaning |
|---|---|
| `PASS` | The rule held. |
| `FAIL` | The rule failed. The script exits 1. |
| `REVIEW` | Read the evidence. Confirm the user made any recorded decision. |
| `INFO` | Verify the detail reported. |
| `n/a` | Nothing to check or an unsupported layout. |
