# Contributing

## Changing a skill

1. Run the [cases that cover the change](#regression-evals) and save the results.
2. Edit the source below. Run `make sync` after changing shared files. It overwrites generated blocks and shared template copies.
3. Run `make check`. Repeat the same cases with the same model, effort and judge.
4. If agent behaviour changed, run the [pre-merge evaluations](#before-merging). Explain the change and the reason in the commit message.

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
| Rule IDs and skipped tests | `test-rule-coverage.sh`, `test-python-rules.sh`, `test-skipped-tests.sh` |
| Coverage thresholds | `test-go-coverage.sh`, `test-python-coverage.sh`, `test-typescript-coverage.sh` |
| TypeScript rule listing and audit signatures | `test-typescript-gates.sh` |
| Python and TypeScript secrets | `test-secrets.sh` |
| TypeScript mutation reports | `test-mutation-reports.sh` |

Some suites simulate a tool's output and exit status to check how the wrapper responds. Each suite's header lists its test doubles. Run [the generated projects in CI](#check-a-result) to check the integration with real tools.

Register each new template in [test-gate-inventory.sh](../scripts/test-gate-inventory.sh). For an executable wrapper, add its suite to [make check](../Makefile) too. List other files as assets.

## Regression evals

Use `jq` and a signed-in Claude Code CLI for `make eval`. For other CLIs, see [Every agent, one runner](#every-agent-one-runner).

### Before merging

For changes to agent behaviour, run all greenfield cases and check the generated projects in CI. Repeat for Go, Python and TypeScript if the change is shared.

**The gate targets push a temporary branch and workflow to `origin`.** Sign in to `gh` and check that you can push with the `workflow` scope.

```sh
make eval
make eval-gates
```

Go is the default. Pass the same `EVAL_SKILL` to both commands for Python or TypeScript.

```sh
make eval EVAL_SKILL=skills/better-code-python
make eval-gates EVAL_SKILL=skills/better-code-python
```

The default set runs `plain-prompt`, `ci-setup` and `feature-work` independently. Include brownfield cases for changes to the skill description, scope, adoption guidance or how agents handle existing repository files and CI. The Go fixtures cover a routine fix (`existing-repo`) and adoption (`adopt-existing`).

The existing `real-repo-*` and `real-bug-*` cases are due to be replaced.

| Option | Effect |
|---|---|
| `EVAL_SET=brownfield` or `EVAL_SET=all` | Run only brownfield cases or both sets. |
| `EVAL_CASE=adopt-existing` | An exact name overrides the set. A quoted glob such as `EVAL_CASE='feature-*'` filters within the set. |
| `EVAL_RUNS=3` | Repeat each case three times. The default is once. |
| `EVAL_MODEL=claude-opus-5-5 EVAL_EFFORT=medium` | These are the defaults for `make eval` and `make eval-full`. |

### Check a result

`make eval` runs `claude plugin eval` with the skill. It stages the skill and selected cases under `.eval-stage/` and leaves out `verify/`. Save `evals/<skill>/results/latest.json` before rerunning, or set `EVAL_RESULT` to a separate JSON path.

Check both sources of evidence and report any disagreement.

- **Graders** read files and traces. A grader may find a `rules` target in a Makefile without knowing whether it ran. Compare [results](results.md) only when the judge matches.
- **CI** runs each generated project's `make check` or `npm run check`, or its hidden `verify/verify.sh` when present. Keep these runs in CI because they execute agent-written code. Check the job logs for failures. The rule coverage summary is informational.

`make eval-gates` reads the latest result for the skill, regardless of set. For an earlier run, keep its workspaces and pass `RESULT=path/to/result.json`. Runs without a trace are skipped. The script pushes an `eval/<timestamp>` branch, prints a row per project and deletes the branch.

Inspect any row marked `filled-in`. [eval-deps.sh](../scripts/eval-deps.sh) changed files before CI ran the checks. It can refresh locks, bootstrap Go tools or run `ruff format` on greenfield Python projects. A CI failure still counts if the local sandbox lacked a required service.

### Adding cases and graders

Start with the [plain prompt](../evals/better-code-go/plain-prompt/prompt.md) or the [Go adoption case](../evals/better-code-go/adopt-existing/case.yaml). Keep cases in `evals/<skill>/<case>/` so installed skills carry no evaluations.

| File | What to supply |
|---|---|
| `prompt.md` or `case.yaml` | Prompt and timeout. Use YAML for a scaffold, turn limit or allowed tools. Keep the YAML prompt on one line in double quotes for the agent runner. |
| `graders/*.md` | One pass/fail criterion per file. Use `llm` for model judgment. |
| `scaffold.sh` | Prepare the workspace if needed. Set `context.scaffold_script` in YAML. Put reusable projects in `evals/<skill>/fixtures/`. |
| `brownfield` | Add this marker to put the case in the brownfield set. |
| `verify/` | Put hidden tests and their `verify.sh` here. |

Test a new or changed grader with and without the skill. Count it only after it fails on the baseline or on deliberately bad output.

```sh
make eval-full EVAL_CASE=adopt-existing
make eval-gates EVAL_COLLECT_ARMS="with without"
```

### Offline caches and cleanup

Claude's plugin sandbox uses a separate home per run. Scaffolds can seed dependencies before the offline run with `seed-go-cache.sh`, `seed-uv-cache.sh` or `seed-npm-cache.sh` in the skill's eval directory.

After grading, `make eval` and `make eval-full` remove caches, temporary files and installed dependencies. They keep the workspace, trace and config. Use `make eval-clean RESULT=path/to/result.json` for older runs.

## Every agent, one runner

Use the same cases and graders with `claude`, `codex`, `copilot`, `dsh`, `agy` or `muse`. The skill, set, case and repeat options work as above. Check the [agent's sandbox and judge settings](evals/other-agents.md) first.

```sh
make eval-agent AGENT=codex
make eval-gates-agent AGENT=codex
```

Save `evals/<skill>/results/<agent>-latest/` before rerunning. The runner replaces the whole directory. Pass a saved directory as `RESULT` to `make eval-gates-agent`.

## How a skill is tested

1. **Baseline.** Give fresh agents empty folders without the skill. Ask one for a room-booking API that prevents overlaps and another for a to-do API. Identify missing checks and instructions.
2. **Explicit prompt.** Repeat the booking task with the skill. Check that the project addresses the gaps and passes its check command.
3. **Plain prompt.** Give the task without a `CLAUDE.md` pointer. Check whether the description triggers the skill.
4. **Feature work.** Ask a later agent to extend the project. Check for rules written before code, tests named after rules, high-risk locations and logged mistakes. Remove a guard and confirm a test fails.
