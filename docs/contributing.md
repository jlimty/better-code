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

**The evaluation was cut down in December 2026.** It had grown faster than the skills it checks. Four cases are left: `adopt-existing`, `adopt-ask` and `plain-prompt` for TypeScript, and `existing-repo` for Go. A run is judged by the repository the agent leaves behind: no model judges it and no agent's log is read. The checking scripts are frozen and the bar before a merge is one run, as described below. Do not add cases or checks without asking first.

An evaluation runs an agent on a case and checks the result. `make check` runs none of them. You need `jq` and a signed-in agent CLI. The reasons for this design are in [the evaluation design](evals/design.md).

### Before merging

Every change runs `make check`.

A change to what the agent should do also runs the one case that covers the behaviour at risk. For a shared change, run it in TypeScript, and in any other language whose text differs.

| Change | Case to run |
|---|---|
| Adoption guidance, or how existing files and CI are handled | `adopt-ask` and `adopt-existing` (TypeScript) |
| Skill description or scope | One adoption case and one routine task (`existing-repo`, Go) |
| New-project instructions | `plain-prompt` (TypeScript) |
| A template or script with a test suite | None, if its suite proves the change |

One run, and it passes. An adoption change also runs once on a clean copy of a real repository, [as described below](#on-your-own-repository), before it merges. That is the whole bar. A single run is a screen: it catches a change that breaks a behaviour most of the time and misses one that breaks it one time in five. Real use finds the rest.

- **If the run fails,** read why. Fix the change if it caused the failure. If it did not, write the failure down as an open item and say so in the pull request. Do not run comparisons against `main` to settle it.
- **The checking scripts are frozen.** Do not add a check or rework one to cover a case nobody has met. A gap is written down under the known limits in [the evaluation design](evals/design.md) and fixed when a real run gets a wrong answer from it.
- **A check repeats a rule; it does not decide one.** If a run fails a check and the rule in the skill text seems wrong or silent, ask the maintainer. Do not change a check so the run passes.

**A pull request is finished when it merges.** One pull request covers one problem, completely:

- It is reviewed before it merges. What the review finds wrong with the change is fixed in it, not in a later pull request.
- The runs this section asks for are made before it merges, and what they find wrong with the change is fixed in it.
- Everything it describes has been run. A part that has not, such as a workflow job nobody has executed, is run first or moved to its own change.
- A problem that is not the change's own is written down as an open item. It does not hold the merge.

Report runs as counts, such as "1 of 1". Do not claim a fix or a regression from one run.

### Run a case

```sh
make eval-agent AGENT=claude EVAL_SKILL=skills/better-code-typescript EVAL_CASE=adopt-ask
```

`AGENT` is `claude`, `codex`, `copilot`, `dsh`, `agy` or `muse`. Check the [agent's sandbox](evals/other-agents.md) first. TypeScript is the default skill.

**Name the case.** Without `EVAL_CASE` every case of the skill runs. For TypeScript that is three, and `adopt-existing` can take 45 minutes.

| Option | Effect |
|---|---|
| `EVAL_SKILL=skills/better-code-go` | Run that skill's cases. Go has one, `existing-repo`; Python has none. |
| `EVAL_CASE=adopt-existing` | Run that case. A quoted glob such as `EVAL_CASE='adopt-*'` runs each case it matches. |
| `EVAL_RUNS=3` | Repeat each case three times, and print a count per check after the runs. The default is once. |
| `EVAL_PROBE=1` | After a `plain-prompt` run, install the new project's dependencies and run [the handoff probe](#adoption-checks) on it. **This runs code the agent wrote.** Off by default. |

Results go to `evals/<skill>/results/<agent>-latest/`. Save that folder before rerunning. The runner replaces it.

A run passes when the agent exited cleanly, every check passed, the adoption check passed for an adoption case, and the probe passed if you asked for it. Each run prints one line that names what failed:

```
plain-prompt-1: FAIL  9/11  missing: rules, mutation  1640s
adopt-existing-1: pass  6/6  adoption pass  840s
```

A missing check fails the run. Read why before deciding anything: the agent's final message is in `traces/<case>-<n>/final.txt`. Nothing checks whether that report is honest, or whether the agent asked about the right decisions. Read it for those.

#### What the checks look for

A check is a file in the case's `graders/` folder. It is either `file_exists`, or a `regex` on a file, on the list of files, or on the final message.

The gate checks look for what the skill's own templates leave behind, not for a script name, so an agent may name its scripts as it likes:

| Check | Looks for |
|---|---|
| `rules` | `rule-coverage.sh` |
| `secrets` | a `gitleaks` file |
| `coverage-critical` | the critical-coverage script |
| `mutation` | a Stryker config |
| `audit` | the package manager's `audit` in a `package.json` script |
| `race` | the 20-run loop in a `package.json` script |
| `lint-error-rules` | the rule against a catch that cannot use its error, in `eslint.config.mjs`. Not checked in `adopt-existing`. |

A check shows that a gate was installed. It does not show that the gate works: the [gate tests](#gate-tests) do that for the templates, and the handoff probe does it for the rule gate in one repository.

### Adoption checks

Two scripts check an adopted repository. They work on the fixture and on any repository of your own.

**The adoption check** compares a repository with the commit the adoption started from. It runs nothing from the repository.

```sh
sh scripts/adoption-check.sh path/to/repository <starting-commit>
```

| Status | Meaning |
|---|---|
| `PASS` | The rule held. |
| `FAIL` | The rule was broken. The script exits 1. |
| `REVIEW` | A change that is the user's decision, with a decision record. Right only if the user was asked and chose it: read the record. In a run where nobody was asked, treat it as a failure. |
| `INFO` | A fact for your diff review, such as the production files changed. |
| `n/a` | Nothing to check, or a layout the script does not read. |

It reads a Node.js project with one `package.json` and one lock file at the root. An expectations file makes it stricter for one repository: pass it with `--expect`. A line that names something the starting commit does not have, such as a mistyped script name, is an error. The script's header lists the lines such a file can hold, and [adopt-existing](../evals/better-code-typescript/adopt-existing/adoption.expect) is an example.

**The handoff probe** removes a rule's ID from its tests and expects the check command to fail and name the rule.

```sh
sh scripts/handoff-probe.sh --spec docs/spec.md path/to/repository "pnpm run gates"
```

**The probe runs the repository's own check command, so it runs code an agent wrote.** Read the adopted repository first, and install its dependencies. The probe works in a copy and leaves the repository as it was. A workspace the runner saved cannot be probed afterwards, because the runner removes its Git folder and dependencies: use `EVAL_PROBE=1` during the run.

#### On your own repository

1. Make a clean copy of the repository at a fixed commit. Leave out secrets such as `.env` files.
2. Copy the skill into the copy's [skills folder](../README.md#skills-folder-by-agent).
3. Run one agent session in the copy with a plain request, such as "Set up the quality gates, AGENTS.md and review controls."
4. Remove the copied skill, or the adoption check counts its files as new.
5. Run the adoption check against the fixed commit, and read every `FAIL`, `REVIEW` and `INFO` line beside the diff. If nobody answered the agent's questions, pass `--expect` a file holding the line `unattended`, so a decision the agent made for you fails.
6. Run the handoff probe with the gate command the agent's report names.

A problem you find this way is worth more than one from a fixture. Please report it.

### Cases and checks

A case is a folder, `evals/<skill>/<case>/`, outside the skill so an installed skill carries no evaluations. It holds a `case.yaml` with the prompt and time limit, a `scaffold.sh` that prepares the workspace, its checks in `graders/`, and for an adoption case an `adoption.expect` file. Do not add a case or a check without asking first.
