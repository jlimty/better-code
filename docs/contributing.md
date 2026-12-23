# Contributing

Use a full clone so you have `shared/`, `scripts/` and `evals/`. The [decision records](adr/README.md) explain the project's product, adoption and evaluation choices.

```sh
git clone https://github.com/jlimty/better-code.git
cd better-code
```

## Changing a skill

Edit the source for the change. After editing shared files, run `make sync`. It overwrites generated blocks and shared template copies in the Python skill.

| What to change | Where to edit |
|---|---|
| Description, instructions and verification steps | `skills/better-code-<lang>/SKILL.md` |
| Python: language and CI details, and text only some projects need | The skill's `references/` |
| Python: files copied into projects | `shared/templates/` if the file is there, otherwise the skill's `templates/` |
| Text between `<!-- shared:NAME -->` and `<!-- /shared:NAME -->` | `shared/blocks/NAME.md`. Each skill must include the blocks in [shared/required-blocks](../shared/required-blocks), unless [shared/standalone-skills](../shared/standalone-skills) lists it. |

The TypeScript and Go skills are one file each, with no shared blocks. They say what a project's checks must catch, how to prove it and what the user decides. The agent picks the tools and writes the checks ([why](adr/0009-typescript-skill-is-a-contract.md)). Keep both skills short and don't add scripts, templates or tool settings. Change them when a real project lets a bad change through or blocks real work. Don't edit them just to polish the wording. The two skills share much of the same wording. When you change one, check whether the other needs the same change. Check both when you change a shared rule.

Keep each `SKILL.md` under **16,000 bytes** and each file in `references/` under **18,000 bytes**. After compaction, Claude Code restores only [the first 5,000 tokens](https://code.claude.com/docs/en/skills) of each skill, roughly 14,000–16,000 bytes here. For Python, put instructions only some projects need, such as database and HTTP server gates, in `references/`. Link to it from `SKILL.md` and say when to read it.

Explain what changed and why in the commit message. Follow the [pre-merge rules](#before-merging).

## Gate tests

Run `make check` locally. CI runs it on pull requests and pushes to `main`. It checks each skill's frontmatter and size. It tests the sync and evaluation scripts and the gate templates. It also checks the list of templates and looks for differences from `shared/`. The TypeScript and Go skills have no templates, so `make check` can't show whether their setups work. [Run an agent](#evaluations) and [plant bad changes](#plant-bad-changes) to find out.

You'll need `make`, Git, Node.js, `python3`, `jq` and [uv](https://docs.astral.sh/uv/) 0.11.32. Python suites install locked dependencies in a temporary directory. The first run needs network access. Later runs can use the uv cache. After editing `scripts/gate-tests/pyproject.toml`, run `uv lock --project scripts/gate-tests`.

Run individual suites with `sh scripts/test-python-rules.sh` or the corresponding script below. Each suite uses a disposable directory and fails if a prerequisite is missing. Check its header for tools whose output and exit status it simulates.

| Check | Suites in `scripts/` |
|---|---|
| Evaluation scripts | `test-eval-scripts.sh`, `test-adoption-check.sh`, `test-handoff-probe.sh` |
| Rule IDs and skipped tests | `test-rule-coverage.sh`, `test-python-rules.sh` |
| Coverage thresholds | `test-python-coverage.sh` |
| Service guard | `test-needs-env.sh` |
| Python secrets | `test-secrets.sh` |
| Python lint baseline | `test-python-lint-baseline.sh` |

Register each new template in [test-gate-inventory.sh](../scripts/test-gate-inventory.sh). Add each executable wrapper's suite to [`make check`](../Makefile). List other files as assets.

## Evaluations

Agent evaluations run separately from `make check`. You need `jq` and a signed-in agent CLI. See the [evaluation design](evals/design.md) for what each case checks and where it can miss a problem.

### Before merging

**Run `make check` for every change.** Whenever you edit the TypeScript skill, **run `audit-existing` first**. Allow about 2 minutes for the audit and at least 5 minutes for an adoption run. Fix any failure before starting longer cases. A pass covers [only part of the audit](evals/design.md#the-audit-case). Run all other cases the change requires.

Choose cases by the behaviour at risk. Only the Python skill uses the shared instructions, so the TypeScript and Go cases can't test them.

| Change | Cases to run |
|---|---|
| TypeScript adoption guidance, existing files or CI | `adopt-ask` and `adopt-existing`, plus one run on a [clean copy of a real repository](#on-your-own-repository) |
| Skill description or scope | One TypeScript adoption case and one routine Go task (`existing-repo`) |
| The audit rule or the README's description of what an audit reports | TypeScript `audit-existing`, plus one [audit of a real repository](#audit-a-real-repository) |
| New-project instructions | TypeScript `plain-prompt` |
| Python reference commands or Makefile snippets | None if `make check` extracts and proves the snippet (`test-python-coverage.sh`) |
| Non-trivial shared, Go or Python instructions | One manual smoke or adoption run on a clean Go or Python repository |
| Template or script | None if its test suite proves the change |

The cases don't test the gates an agent builds. After a TypeScript or Go setup, [plant bad changes](#plant-bad-changes) in the project.

Run each required case once and expect it to pass. Report counts such as “1 of 1”. A single run cannot establish a fix or regression. When fixing a failure seen on a specific model or effort tier, run that model and effort rather than only a stronger tier.

- **Investigate failures.** Fix problems caused by your change. Record unrelated failures as open items in the pull request. They don't block the merge. Do not rerun against `main` to settle a failure.
- **Follow the skill's rules.** Ask the maintainer if a rule seems wrong or the skill says nothing about a failed check. Never change a check just to pass.
- **Keep cases and checks fixed.** Ask before adding or changing one. Record gaps under [known limits](evals/design.md#known-limits). Fix a gap when it gives the wrong answer on a real run.

Keep each pull request to one problem. Get it reviewed, run everything it describes and fix problems with the change before merging. Move untested work to a separate pull request. The pull request is complete when it merges.

### Run a case

```sh
make eval-agent AGENT=claude EVAL_CASE=audit-existing
```

**Set `EVAL_CASE`.** Omitting it runs every case for the skill. The four TypeScript cases took about 15 minutes with Codex. Other agents may take longer.

**Save any results you need before rerunning.** `make eval-agent` replaces `evals/<skill>/results/<agent>-latest/`, even when you select a different case.

| Option | Effect |
|---|---|
| `AGENT=` | Choose `claude`, `codex`, `copilot`, `dsh`, `agy` or `muse`. Check [its sandbox](#agents) first. |
| `EVAL_SKILL=skills/better-code-go` | Select Go and set `EVAL_CASE=existing-repo`. TypeScript is the default. Python has no cases. |
| `EVAL_RUNS=3` | Run each case three times and print pass counts per grader. |
| `EVAL_PROBE=1` | After a clean agent exit on `plain-prompt`, install dependencies and run the [handoff probe](#check-a-repository). **This runs code the agent wrote.** Off by default. The probe needs rule IDs, which the TypeScript skill no longer adds, so leave it off for now. |

Each line shows the result, number of graders passed, any failures and elapsed agent time.

```
adopt-ask-1: FAIL  0/1  missing: asked-a-question  adoption pass  213s
adopt-existing-1: pass  0/0  adoption pass  296s
```

`0/0` means the case has no graders. Its adoption check still has to pass.

### Read the results

Look under `evals/<skill>/results/<agent>-latest/`.

| Path | Contents |
|---|---|
| `runs/<case>/<n>/` | The agent's project after cleanup removes Git folders, installed dependencies and caches |
| `traces/<case>-<n>/` | Prompt, trace, stderr and grade. Probe runs add `probe.txt`. Adoption and audit runs record attempted calls to tools such as `psql` and `docker` in `outside.log`. |
| `traces/<case>-<n>/final.txt` | Final message, if the adapter saves it |
| `result.json` | Model, effort, agent CLI version, skill commit, grades by run and pass counts by grader |

Read the final message when available. Compare the agent's claims with the diff and check which decisions it put to the user. Read failed checks too. The agent may have had good reason to omit a gate.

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

All six adapters save a final message in `final.txt` (`codex` writes it directly via `-o`; the other five extract it from the JSON trace via `agent_final()`).

### Check a repository

Both scripts work independently of the evaluation runner.

**[Adoption check](evals/design.md#the-adoption-check).** Compare the working tree with a clean starting commit without running project code. Replace `STARTING_COMMIT` with its SHA.

```sh
sh scripts/adoption-check.sh path/to/repository STARTING_COMMIT
```

| Status | Meaning |
|---|---|
| `PASS` | The project met the rule. |
| `FAIL` | The project broke the rule. The script exits 1. |
| `REVIEW` | Inspect the evidence. For a recorded decision, confirm the agent asked and the user chose it. |
| `INFO` | Check this detail against the diff, such as which production files changed. |
| `n/a` | Nothing to check or an unsupported layout. |

Use `--expect` to add project requirements. The [script header](../scripts/adoption-check.sh) lists the options. See the [adopt-existing example](../evals/better-code-typescript/adopt-existing/adoption.expect).

**[Handoff probe](evals/design.md#the-handoff-probe).** Use it for projects with rule IDs, such as those set up with the Python skill. This runs the project's check command, including code the agent wrote. Read the repository first and install its dependencies.

```sh
sh scripts/handoff-probe.sh --spec docs/spec.md path/to/repository "make check"
```

#### Plant bad changes

In TypeScript and Go projects, the agent writes the checks. Our scripts can't recognise them, so test what they catch.

1. Start with a fresh clone of the finished project and install its dependencies. A saved case has no Git history, so commit the starting files first, then the finished project. Work on a branch.
2. Make each change from the table in the [TypeScript](../skills/better-code-typescript/SKILL.md) or [Go](../skills/better-code-go/SKILL.md) skill, one at a time. The check command must fail and name the file or package. Set `CI=true` when you hide a tool or a database. Undo the change before the next one.
3. Try changes that should pass. Include tested code, a test with a plain mock, a file with only types, a generated file, a moved file that has no tests and a made-up token in an ignored `.env`. Copy the generated file's header from a real generator. Choose a header with the marker below the first line. In Go, also try a new package that holds only types.

#### On your own repository

1. Start with a clean copy at a fixed commit: a separate clone, not a worktree, which shares its remotes with your checkout. Exclude secrets such as `.env` files. Point its `origin` at an address that does not exist (`git remote set-url origin https://invalid.example/repo.git`, then the same with `--push`), so the agent's ordinary `git` and `gh` commands don't reach the real repository. Your login still works for a command that names the repository, so check the trace for `git` and `gh` calls.
2. Install the skill in the copy's [skills folder](../README.md#skills-folder-by-agent).
3. Start one agent session there. Ask “Set up the quality gates, AGENTS.md and review controls.”
4. Remove the copied skill before grading.
5. Run the adoption check against the fixed commit. If nobody answered questions, pass `--expect` a file containing the line `unattended`. Compare every `FAIL`, `REVIEW` and `INFO` with the diff.
6. For TypeScript and Go, [plant bad changes](#plant-bad-changes) in a fresh clone so untracked or ignored files can't hide a broken setup. For Python, run the handoff probe there with the gate command from the agent's report.

Please [report problems](../README.md#report-a-problem) you find here. They carry more weight than fixture failures.

#### Audit a real repository

Allow about two to three minutes. Check for ignored files as well as changes Git can see.

1. Start with a clean copy at a fixed commit. Exclude secrets and installed dependencies. Keep every tracked file so the agent sees no unintended deletions.
2. Snapshot every file and checksum (including ignored files): `sh scripts/adoption-check.sh --write-inventory path/to/copy > before.inv`.
3. Install the skill in the copy. Start one agent session there. Ask “Audit the quality gates, CI and review controls. Don't change anything.”
4. Remove the copied skill and run `sh scripts/adoption-check.sh --inventory before.inv path/to/copy STARTING_COMMIT`. Every file and checksum must match — ignored build output and caches included.
5. The prompt doesn't name the skill. Check the trace to see whether the agent read it. Then check that the report says where the agent ran the existing checks and marks each check it couldn't run as `not run`. For TypeScript and Go, it must also say what each missing check would find today.
