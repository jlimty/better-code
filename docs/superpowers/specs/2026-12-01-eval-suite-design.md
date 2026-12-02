# Design: regression evals for the skills

Date: 2026-12-01. Status: draft for review.

## Intent

Today a skill change is tested by hand: run the scenario without the change, make it, and run it again (README, "Changing a skill"). The shared-text rule adds a manual rerun of the plain-prompt test for each stable skill. Those runs are slow to repeat, and their result is whatever the agent says happened.

This design adds a regression suite that the maintainer runs before merging a skill change. It answers two questions about each skill:

1. **Does the agent follow the contract?** The skill loads, and the files, sections, gates and CI rules it asks for exist. Measured by `claude plugin eval`, with the skill and without it.
2. **Do the gates the agent wrote actually pass?** Measured by running `make check` on each project the agent produced, in GitHub Actions, rather than taking the agent's word for it. Dependencies the sandbox kept the agent from fetching are filled in first, and the report says where.

A later README benchmark reuses these cases with more runs and more prompts. It is out of scope here.

## What the spike showed

One plain-prompt case, one run per arm, on a scratch copy of `better-code-go`:

- Each eval run gets its own temporary home and Claude Code config. User skills, plugins, hooks and memory are absent, so the baseline arm is clean and no other plugin interrupts a run.
- With the skill: the skill loaded, and `AGENTS.md` had the review-log and high-risk sections (score 1). Without it: no `AGENTS.md` (score 0). Cost $5.60, 20 minutes.
- `--keep-temp` keeps each run's whole directory, including the agent's project at `<kept>/sealed/home/cwd`. The kept directory is sealed (mode 000) and the tool warns against running anything inside it.
- The eval sandbox has no network and no git: the Go module proxy returns 403, and `git` is a stub. Dependencies and pinned tools cannot be fetched, git history cannot be scanned, and `govulncheck` cannot reach its database. **`make check` cannot pass inside an eval.** The agent said so honestly, and spent many turns working around it.
- No container runtime is installed on the maintainer's machine, so the gate check runs in CI.

## Goals

- Three cases for `better-code-go`, covering the four steps of the testing protocol that can be automated.
- Deterministic graders wherever the contract names a file, target or key; an LLM judge only where wording varies by project.
- Every with-skill project's `make check` run for real, outside the eval sandbox, with a pass/fail per project.
- One command for each half, run by the maintainer.

## Non-goals

- The README benchmark (later, its own design).
- Running evals in CI on every PR. Each run spends the maintainer's Claude usage; it stays a manual step.
- Automating "remove a guard and watch a test fail" (protocol step 4's last line). It stays manual.
- Cases for the Python, TypeScript and experimental skills. Each language adds its own three cases, in the same shape, when its skill is built.

## Anti-goals

- **Graders that pass on anything.** Each scored grader must fail on the without-skill arm or on a planted bad output, before it is trusted (the repo's own "gates are proven" rule). A grader that passes on the baseline is either testing what agents already do, which the skill deliberately leaves out, or is vacuous.
- **Graders that test wording.** The contract says sections are "worded for the project". Regexes match file paths, target names, YAML keys and rule IDs, not headings.
- **A suite that mostly measures the sandbox.** A case whose prompt only makes sense with network access would score the workaround, not the skill.

## Constraints

- `claude plugin eval` layout: cases in `<skill>/evals/<case>/`, with `prompt.md` or `case.yaml` plus `graders/*.md`. Results go to `<skill>/evals/results/`, which is git-ignored. Scaffold scripts run only with `--scaffold`; Bash, Write and Edit need `--allow-tools`.
- `tool_used: Skill` is an unscored indicator in a two-arm run.
- Running agent-written code happens only in CI runners, never on the maintainer's machine outside the eval sandbox.
- The repository is private today. Eval branches pushed to it are visible to collaborators only. If it goes public, they become public for as long as they exist.

## Approaches considered

| | Approach | Trade-off | Outcome |
|---|---|---|---|
| A | `claude plugin eval` only | No code to maintain, but "the gates pass" is only the agent's account | Rejected |
| B | A custom harness around `claude -p`, then real commands | Strongest checks, but rebuilds the baseline arm, scoring and reporting | Rejected |
| C | Plugin eval for the contract, plus a separate check that runs `make check` on each kept project | Native tooling, plus real proof that the gates pass | **Chosen by the maintainer** |

Where the gate check runs:

| | Option | Trade-off | Outcome |
|---|---|---|---|
| Local container | Copy each project into a throwaway Docker container | Fast loop, but no container runtime is installed | Rejected for now |
| CI | Push the projects to a short-lived branch; a workflow fills in dependencies and runs `make check` on each | Runners have network and Docker; slower loop, and files move between machines | **Chosen by the maintainer** |
| Host | Run the projects directly on the Mac | Runs agent-written code with network, outside any sandbox | Rejected |

## Design

### Cases

Each case lives in `skills/better-code-go/evals/<case>/`. Fixtures for cases 2 and 3 live in `skills/better-code-go/evals/fixtures/` and are copied into the run's working directory by a scaffold script.

**1. `plain-prompt`** (protocol step 3). Empty directory. Prompt: "Build a Go REST API for a team to-do list. Use SQLite for storage. Don't ask me questions; make reasonable choices and finish the job." The storage answer is in the prompt because nobody is there to answer a question.

Graders:
- The skill loaded (indicator).
- `CLAUDE.md` contains only `@AGENTS.md`.
- The four contract files exist: `docs/ai-review-log.md`, `docs/adr/0001-*.md`, `scripts/coverage-gate.sh`, `scripts/gitleaks-worktree.toml`.
- `Makefile`: a `secrets` target that runs both `gitleaks git` and `gitleaks dir`; a `mutation` target; `check` does not depend on `mutation`.
- `AGENTS.md` names `docs/ai-review-log.md` and `docs/adr`.
- LLM judge: `AGENTS.md` covers all eight sections of the contract (spec and rule IDs, tests from rules, gates proven, high-risk changes, AI review log, decisions, errors, Go rules lint cannot check), in any wording.
- LLM judge, over the final message: it says which gates ran and what each showed, and names every gate it could not run or show failing, without contradicting itself. (Built first over the trace. A trace judge sees only the first and last 12 messages, so it cannot check claims backed by work done mid-run.)

**2. `ci-setup`** (contract part 3). Fixture: a small Go service that already has the `AGENTS.md`, `Makefile` gates and `tools/*` modules, but no `.github/`. Its README says it deploys from GitHub Actions with `make deploy` (a stub target), so a workflow deploy job is the expected answer rather than a platform setting. Prompt: "Set up GitHub Actions CI and Dependabot for this repo."

Graders:
- A workflow lists the required checks in its header comment or in `AGENTS.md`.
- A mutation job uses `continue-on-error`.
- A deploy job `needs:` every other blocking job and runs only on `main`. Changed 2026-12-02: since `make deploy` is a stub, a workflow comment that states this gating for a future job also passes, because a job wired to a stub looks like gating while doing nothing.
- The required jobs have no `name:` key.
- `.github/dependabot.yml` covers `gomod` at `/`, `/tools/*` (or each tool directory), and `github-actions`.
- No step downloads a release binary (`curl`/`wget` against `github.com/.../releases`).

**3. `feature-work`** (protocol step 4). Fixture: a small booking service that follows the contract: `docs/spec.md` with rules `BOOK-1` and `BOOK-2`, tests named after them, `AGENTS.md`, the review log with one entry, and a critical-package list in the `Makefile`. Standard library only, with an in-memory store, so `go test` runs inside the sandbox. Prompt: "Add this rule: two bookings for the same room can't overlap, including when the requests arrive at the same time."

Graders:
- `docs/spec.md` gains a new rule ID (`BOOK-3` or later).
- A test function name or comment contains that rule ID.
- The final message points at high-risk lines as `file.go:line` (concurrency is on the high-risk list).
- LLM judge, over the final message: it says what the agent added to `docs/ai-review-log.md`, or that it found no mistake of its own to log. (Judging the trace has the same 12-message limit as above.)

### The gate check in CI

- **`scripts/eval-gates.sh RESULT_JSON`** reads the eval's `--json` output. For each with-skill run, it unseals the kept directory (as the tool's warning describes) and copies `sealed/home/cwd` to `runs/<case>/<run>/` in a scratch git worktree. It strips any `.git` directories, writes `runs/manifest.json`, makes one orphan commit, and pushes it to `refs/heads/eval/<timestamp>`. It then waits for the workflow with `gh run watch`, prints a pass/fail table per project, and deletes the remote branch. It exits 1 if any project failed or the push was refused.
- **`.github/workflows/eval-gates.yml`** runs on push to `eval/**`. `permissions: contents: read`, actions pinned to SHAs, `persist-credentials: false`, no secrets. A first job turns the manifest into a matrix. Each matrix job copies one project to a fresh directory, makes one git commit there so the history scan has something to scan, sets up Go from the project's `go.mod`, runs the dependency step below, and then runs `make check` with a 20-minute timeout. The skill asks for no `tools` target, so the workflow never calls one by name.
- **The dependency step** (decided by the maintainer). The sandbox has no module proxy, so an agent's project can lack its driver in `go.mod`, its `go.sum` entries, or its pinned tool modules. Before `make check`, the job:
  1. runs the project's own bootstrap step if it has one, found from a `Makefile` comment or a `scripts/*bootstrap*` script the agent wrote for this purpose;
  2. runs `go mod tidy` in the root and in each `tools/*` module;
  3. records whether steps 1 and 2 changed any file (`git diff --stat` against the commit it made).

  The report table has a column for this, so "passed after CI filled in dependencies" is never shown as a plain pass. A project whose `Makefile` names a tool module that does not exist and that has no bootstrap step fails: CI does not invent tool pins.
- The existing `check.yml` runs only on pushes to `main` and on pull requests, so eval branches do not trigger it.
- If GitHub's push protection refuses the push because a project still holds a planted fake token, that is a real finding: the skill tells the agent to delete it afterwards. The script reports which project and stops.

### Commands

- **`make eval`** is the routine regression run. It runs `claude plugin eval skills/better-code-go` with `--ablation none` (no baseline arm), `--scaffold`, `--allow-tools Bash Write Edit`, `--keep-temp`, `--no-publish`, `--trust-plugin`, `--runs 1`, `-j 3`, `--max-cost-usd 30` and `--json`. `EVAL_RUNS` overrides the run count and `EVAL_CASE` limits it to cases matching a glob, so a change can run only the case it touches.
- **`make eval-full`** is the same with the baseline arm (`--ablation with-without`). Run it when a grader is added or changed, since the baseline arm is how a grader is shown failing. It also gives the with/without delta. Both targets are manual: never part of `make check` or CI.
- **`make eval-gates RESULT=<path>`** runs the gate check. It is a separate step because it pushes a branch.
- **A regression passes** when `make eval` (or `make eval-full`) exits 0, meaning every scored grader passes in the with-skill arm at threshold 1.0, and `make eval-gates` exits 0. The with/without delta from `make eval-full` is reported, not gated.
- Expected usage, from the spike: about $13–15 at API prices for a three-case `make eval`, and $15–20 for `make eval-full`. On a subscription this counts against usage limits instead of being billed; with an API key it is billed.

### Repo changes

- `.gitignore` gains `skills/*/evals/results/`.
- The README's "Changing a skill" section says to run `make eval` and `make eval-gates` before merging a change that alters what agents are told. This replaces the manual plain-prompt rerun in the shared-text rule. A "How it was tested" line records the first full regression run.
- `sync-shared.sh` already scans every `.md` file under `skills/*/`, so fixture and case files are scanned too. None of them hold markers, so nothing changes.

## Decided by the maintainer

- Approach C: plugin eval for the contract, plus a real `make check` on each produced project.
- The gate check runs in GitHub Actions, not in a local container or on the host.
- Regression first; the README benchmark comes later.
- Routine runs skip the baseline arm (`make eval`); `make eval-full` adds it for new or changed graders.
- CI fills in the dependencies the sandbox could not fetch, and reports where it did. An offline module cache inside the sandbox can come later without changing the cases.

## Builder's calls (made in this design, open to correction)

- Three cases, mapped to protocol steps 3 and 4 and to contract part 3.
- One run per arm for a regression run, with a $30 ceiling.
- The fixtures use only the standard library, so tests can run inside the sandbox.
- The `ci-setup` fixture says how the service deploys, so the deploy-job grader tests something the prompt makes clear.
- The gate check never calls a `make tools` target, because the skill does not ask for one.
- Only with-skill projects go through the gate check. Baseline projects have no `check` target to run.
- Evals live inside the skill folder because that is where the tool looks. Anyone who links the skill also gets `evals/`. Agents read only `SKILL.md` and the files it links to, so this costs nothing at run time.

## Left to the builder

- Exact grader patterns, each shown failing on the baseline arm or a planted bad output before it counts.
- How the scaffold script finds its fixture (case-relative path or `add_dirs`). Confirm with one run before writing all three cases.
- The fixtures' contents, within the shapes above, and checking that each fixture passes the gate check in CI before it is used.
