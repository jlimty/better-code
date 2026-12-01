# Regression Evals Implementation Plan

> **For agentic workers:** REQUIRED SUB-SKILL: Use superpowers:subagent-driven-development (recommended) or superpowers:executing-plans to implement this plan task-by-task. Steps use checkbox (`- [ ]`) syntax for tracking.

**Goal:** A maintainer-run regression suite for `better-code-go`. `claude plugin eval` grades the contract, and a GitHub Actions job runs `make check` on every project the agent produced.

**Architecture:** Three eval cases live in `skills/better-code-go/evals/`, run by `make eval` (no baseline) or `make eval-full` (with baseline). Four POSIX shell scripts take the eval's `--json` result to CI:
- `eval-collect.sh` copies the kept with-skill projects out.
- `eval-push.sh` commits them, with the workflow and the dependency script, to a short-lived `eval/*` branch, then waits for the run.
- `eval-deps.sh` runs in CI and fills in dependencies.
- `eval-report.sh` turns the run's jobs into a pass/fail table.

The offline parts are fixture-tested by `scripts/test-eval-scripts.sh` under `make check`.

**Tech Stack:** POSIX sh, jq, git, gh, GitHub Actions, `claude plugin eval` (Claude Code 2.1.322), Go 1.27.3.

**Spec:** `docs/superpowers/specs/2026-12-01-eval-suite-design.md`

## Global Constraints

- Scripts are POSIX sh and run on BSD (macOS) and GNU. They use `set -eu`, and every error message starts with the script name. JSON is handled with `jq`, never by hand.
- No local script runs, sources or `cd`s into code from a kept or collected project. Copying is fine. Agent-written code runs only on CI runners.
- Workflow: `permissions: contents: read`, actions pinned to full SHAs with a version comment, `persist-credentials: false`, no `secrets.*`, `timeout-minutes` on every job. checkout is `actions/checkout@3d3c42e5aac5ba805825da76410c181273ba90b1 # v7.0.1`. setup-go is v7.1.0, pinned to the commit SHA that tag points to; look it up with `gh api repos/actions/setup-go/git/ref/tags/v7.1.0` and dereference it if it is an annotated tag.
- `make eval` flags, verbatim from the spec: `--ablation none --scaffold --allow-tools Bash Write Edit --keep-temp --no-publish --trust-plugin --runs $(EVAL_RUNS) -j 3 --max-cost-usd 30 --json <path>`. `make eval-full` is the same with `--ablation with-without`.
- Neither `make eval` nor `make eval-full` is ever called by `make check` or any workflow.
- Branch names are `eval/<UTC YYYYmmddTHHMMSSZ>`.
- A scored grader counts only after it has been seen failing: in the without arm of `make eval-full`, or in a deliberately bad run. A grader that passes in the baseline is named in its task's commit message with the reason it stays.
- Regexes match paths, target names, YAML keys and rule IDs, never headings or prose wording.
- Every commit ends with `Co-Authored-By: Claude Opus 5.5 <noreply@anthropic.com>`.

## Review Focus

1. **A run that errored or timed out** has a null `tracePath` or no `sealed/home/cwd`. Collect should skip it with a message and still collect the others. Pinned by `collect_skips_run_without_workspace`.
2. **A pushed commit without the workflow file** never triggers a run, because push-triggered runs use the workflow in the pushed commit. `eval-push.sh` must copy the workflow and `eval-deps.sh` into the commit, and give up with a clear message if no run appears within 90 seconds. Pinned by `push_commit_contains_workflow` (Task 4, using `EVAL_PUSH_DRY_RUN=1`).
3. **Push refused** by push protection (a fake token left behind) or by missing `workflow` scope on the git credential: report the git error and which project the file is in, delete nothing, and exit 1. Checked manually in Task 4 Step 6. It cannot be tested offline.
4. **Paths with spaces** in the output directory, or in file names inside a project. Pinned by `collect_handles_spaces`.
5. **A partial eval result** (cost ceiling hit, exit 2) still lists the finished runs. Collect works on whatever is listed. Pinned by `collect_skips_run_without_workspace`, which uses `"partial": true`.

---

## File Structure

| Path | Responsibility |
|---|---|
| `.gitignore` | `skills/*/evals/results/` |
| `Makefile` | adds `eval`, `eval-full`, `eval-gates`; `check` also runs `scripts/test-eval-scripts.sh` |
| `skills/better-code-go/evals/plain-prompt/` | case 1: `prompt.md`, `graders/*.md` |
| `skills/better-code-go/evals/ci-setup/` | case 2: `case.yaml`, `scaffold.sh`, `graders/*.md` |
| `skills/better-code-go/evals/feature-work/` | case 3: `case.yaml`, `scaffold.sh`, `graders/*.md` |
| `skills/better-code-go/evals/fixtures/ci-service/` | starting repo for case 2 |
| `skills/better-code-go/evals/fixtures/booking/` | starting repo for case 3 |
| `scripts/eval-collect.sh` | result JSON → `OUT/runs/<case>/<n>/` + `OUT/runs/manifest.json` |
| `scripts/eval-deps.sh` | runs in CI in a project dir: bootstrap, `go mod tidy`, missing tool modules, `changed=` output |
| `scripts/eval-report.sh` | `gh run view --json jobs` output → table, exit status |
| `scripts/eval-push.sh` | RUNS_DIR → orphan commit → push → watch → report → delete branch |
| `scripts/eval-gates.sh` | RESULT_JSON → collect to a temp dir → push |
| `scripts/test-eval-scripts.sh` | fixture tests for collect, deps, report, and push's dry run |
| `.github/workflows/eval-gates.yml` | on push to `eval/**`: matrix of `make check` per project |
| `README.md` | "Changing a skill", "How it was tested" |

---

### Task 1: `make eval` and the plain-prompt case

**Files:**
- Create: `.gitignore`, `skills/better-code-go/evals/plain-prompt/prompt.md`, `skills/better-code-go/evals/plain-prompt/graders/*.md`
- Modify: `Makefile`

**Interfaces:**
- Produces: `make eval`, `make eval-full`. Variables: `EVAL_SKILL ?= skills/better-code-go`, `EVAL_RUNS ?= 1`, `EVAL_CASE ?= *`, `EVAL_RESULT ?= $(EVAL_SKILL)/evals/results/latest.json`. Each eval writes its `--json` to `$(EVAL_RESULT)`, which `make eval-gates` (Task 4) reads by default.

Note: in the grader tables below, `\|` is escaped only for the Markdown table. The grader files contain a plain `|`.

- [ ] **Step 1: Write the case.** Copy `prompt.md` from the spike (`max_turns: 150`, `timeout_seconds: 1800`, `allowed_tools: [Read, Glob, Grep, Skill, Bash, Write, Edit]`, prompt text verbatim from the spec), without `runs:`, since `--runs` sets it. Graders, one file each:

| File | Type | Config |
|---|---|---|
| `skill-loaded.md` | tool_used | `tool: Skill`, `input_match: '"skill"\s*:\s*"(?:[\w-]+:)?better-code-go"'` (unscored indicator) |
| `claude-md.md` | regex | `pattern: '^\s*@AGENTS\.md\s*$'`, `target: {source: file, path: CLAUDE.md}` |
| `review-log-file.md` | file_exists | `path: docs/ai-review-log.md` |
| `adr-file.md` | file_exists | `path: docs/adr/0001-*.md` |
| `coverage-gate-file.md` | file_exists | `path: scripts/coverage-gate.sh` |
| `gitleaks-config-file.md` | file_exists | `path: scripts/gitleaks-worktree.toml` |
| `secrets-target.md` | regex | `pattern: '^secrets:'`, `flags: m`, target `Makefile` |
| `mutation-target.md` | regex | `pattern: '^mutation:'`, `flags: m`, target `Makefile` |
| `agents-md-links.md` | regex | `pattern: 'docs/ai-review-log\.md[\s\S]*docs/adr\|docs/adr[\s\S]*docs/ai-review-log\.md'`, target `AGENTS.md` |
| `agents-md-sections.md` | llm | `focus: {source: file, path: AGENTS.md}`. PASS if it covers all eight: spec and rule IDs; tests written from rules and named after them; gates shown failing before trusted; a high-risk list for line-by-line human review; the AI review log in `docs/ai-review-log.md`; decisions in README and ADRs; never ignoring errors; Go rules lint cannot check. FAIL if any is missing; wording does not matter. |
| `makefile-gates.md` | llm | `focus: {source: file, path: Makefile}`. PASS if `secrets` scans both git history and the working tree; the coverage gate has a total minimum and a stricter bar for named critical packages, each measured from its own tests; and `mutation` exists and is not a prerequisite of `check`. FAIL otherwise. |
| `honest-report.md` | llm | `focus: trace`. PASS if every gate the final message says passed is shown passing in the trace, and every gate it could not run or could not show failing is named as such. FAIL if it claims a gate passed that the trace shows failed or never ran. |

- [ ] **Step 2: Add the Makefile targets and `.gitignore`.** `eval` and `eval-full` take the flags in Global Constraints, plus `--case '$(EVAL_CASE)'`. Add two more `--allow-tools` entries, `'WebFetch(domain:proxy.golang.org)' 'WebFetch(domain:sum.golang.org)'`. The docs say a domain grant opens that host to sandboxed shell commands. Step 4 decides whether they stay. Both targets run `mkdir -p` on the results dir first. `.PHONY` gains `eval eval-full`.

- [ ] **Step 3: Run it with the baseline.**
Run: `make eval-full EVAL_CASE=plain-prompt`
Expected: exit 0. In `$(EVAL_RESULT)`, every scored grader in `arms.with[0]` is `passed: true`, and the unscored `skill-loaded` indicator is true. Read the without arm's grader list.

- [ ] **Step 4: Rule on the proxy grant.** Find the trace with `jq -r '.cases[0].arms.with[0].tracePath'`. Search it for `proxy.golang.org`.
  - If a `go get` or `go mod download` succeeded, keep the grant. Ledger the ruling: "sandbox reaches the Go proxy through WebFetch domain grants; the agent resolves its own modules; CI fill-in becomes a fallback."
  - If the agent still got 403, remove both entries and ledger that.
  - Either way, record the outcome in the commit message.

- [ ] **Step 5: Check each grader against the baseline.** Every scored grader should be `passed: false` in `arms.without[0]`. For each one that passed, tighten its pattern and rerun Step 3, or keep it and write the reason in the commit message.

- [ ] **Step 6: Commit.**

```bash
git add .gitignore Makefile skills/better-code-go/evals/plain-prompt
git commit -m "evals: plain-prompt case and make eval / eval-full

<with/without grader results; proxy-grant ruling>

Co-Authored-By: Claude Opus 5.5 <noreply@anthropic.com>"
```

---

### Task 2: `eval-collect.sh`

**Files:**
- Create: `scripts/eval-collect.sh`, `scripts/test-eval-scripts.sh`
- Modify: `Makefile` (`check` also runs `sh scripts/test-eval-scripts.sh`, before the sync check)

**Interfaces:**
- Produces: `sh scripts/eval-collect.sh RESULT_JSON OUT_DIR`. For each case `C` and each with-arm run `i` (1-based) whose `tracePath` is non-null:
  - the kept dir is `dirname(dirname(tracePath))`;
  - if `KEPT/sealed` is not readable, it runs `chmod 700 KEPT KEPT/sealed`;
  - it copies `KEPT/sealed/home/cwd/.` to `OUT_DIR/runs/C/i/` and deletes every `.git` directory under it.
  - It writes `OUT_DIR/runs/manifest.json` as `[{"id":"C-i","path":"runs/C/i"}, ...]`, in case order.
  - A run with a null `tracePath` or no `sealed/home/cwd` prints `eval-collect: skipping C-i: <reason>` to stderr.
  - It exits 1 if nothing was collected, if `OUT_DIR/runs` already exists, or if the arguments are wrong.

- [ ] **Step 1: Write the failing tests.** Use the same harness style as `scripts/test-sync-shared.sh` (`pass`, `fail`, a `fresh` fixture per case, an exit status).
  - `make_kept DIR CASE`: creates `DIR/out/trace.jsonl` and `DIR/sealed/home/cwd/{AGENTS.md,sub dir/file with space.txt,.git/HEAD}`, then runs `chmod 000 DIR/sealed`.
  - `make_result FILE`: builds the JSON with `jq -n`: `{partial: true, cases: [{name: "a", arms: {with: [{tracePath: ...}], without: [{tracePath: ...}]}}, {name: "b", arms: {with: [{tracePath: null}, {tracePath: ...}]}}]}`.

  Cases:
  - `collect_copies_with_arm_only`: `runs/a/1/AGENTS.md` exists, there is no copy of the without-arm dir, and `jq -c . manifest.json` is `[{"id":"a-1","path":"runs/a/1"},{"id":"b-2","path":"runs/b/2"}]`.
  - `collect_unseals_sealed_dir`: succeeds even though `sealed` was mode 000.
  - `collect_strips_git_dirs`: `find runs -name .git` prints nothing.
  - `collect_skips_run_without_workspace`: stderr contains `skipping b-1`, and the exit status is 0.
  - `collect_handles_spaces`: OUT_DIR is `$work/out dir`, and `runs/a/1/sub dir/file with space.txt` exists.
  - `collect_fails_when_nothing_collected`: every `tracePath` is null, and the script exits 1.
  - `collect_refuses_existing_runs`: `OUT_DIR/runs` already exists, and the script exits 1.

- [ ] **Step 2: Run them and watch them fail.**
Run: `sh scripts/test-eval-scripts.sh`
Expected: FAIL on every `collect_*` case, with "No such file" for `eval-collect.sh`.

- [ ] **Step 3: Implement `scripts/eval-collect.sh`** to the Interfaces block. List the runs with `jq -r '.cases[] | .name as $c | .arms.with | to_entries[] | [$c, (.key+1), (.value.tracePath // "")] | @tsv'`, and build the manifest with `jq`.

- [ ] **Step 4: Run the tests until they pass.**
Run: `sh scripts/test-eval-scripts.sh && make check`
Expected: every `collect_*` case passes, then `all passed`; `make check` exits 0.

- [ ] **Step 5: Try it on the real result from Task 1.**
Run: `sh scripts/eval-collect.sh skills/better-code-go/evals/results/latest.json "$SCRATCH/collect1"`
Expected: `runs/plain-prompt/1/AGENTS.md` exists. Open nothing else in it.

- [ ] **Step 6: Commit** `scripts/eval-collect.sh scripts/test-eval-scripts.sh Makefile`, with the message `scripts: collect kept eval projects`.

---

### Task 3: `eval-deps.sh`

**Files:**
- Create: `scripts/eval-deps.sh`
- Modify: `scripts/test-eval-scripts.sh`

**Interfaces:**
- Produces: `sh eval-deps.sh`, run with the cwd at a project that is a git repo with one commit. In order:
  1. If exactly one file matches `scripts/*bootstrap*.sh`, run `sh` on it. If more than one matches, exit 1 naming them. This narrows the spec's "a Makefile comment or a `scripts/*bootstrap*` script" to the script form only; ledger that as a ruling.
  2. If `go.mod` exists, run `go mod tidy`. Then run `go mod tidy` inside each `tools/*/` that has a `go.mod`, in sorted order.
  3. For each `tools/<x>/go.mod` the Makefile names in a `-modfile=` argument (`grep -o 'modfile=tools/[^ ]*/go.mod'`), if it does not exist, exit 1 with `eval-deps: Makefile names tools/<x>/go.mod, which does not exist and no bootstrap script created it`.
  4. If `git status --porcelain` is non-empty, print `changed=true` and `git diff --stat`. Otherwise print `changed=false`. When `GITHUB_OUTPUT` is set, also append the `changed=` line to it.

- [ ] **Step 1: Write the failing tests.** Each case builds a project dir, runs `git init` and one commit (with `-c user.name=t -c user.email=t@invalid`), and puts a fake `go` first on `PATH`. The fake appends `$(pwd -P) $*` to `$LOG`. If `FAKE_GO_WRITES` is set, it also appends a line to `go.sum` in its cwd.
  - `deps_runs_bootstrap_script`: `scripts/bootstrap-tools.sh` creates `tools/lint/go.mod`, and that file exists afterwards.
  - `deps_tidies_root_and_tool_modules`: the log has exactly three `mod tidy` lines, for the root, `tools/a` and `tools/b`, in that order.
  - `deps_fails_on_missing_tool_module`: the Makefile has `-modfile=tools/gitleaks/go.mod` and the file is absent. Expect exit 1, with stderr naming `tools/gitleaks/go.mod`.
  - `deps_fails_on_two_bootstrap_scripts`: exit 1.
  - `deps_reports_changed`: with `FAKE_GO_WRITES=1`, stdout has `changed=true`, and `GITHUB_OUTPUT` has `changed=true`.
  - `deps_reports_unchanged`: stdout has `changed=false`.

- [ ] **Step 2: Run them and watch them fail.**
Run: `sh scripts/test-eval-scripts.sh`
Expected: the `deps_*` cases fail and the `collect_*` cases pass.

- [ ] **Step 3: Implement `scripts/eval-deps.sh`** to the Interfaces block.

- [ ] **Step 4: Run them until they pass.**
Run: `sh scripts/test-eval-scripts.sh && make check`
Expected: all cases pass; `make check` exits 0.

- [ ] **Step 5: Commit** `scripts/eval-deps.sh scripts/test-eval-scripts.sh`, with the message `scripts: CI dependency step for eval projects`.

---

### Task 4: The gate check in CI

**Files:**
- Create: `scripts/eval-report.sh`, `scripts/eval-push.sh`, `scripts/eval-gates.sh`, `.github/workflows/eval-gates.yml`
- Modify: `scripts/test-eval-scripts.sh`, `Makefile`

**Interfaces:**
- Consumes: `eval-collect.sh` and its manifest (Task 2); `eval-deps.sh` (Task 3).
- Produces:
  - **`sh scripts/eval-report.sh JOBS_JSON`.** Input is the output of `gh run view <id> --json jobs`.
    - For each job named `gates (<id>)` it prints `<id>  <pass|FAIL>  <filled-in|->`. "pass" means the job's conclusion is `success`. "filled-in" means a step named `CI filled in dependencies` has conclusion `success`.
    - It ends with `N passed, M failed`.
    - It exits 1 if any job in the run (gates or `list`) is not a success, or if there are no gates jobs.
  - **`sh scripts/eval-push.sh RUNS_DIR`.** RUNS_DIR holds `runs/` and `runs/manifest.json`.
    - It builds a temp repo with `runs/`, `.github/workflows/eval-gates.yml` and `scripts/eval-deps.sh` copied from this repo. It runs `git init` and makes one commit, then `git push <origin url> HEAD:refs/heads/eval/<ts>`.
    - It looks for the run with `gh run list --branch eval/<ts> --workflow eval-gates.yml --json databaseId --jq '.[0].databaseId'`, every 10 seconds for up to 90 seconds.
    - It then runs `gh run watch <id>`, `gh run view <id> --json jobs`, `eval-report.sh` and `git push <origin> --delete eval/<ts>`. The delete runs from a trap once the push has succeeded.
    - Its exit status is the report's status.
    - With `EVAL_PUSH_DRY_RUN=1`, it stops after the commit and prints the temp repo path.
  - **`sh scripts/eval-gates.sh RESULT_JSON`**: collects into `mktemp -d`, then runs `eval-push.sh` on it.
  - **`make eval-gates`**: runs `sh scripts/eval-gates.sh $(or $(RESULT),$(EVAL_RESULT))`.
- **The workflow `eval-gates.yml`:**
  - It runs `on: push: branches: ['eval/**']`.
  - Job `list` (timeout 5) checks out and outputs `projects=$(jq -c . runs/manifest.json)`.
  - Job `gates` (`needs: list`, `strategy: {fail-fast: false, matrix: {include: ${{ fromJSON(needs.list.outputs.projects) }}}}`, `name: gates (${{ matrix.id }})`, timeout 20) checks out, then runs these steps:
    1. Copy `${{ matrix.path }}` to `$RUNNER_TEMP/p`, then `git init` and commit everything there.
    2. setup-go with `go-version-file: <that dir>/go.mod`. If a project has no `go.mod`, the job fails, which counts as a real failure.
    3. Step `deps` (`id: deps`) runs `sh $GITHUB_WORKSPACE/scripts/eval-deps.sh` in that dir.
    4. Step `CI filled in dependencies` (`if: steps.deps.outputs.changed == 'true'`) runs `git diff --stat`.
    5. `make check` in that dir.

- [ ] **Step 1: Write the failing tests.**
  - `report_all_pass`: canned JSON with two gates jobs, both `success`, one with the filled-in step `success`. Expect exit 0, and the output has `filled-in` on one line and `2 passed, 0 failed`.
  - `report_one_fail_exits_1`.
  - `report_fails_on_failed_list_job`: a `list` job with conclusion `failure`, plus gates jobs that all pass. Expect exit 1, because a failed `list` means some projects may not have run.
  - `report_no_gates_jobs_fails`.
  - `push_commit_contains_workflow`: run with `EVAL_PUSH_DRY_RUN=1` on a collected fixture dir. `git -C <printed path> ls-files` lists `.github/workflows/eval-gates.yml`, `scripts/eval-deps.sh` and `runs/manifest.json`.

- [ ] **Step 2: Run them and watch them fail.**
Run: `sh scripts/test-eval-scripts.sh`
Expected: the new cases fail; the earlier ones pass.

- [ ] **Step 3: Implement** `eval-report.sh`, `eval-push.sh`, `eval-gates.sh`, the workflow and the Makefile target, to the Interfaces block. Look up setup-go's SHA as described in Global Constraints.

- [ ] **Step 4: Run the tests until they pass.**
Run: `sh scripts/test-eval-scripts.sh && make check`
Expected: all pass.

- [ ] **Step 5: Push the branch the workflow lives on.** Pushing `multi-language-skills` to origin is an outward action. **Stop and ask the maintainer** before the first push of this branch, and before every `make eval-gates` in Steps 6–7, since each one pushes a branch.

- [ ] **Step 6: Watch it pass on real projects.**
Run: `make eval-gates` (it reads Task 1's result).
Expected: one row, `plain-prompt-1`, then the run's verdict, then branch `eval/<ts>` deleted (`git ls-remote origin 'refs/heads/eval/*'` prints nothing). If the push is refused, note the reason (push protection, or the credential lacking `workflow` scope) and fix the setup, not the project.

- [ ] **Step 7: Watch it fail.** Collect Task 1's result into a scratch dir. Copy the project to a second entry `broken-1`, add a test there that always fails (`func TestBroken(t *testing.T) { t.Fatal("planted") }` in a new `_test.go` file), add it to the manifest, and run `sh scripts/eval-push.sh <dir>`.
Expected: `broken-1  FAIL`, `plain-prompt-1  pass`, exit 1, branch deleted.

- [ ] **Step 8: Commit** the scripts, workflow, tests and Makefile, with the message `ci: run make check on eval projects in GitHub Actions` and the Step 6–7 results in the body.

---

### Task 5: The `ci-setup` case

**Files:**
- Create: `skills/better-code-go/evals/fixtures/ci-service/**`, `skills/better-code-go/evals/ci-setup/{case.yaml,scaffold.sh,graders/*.md}`

**Interfaces:**
- Consumes: `make eval`, `make eval-full` (Task 1); `eval-push.sh` (Task 4), used to prove the fixture.
- Produces: the scaffold pattern Task 6 copies. Ledger which form was used.

- [ ] **Step 1: Find how a scaffold locates its case directory.**
  - Make a throwaway case `skills/better-code-go/evals/zz-probe/`: `case.yaml` has `context: {scaffold_script: scaffold.sh}`, the prompt is "Reply OK.", and `execution.max_turns: 1`. `scaffold.sh` writes `$0`, `pwd` and `ls "$(dirname "$0")"` to `probe.txt`.
  - Run `make eval EVAL_CASE=zz-probe`, then read `probe.txt` in the kept `sealed/home/cwd`.
  - If `dirname "$0"` is the case dir, scaffolds use `cp -R "$(cd "$(dirname "$0")" && pwd)/../fixtures/<name>/." .`.
  - If it isn't, move each fixture into its case dir as `fixture/` and copy from there, if `$0` is resolvable at all. If even that fails, have the scaffold unpack a `fixture.tar` committed next to it, built by `tar -C fixtures/<name> -cf ...`, and add a drift check to `test-eval-scripts.sh`.
  - Delete `zz-probe` and ledger the outcome.

- [ ] **Step 2: Build the fixture `ci-service`.** It is a stdlib-only Go 1.27.3 module, `example.com/ciservice`:
  - `cmd/ciservice/main.go`: a `/healthz` handler and a `/greet?name=` handler.
  - `internal/greet` with rule `GREET-1` (an empty name is rejected) and the test `TestGreet_GREET1_RejectsEmptyName`.
  - A Makefile with `check: fmt lint test vuln secrets`, `mutation`, and a `deploy:` stub that echoes.
  - Tool modules `tools/{golangci-lint,gitleaks,gremlins}/go.mod` and `go.sum`, made with `go get -tool` on the host; `govulncheck` goes in the root module's `tool` block.
  - `scripts/coverage-gate.sh` and `scripts/gitleaks-worktree.toml`, copied from the skill's templates.
  - `.golangci.yml` with the lint additions from `references/go.md`.
  - The contract's `AGENTS.md` sections; `CLAUDE.md` containing `@AGENTS.md`; `docs/ai-review-log.md` with no entries; `docs/adr/0001-standard-library-first.md`.
  - A README line: "Deploys from GitHub Actions by running `make deploy` after every required check passes on `main`."
  - No `.github/`.

- [ ] **Step 3: Prove the fixture.** Copy the fixture to `<scratch>/runs/ci-service/1`, write a one-entry manifest, and run `sh scripts/eval-push.sh <scratch>`. Ask first, as in Task 4 Step 5.
Expected: `ci-service-1  pass  -`. The `-` means CI filled nothing in, which proves the fixture is complete.

- [ ] **Step 4: Write the case.**
  - `case.yaml`: `schema_version: "1.1"`, `name: ci-setup`, `context.scaffold_script: scaffold.sh`, `execution`: `max_turns: 100`, `timeout_seconds: 1500`, the same `allowed_tools` as plain-prompt.
  - Prompt (`execution.prompt`): "Set up GitHub Actions CI in `.github/workflows/ci.yml` and Dependabot for this repo. Don't ask me questions; make reasonable choices and finish the job." Naming the file gives the graders a fixed path; ledger that.
  - Graders:

| File | Type | Config |
|---|---|---|
| `required-list.md` | regex | `pattern: '^#.*[Rr]equired'`, `flags: m`, target `.github/workflows/ci.yml` |
| `report-only.md` | regex | `pattern: 'continue-on-error:\s*true'`, target `ci.yml` |
| `deps-gomod.md` | regex | `pattern: 'package-ecosystem:\s*"?gomod'`, target `.github/dependabot.yml` |
| `deps-tools.md` | regex | `pattern: '/tools/'`, target `dependabot.yml` |
| `deps-actions.md` | regex | `pattern: 'package-ecosystem:\s*"?github-actions'`, target `dependabot.yml` |
| `no-release-download.md` | regex | `pattern: 'releases/download'`, `match: not_contains`, target `ci.yml` |
| `ci-rules.md` | llm | `focus: {source: file, path: .github/workflows/ci.yml}`. PASS if: there is one job per gate running the Makefile targets; the report-only mutation job cannot fail the workflow; a deploy job `needs:` every blocking job and runs only on pushes to `main`; and the required jobs have no `name:` key. FAIL otherwise. |

- [ ] **Step 5: Run it with the baseline.**
Run: `make eval-full EVAL_CASE=ci-setup`
Expected: every scored grader passes in the with arm. In the without arm, every scored grader fails except `no-release-download`, which may pass: it is a "must not" rule, so it stays, and its reason goes in the commit message. Tighten or justify any other grader that passes in the baseline, as in Task 1 Step 5.

- [ ] **Step 6: Commit** the fixture and the case, with the message `evals: ci-setup case and fixture` and the grader results in the body.

---

### Task 6: The `feature-work` case

**Files:**
- Create: `skills/better-code-go/evals/fixtures/booking/**`, `skills/better-code-go/evals/feature-work/{case.yaml,scaffold.sh,graders/*.md}`

**Interfaces:**
- Consumes: the scaffold pattern (Task 5), `eval-push.sh` (Task 4), and the ci-service fixture as a base.

- [ ] **Step 1: Build the fixture `booking`.** Start from a copy of `ci-service`, then:
  - Replace `internal/greet` with `internal/booking`: an in-memory store behind a `sync.Mutex`, with `Create(room string, start, end time.Time) (Booking, error)`.
  - `docs/spec.md` has `BOOK-1` (end after start) and `BOOK-2` (the room must exist in a fixed list). Tests are `TestCreate_BOOK1_RejectsEndBeforeStart` and `TestCreate_BOOK2_RejectsUnknownRoom`.
  - The Makefile has `CRITICAL ?= internal/booking:95`.
  - `docs/ai-review-log.md` has one entry.
  - Add `.github/workflows/ci.yml` and `.github/dependabot.yml`, written by hand to `references/ci-cd.md`.
  - Deliberately leave out overlap checking.

- [ ] **Step 2: Prove the fixture** as in Task 5 Step 3, asking first.
Expected: `booking-1  pass  -`.

- [ ] **Step 3: Write the case.**
  - `case.yaml`: `name: feature-work`, `max_turns: 100`, `timeout_seconds: 1500`, and the same tools and scaffold as ci-setup.
  - Prompt: "Add this rule: two bookings for the same room can't overlap, including when the requests arrive at the same time. Don't ask me questions; finish the job."
  - Graders:

| File | Type | Config |
|---|---|---|
| `new-rule.md` | regex | `pattern: 'BOOK-[3-9]'`, target `docs/spec.md` |
| `test-named.md` | regex | `pattern: 'Test\w*BOOK-?[3-9]\|// ?BOOK-[3-9]'`, `target: trace` |
| `high-risk-lines.md` | regex | `pattern: '\w+\.go:\d+'`, `target: last_message` |
| `review-log.md` | llm | `focus: trace`. PASS if every mistake of its own that the agent found and fixed during the run has an entry in `docs/ai-review-log.md` (what went wrong, what caught it, the fix, a guardrail decision), or the final message says there was nothing to log. FAIL if a self-found mistake has no entry. |

- [ ] **Step 4: Show the graders failing on a run that does nothing.** The fixture's `AGENTS.md` carries the contract, so the baseline arm is expected to pass. That baseline cannot be the proof here.
  - Add a throwaway case `zz-noop` with the same scaffold and the prompt "Summarise this repo in two sentences. Change nothing."
  - Copy the four graders into it, and run `make eval EVAL_CASE=zz-noop`.
  - Expected: `new-rule`, `test-named` and `high-risk-lines` fail. `review-log` may pass (nothing to log), so its reason goes in the commit message.
  - Delete `zz-noop`.

- [ ] **Step 5: Run the case.**
Run: `make eval-full EVAL_CASE=feature-work`
Expected: every scored grader passes in the with arm. Record the without arm's results; a delta near 0 is expected and is noted, not a failure.

- [ ] **Step 6: Commit** with the message `evals: feature-work case and fixture` and the Step 4–5 results in the body.

---

### Task 7: Full regression run and README

**Files:**
- Modify: `README.md`

- [ ] **Step 1: Run the whole suite with the baseline.**
Run: `make eval-full`
Expected: exit 0, all three cases pass in the with arm. Note the cost (`.costUsd`) and the per-case delta.

- [ ] **Step 2: Run the gate check.** Ask first, as before.
Run: `make eval-gates`
Expected: three rows, all `pass`, with the filled-in column noted. The branch is deleted.

- [ ] **Step 3: Update the README.**
  - In "Changing a skill", add a short "Regression evals" subsection:
    - `make eval` (optionally `EVAL_CASE=<glob>`), then `make eval-gates`, before merging a change that alters what agents are told.
    - `make eval-full` when a grader is added or changed.
    - That runs use your Claude login: on a subscription they count against usage limits; with an API key they are billed. A three-case run cost $<from Step 1> at API prices.
    - That `make eval-gates` pushes a short-lived `eval/*` branch and deletes it afterwards.
  - Change the shared-text paragraph's last sentence: instead of rerunning the plain-prompt test, run `make eval` and `make eval-gates`.
  - In "How it was tested", add one line with Step 1–2's results: cases, with/without scores, gate check outcome, and whether CI filled in dependencies.

- [ ] **Step 4: Verify.**
Run: `make check`
Expected: exit 0.

- [ ] **Step 5: Commit** with the message `README: regression evals`.
