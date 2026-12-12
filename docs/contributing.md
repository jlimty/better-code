# Contributing

## Changing a skill

1. Run the [cases that cover the change](#regression-evals) before editing. Save the result for comparison.
2. Edit the source below. Run `make sync` after any shared change.
3. Run `make check`. Repeat the same cases with the same model, effort and judge.
4. For changes to agent behaviour, run the [pre-merge evals](#before-merging). Record what changed and why in the commit message.

| What to change | Where to edit |
|---|---|
| Skill description, instructions and verification steps | `skills/better-code-<lang>/SKILL.md` |
| Language and CI/CD details | The skill's `references/` |
| Files copied into projects | The skill's `templates/` for language-specific files, `shared/templates/` for files common to every skill |
| Text between `<!-- shared:NAME -->` and `<!-- /shared:NAME -->` | `shared/blocks/NAME.md`. Every skill must include the blocks in `shared/required-blocks`. |

`make sync` overwrites generated blocks and shared template copies. CI runs `make check` on pull requests and pushes to `main`. It checks frontmatter, tests sync and eval scripts and the real-repo [probe scoring](evals/real-projects.md#scoring-method), runs the [gate tests](#gate-tests), then checks for drift from `shared/`. Run evals separately.

## Gate tests

`make check` runs a suite for every executable template under `skills/*/templates/`, against the shipped file in a disposable directory. Each suite is callable alone as `sh scripts/test-NAME.sh` and fails, never skips, when a prerequisite is missing.

| Suite | Templates | Real tools | Doubles |
|---|---|---|---|
| `test-rule-coverage.sh` | `shared/templates/rule-coverage.sh` and every copy | awk | none |
| `test-python-rules.sh` | Python `rule_names.py` and both fixtures' `make rules` | pytest, pytest-cov | `uv run` |
| `test-python-coverage.sh` | Python `coverage_critical.py` and both fixtures' `make test` | pytest, coverage | `uv run` |
| `test-go-coverage.sh` | Go `coverage-gate.sh` (floors, new-code baseline) and both fixtures' `make test` and `make check` | Go, `probe-attribution.py` | stand-in gates for `make check` |
| `test-skipped-tests.sh` | Go `skipped-tests.go` | Go | none |
| `test-disabled-tests.sh` | Java `DisabledTests.java` | Java | none |
| `test-typescript-coverage.sh` | TypeScript `coverage-critical.mjs` | Node | Vitest |
| `test-typescript-gates.sh` | TypeScript `rules.sh`, `secrets.sh`, `audit-signatures.sh` | Node, Git, `rule-coverage.sh` | Vitest listing, Docker, `npm audit signatures` |
| `test-jvm-rust-coverage.sh` | Java and Rust `coverage-critical.sh` | jq | `./mvnw`, `cargo llvm-cov` |
| `test-mutation-reports.sh` | TypeScript, Java and Rust mutation reporters | Node, jq | Stryker, `./mvnw`, `cargo mutants` |
| `test-gate-inventory.sh` | every template | none | none |

A double stands in for a heavyweight tool where the test concerns how the wrapper handles that tool's output and exit status. It checks the arguments the wrapper must pass and writes the tool's native report format. The header of each suite says what its doubles simulate. The doubles prove how wrappers read results, not that the real tools still produce them. Check the latter with `make eval-gates`.

`test-gate-inventory.sh` fails on a template that is neither a wrapper with a suite in `make check` nor a listed asset (documentation, a Dockerfile, a lint or scanner configuration). When you add a template, add its suite to `make check` and list it there.

Prerequisites are `make`, Git, Go, Java, Node.js, `jq` and [uv](https://docs.astral.sh/uv/) 0.11.32. The Python suites install the locked pytest, pytest-cov and coverage from `scripts/gate-tests/uv.lock` into their temporary directory. They need network access on the first run and the uv cache after that. CI installs uv with the pinned `astral-sh/setup-uv` step in `.github/workflows/check.yml`. Locally, install the same version, for example with `uv self update 0.11.32`. After changing `scripts/gate-tests/pyproject.toml`, run `uv lock --project scripts/gate-tests`.

## Regression evals

Use `jq` and a signed-in Claude Code CLI for `make eval`. For GitHub Actions, sign in to `gh` and ensure you can push to `origin` with the `workflow` scope. The gate targets push a workflow file.

### Before merging

For a change to agent behaviour, run all greenfield cases and check their projects in CI. Repeat for Go, Python and TypeScript if the change is shared.

```sh
make eval
make eval-gates
```

Go is the default. Pass the same `EVAL_SKILL` to both commands for Python or TypeScript.

```sh
make eval EVAL_SKILL=skills/better-code-python
make eval-gates EVAL_SKILL=skills/better-code-python
```

| Selection | Cases | What they check |
|---|---|---|
| Greenfield (default) | `plain-prompt`, `ci-setup`, `feature-work` | Start a project, add CI to a prepared project, then test feature work in a booking fixture. Each case runs independently. |
| Brownfield, Go fixtures | `existing-repo`, `adopt-existing` | Stay out of a routine bug fix. On request, add gates based on current coverage and preserve existing files, commands and CI job IDs. |
| Brownfield, upstream projects | `real-bug-*`, `real-repo-hey` (Go), `real-repo-grip` (Python), `real-repo-ttm` (TypeScript) | Fix upstream bugs or add gates that catch planted changes. See [cases and results](evals/real-projects.md). |

Include brownfield cases when editing the skill description, `shared/blocks/scope.md`, `shared/blocks/adoption.md` or `references/adoption.md`. Also include them for changes to how agents handle existing `AGENTS.md`, `CLAUDE.md`, check commands, CI, specs or decision records.

| Option for the eval run | Effect |
|---|---|
| `EVAL_SKILL=skills/better-code-typescript` | Select the TypeScript skill and cases. |
| `EVAL_SET=brownfield` or `EVAL_SET=all` | Run brownfield cases only or both sets. |
| `EVAL_CASE=existing-repo` | An exact name overrides the set. A quoted glob such as `EVAL_CASE='real-bug-*'` filters within the selected set. |
| `EVAL_RUNS=3` | Repeat each case three times. The default is once. |
| `EVAL_MODEL=claude-opus-5-5 EVAL_EFFORT=medium` | The defaults for `make eval` and `make eval-full`, independent of personal Claude settings. |

### Check a result

`make eval` runs `claude plugin eval` with the skill only. It stages the skill and selected cases under `.eval-stage/`, excluding `verify/`. It refuses to start while an `AGENTS.md` or `CLAUDE.md` sits in `/tmp` or a folder above it: the eval tool runs each case under `/tmp`, and Claude Code reads those files in every folder above its working directory. Reports go to `evals/<skill>/results/`. Save `latest.json` before the next run or set `EVAL_RESULT` to a separate JSON path.

- **Graders** check files, traces or model judgments. Compare [results by agent](results.md) only with the same judge.
- **CI gates** check the generated projects. `make eval-gates` reads the latest result for the skill, regardless of set. Use `RESULT=path/to/result.json` for an earlier run. Keep its workspaces. Runs without a trace are skipped.
- **GitHub Actions** runs the projects on a temporary `eval/<timestamp>` branch with PostgreSQL. The script prints a row per project and deletes the branch. Check the job log for failures and the summary for rule coverage, which is informational.

For ordinary cases, CI runs `make check` or, for TypeScript, `npm run check`. A `filled-in` row means `scripts/eval-deps.sh` changed files first. It can refresh locks, run the project's Go bootstrap script or `go get -tool` target and, for greenfield Python projects, run `ruff format`. An adoption verifier passes `--adoption`, which still resolves locks but leaves the adopted source unformatted. Inspect those changes. A failure still counts if the offline sandbox lacked a service needed to reproduce it.

For cases with `verify/verify.sh`, CI runs that script instead. Keep these checks in CI. They execute agent-written code.

The two kinds of evidence differ. Static evidence comes from `regex`, `file_exists` and `llm` graders, which read files or traces and run nothing. For example, Go plain-prompt's `rules-target` reads the Makefile text. It credits `rules` as a direct `check:` prerequisite, or the reference `CHECK_GATES` loop that exits nonzero when a gate failed. It cannot tell that the gate ran or passed, and it misses other shapes that would work. Actual evidence comes only from executing the project in CI with `make eval-gates`: the `make check` result, rule coverage and probe outcomes. The facts line for hey's vulndep probe is static as well, read once from the probe's captured log. When the two disagree, report both and do not regrade by hand. `make check` exercises `make eval-gates EVAL_PUSH_DRY_RUN=1` on synthetic workspaces. That run collects, stages and commits as a real one would, then stops before the push.

### Adding eval cases

Copy [plain-prompt](../evals/better-code-go/plain-prompt/) or [real-bug-go-zero](../evals/better-code-go/real-bug-go-zero/) into `evals/<skill>/<case>/`. Cases stay outside installed skills.

| File | What to supply |
|---|---|
| `prompt.md` or `case.yaml` | Prompt and timeout. Use YAML for a scaffold, turn limit and allowed tools. Keep the example's single-line, double-quoted YAML prompt so the agent runner can read it. |
| `graders/*.md` | One pass/fail criterion per file. Use an `llm` grader for model judgment. |
| `scaffold.sh` | Prepare the starting workspace if needed. Reference it from `context.scaffold_script`. Put reusable projects in `evals/<skill>/fixtures/`. |
| `brownfield` | Add this marker for an existing-project case. Without it the case is greenfield. |
| `verify/` | Put hidden tests or probes and their `verify.sh` here. Follow the [real-project checks](evals/real-projects.md). |

Name a case that downloads an upstream project `real-bug-<name>` (an upstream bug) or `real-repo-<name>` (adopting the project). Such a case pins the project at a commit, so any dependency file it commits, such as `verify/requirements.txt` or `fixture/package-lock.json`, pins old versions on purpose. [.github/dependabot.yml](../.github/dependabot.yml) keeps Dependabot security updates off `evals/*/real-*` by that name, so a bump can't break the case. `make check` fails if a `scaffold.sh` fetches upstream code from a case named any other way (`upstream_cases_named_real`), or if `dependabot.yml` stops covering `real-*` for Go modules, pip, npm, Maven or Gradle (`dependabot_ignores_real_cases`). Dependency files anywhere else, such as under `fixtures/`, keep their security updates, so keep them current.

For a new or changed grader, run both arms. The baseline arm runs without the skill. Count a grader only after it fails on the baseline or on deliberately bad output.

```sh
make eval-full EVAL_CASE=real-bug-go-zero
make eval-gates EVAL_COLLECT_ARMS="with without"
```

### Offline caches and cleanup

Claude's plugin sandbox uses a separate home per run. Scaffolds can seed dependencies before the offline run with `seed-go-cache.sh`, `seed-uv-cache.sh` or `seed-npm-cache.sh` under the corresponding skill's eval directory. Go build and module caches alone can take hundreds of MB per run.

After grading, `make eval` and `make eval-full` remove caches, temporary files and installed dependencies such as `node_modules` and `.venv`. They keep the workspace, trace and config. Use `make eval-clean RESULT=path/to/result.json` for older runs.

## Every agent, one runner

Use the same cases and graders across agents with `scripts/eval-agent.sh` and `scripts/eval-grade.py`.

```sh
make eval-agent AGENT=codex
make eval-gates-agent AGENT=codex
```

- Choose `claude`, `codex`, `copilot`, `dsh` (DeepSeek Harness), `agy` (Antigravity) or `muse` (Muse Code). Shortcuts include `eval-agy`, `eval-muse`, `eval-gates-agy` and `eval-gates-muse`.
- Use the same skill, set, case and repeat options as above. Select the model and effort through `scripts/agents/<agent>.sh` variables such as `CODEX_MODEL` and `CODEX_EFFORT`.
- The runner uses each agent's network settings and skips offline cache seeding. `EVAL_JUDGE` and `EVAL_JUDGE_MODEL` select the judge for `llm` graders. The default is Claude Haiku.
- Save `evals/<skill>/results/<agent>-latest/` before rerunning. The target replaces this directory, including `result.json`, `traces/` and `runs/`. Pass a saved directory as `RESULT` to `make eval-gates-agent`.

See [other agents](evals/other-agents.md) for sandbox, grading and disk use details.

## How a skill is tested

The [contract](../README.md#what-every-skill-adds) covers `AGENTS.md` rules, gates under one check command, CI/CD and templates. Build it test-first. Experimental skills cover steps 1 and 2.

| Step | Task | What to check |
|---|---|---|
| 1. Baseline | Give fresh agents empty folders and no skill. Ask one to set up a repository and build a room-booking API that prevents overlaps. Ask another for a to-do list API. | Use the omissions and mistakes to decide what the skill needs. |
| 2. Explicit prompt | Repeat the booking task with the skill available. | Close every baseline gap and pass the check command. |
| 3. Plain prompt | Give the plain task without a `CLAUDE.md` pointer. | The description alone triggers the skill. |
| 4. Feature work | Have a later agent extend the generated project. | It writes rules before code, names tests after rules, flags high-risk lines and logs mistakes. Removing a guard makes a test fail. |
