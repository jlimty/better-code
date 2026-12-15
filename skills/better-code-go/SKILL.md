---
name: better-code-go
description: Use when starting a new Go project or service, or when asked to set up or audit a Go repository's quality gates, CI/CD (GitHub Actions, Dependabot, SonarQube, Trivy), AGENTS.md or review controls for AI-written code. Not for routine feature work or bug fixes; a repository that has these controls carries them in its AGENTS.md.
---

# Better code: Go

## Overview

Set the repository up the way you normally would: layout, Makefile, golangci-lint, pinned tools, CI, Dependabot. This skill is the part you leave out by default: the controls that make AI-written code safe for a human to review and keep it safe as the project grows.

**When the whole contract applies (see Scope), the repository is not ready until every item below exists.** Each item is an addition to your usual setup, not a replacement.

<!-- shared:scope -->
<!-- generated from shared/blocks/scope.md: edit it there, then run scripts/sync-shared.sh -->
## Scope

How much of this skill applies depends on the task:

| Task | What applies |
|---|---|
| A new repository | The whole contract. |
| The user asks to adopt these controls in an existing repository | The whole contract, added to what is there: merge into its check command, CI and instruction files, and keep their content. Read [references/adoption.md](references/adoption.md) first: each gate starts from the repository's current state. |
| The user asks for one part (CI, one gate, `AGENTS.md`) | That part only, built on the controls the repository already has, and the verify step for each gate you add or change. In an existing repository, first read what [references/adoption.md](references/adoption.md) says about that part. |
| The user asks for an audit or a review of the controls | A report: each contract item as present, missing or weaker than described, with the file and line. Change nothing unless asked, and leave nothing behind: when you finish, the folder holds the same files as when you started, ignored ones included. Run the repository's existing checks in a copy outside it (a clone in a temporary folder, dependencies installed there) and report what each printed. A check you cannot run that way is `not run`, with the reason. |
| Feature work or a bug fix in a repository that already has the contract | The repository's `AGENTS.md`. Add nothing from here again. |
| Feature work or a bug fix in a repository without the contract | Do the task. Add no contract file, gate, CI job or instruction file. In your final message, say in a line or two which controls are missing and offer to add them. |

The user's request and the repository's own instruction files come first, then any other skill that sets how the work is done (planning, test-first, review). This skill adds controls to a repository and replaces none of those.

Paths under `references/` and `templates/` are relative to the folder this file is in, not to the project you are working on. Copy a template file as it is (`cp`, or your file tools where the shell cannot read this folder), then change only what this skill says to change; do not retype it.
<!-- /shared:scope -->

## The contract

### 1. AGENTS.md has these sections

<!-- shared:agents-md-sections -->
<!-- generated from shared/blocks/agents-md-sections.md: edit it there, then run scripts/sync-shared.sh -->
The rules live in `AGENTS.md`, which most agents read directly. A new repository also gets a `CLAUDE.md` containing only `@AGENTS.md`, so Claude Code reads the same file. An existing `CLAUDE.md` keeps everything it says: add an `@AGENTS.md` line to it if it has none, and leave the rest. Besides your usual commands, layout and conventions, `AGENTS.md` contains each of these, worded for the project:

| Section | What it must say |
|---|---|
| **Spec and rule IDs** | Where the spec lives. Behaviour rules carry IDs (`BOOK-1`, `AUTH-3`), and each rule is a list item whose bold label starts with its ID (`- **BOOK-1** …`, `- **BOOK-1 Overlaps:** …`) or a table row whose first cell starts with the ID (`\| BOOK-1 \| … \|`). If there is no spec yet, create it with the first rules before the code: the `rules` gate fails on a spec that defines none. A line inside a fenced code block is an example, not a rule, and the gate fails on a fence left open: close it with the same character, at least as many times. |
| **Tests from rules** | Tests are written from the rule IDs, not from the implementation. Every rule has at least one test whose own name carries its ID at the start of a word (`TestCreateBooking_BOOK3_RejectsOverlap`, `test_book3_rejects_overlap`, `'BOOK-3: rejects an overlap'`); a comment, a docstring, or the name of the file, class or `describe` block around the test does not count, and neither does a test its runner skips unconditionally (`it.skip`, `it.todo`, `@pytest.mark.skip`, a Go test whose first statement is `t.Skip`). The `rules` gate also fails on a test name that carries an ID the spec does not define, under a prefix the spec still uses. It cannot see a prefix whose last rule is gone, so remove those tests in the same change. Whether a skip with a condition counts depends on the test runner (the language reference says), and the gate cannot see a later skip inside a test body, so the reviewer checks those. A test that only restates the code proves nothing. |
| **Gates are proven** | A new or changed gate is shown failing on a deliberate violation before it is trusted, including when its own tool is missing or crashes. |
| **Your sandbox is not the project** | When the agent's own sandbox stops a gate from running (it blocks ports or the network, a folder is read-only, or a package will not install), the agent changes no code, tests, dependencies or config to get round it, and does not run the gate some other way: not on a different set of packages from the lock file, not against a stand-in, not with a test skipped. The gate is `not run` in the handoff, with the command and what the sandbox refused. A CI pass is claimed only when a CI run was seen. |
| **High-risk changes** | Agents flag these for the human to read line by line before commit: money or numeric arithmetic (overflow, rounding), time and time zones, concurrency, SQL and transactions, auth and input validation, CI gates and deploy settings, new dependencies, any departure from the spec. |
| **AI review log** | Every AI mistake found goes in `docs/ai-review-log.md`: what went wrong, what caught it, the fix, and a guardrail decision. Prefer the strongest guardrail that fits: a lint rule, then a test, then an AGENTS.md rule, or "none" with a reason. |
| **Handoff** | Every change ends with a final message (and a pull request description, when there is one) that has two labelled parts, even when one is empty. `High-risk:` each high-risk part of the change as a file with a line range, or a named function, constraint or migration, so the reviewer can open it without searching; `none` when the change touched nothing on the list. `Review log:` what was added to `docs/ai-review-log.md` (the mistake and the guardrail decision), or "no mistake of mine to log". |
| **Decisions** | `README.md` is the primary documentation, updated in the same change. A decision whose reasoning must survive goes in `docs/adr/NNNN-title.md` (context, decision, consequences). A record can change: when a decision is revisited, amend its record or add one that supersedes it, in the same change. |
<!-- /shared:agents-md-sections -->

| Section | What it must say |
|---|---|
| **Errors** | Never ignore an error. Handle it or return it with context. `_ = f()` is not handling it, and neither is a comment saying nothing can be done. |
| **Go rules lint cannot check** | The rules in [references/go.md](references/go.md) under "Rules for AGENTS.md". Copy them in. |

### 2. `make check` has these gates

On top of formatting, lint, tests with `-race`, and `govulncheck`:

- **`secrets`**: gitleaks over git history *and* the working tree, so a secret is caught before it is committed.
<!-- shared:secrets-fixtures -->
<!-- generated from shared/blocks/secrets-fixtures.md: edit it there, then run scripts/sync-shared.sh -->
- **Test values for secret settings** must not look like real secrets. gitleaks flags a key-like name (`API_KEY`, `token`, `secret`) set to a long random-looking literal, such as 16 mixed hex digits, in tests as well, so `secrets` fails in CI even where you could not run it. Use a low-entropy value such as `"kkkkkkkkkkkkkkkk"`, and do not allowlist test files: a real key pasted into a test must still fail.
<!-- /shared:secrets-fixtures -->
- **`rules`**: every spec rule has a test whose own name carries its ID, and no test names an ID the spec lacks under a prefix it uses. Use `templates/rule-coverage.sh` and `templates/skipped-tests.go`. A test whose first statement is `t.Skip` does not count.
- **Coverage gate with critical packages**: a total minimum, plus a higher bar for the packages where a bug costs most (billing, auth, scheduling rules), each measured from that package's own tests only. Each critical bar sits above the total minimum (95 against 80; 100 when the total is 100). In an adopted repository the gate also checks a per-file baseline, written from a fresh `make test` profile before the Makefile turns it on: a new file needs the default bar, and a listed file may not gain uncovered statements ([references/adoption.md](references/adoption.md#go-specifics)). Use `templates/coverage-gate.sh`.
- **Every gate runs**: `make check` runs each gate even after one fails and fails at the end, so a lint failure cannot hide what `govulncheck` finds (see [references/go.md](references/go.md#makefile-targets)).
- **Lint additions**: the `errcheck`, `errorlint`, `contextcheck` and related settings in [references/go.md](references/go.md), merged into your `.golangci.yml`.
- **`mutation`** (not in `check`; report-only in CI): mutation testing over a list of directories, starting with the critical packages that hold logic (comparisons, arithmetic). A critical package with nothing to mutate (only locking and storage calls) stays off the list, with the reason in a Makefile comment, because a run that tests zero mutants is a failure.

Details, commands and tool pinning: [references/go.md](references/go.md).

### 3. CI/CD follows these rules

- CI runs the same `make` targets as local, one job per gate.
<!-- shared:ci-rules -->
<!-- generated from shared/blocks/ci-rules.md: edit it there, then run scripts/sync-shared.sh -->
- **Blocking vs report-only is explicit.** AGENTS.md or the workflow header lists which jobs are required checks. The list only documents them: a branch ruleset on `main` that requires those checks is what blocks a merge, and only a repository admin can set it, so say in your final message that it still has to be set. A report-only job (mutation, Trivy, e2e while it stabilises) never fails on what its tool finds, or it blocks the deploy like a failed gate: the step that runs the tool records the exit status and ends with `exit 0` (an action step gets `continue-on-error: true`). Promote it to required once it has been stable, and change that ending: the step exits with the recorded status, and non-zero when the run produced no score; an action step loses its `continue-on-error`.
- Job ids are the required check names: keep them stable and do not add `name:` to those jobs.
- **Deploy only after every required check passes on `main`.**
<!-- /shared:ci-rules -->
- CI installs Go from `go-version-file: go.mod`, so the `go` line in go.mod names the Go you build and format with (`go version`): keep the line `go mod init` wrote, and raise it when you upgrade. A lower line puts an older gofmt in CI, which can align code differently and fail the formatting gate there while it passes locally.
- Tools are built from source through the Go module proxy and pinned in go.mod files (no GitHub release downloads, which fail during outages and skip checksum verification).
- Dependabot covers the root module, every `tools/*` module, and `github-actions`.
- Optional, by situation ([references/optional-ci.md](references/optional-ci.md)): SonarQube Server or SonarQube Cloud when an organisation and token exist; Semgrep, report-only, for security patterns and custom rules from AGENTS.md; Trivy with an SBOM, report-only, when licences or a supply-chain inventory matter (govulncheck stays the blocking vulnerability gate); browser tests, report-only until stable, when there is a UI.

Snippets for the report-only job, the secrets job and deploy gating: [references/ci-cd.md](references/ci-cd.md).

## Verify before reporting done

Run `make check` and show each new gate failing once, then restore:

| Gate | Deliberate violation |
|---|---|
| `secrets` | a file containing a fake token in a common token format, in the working tree (delete it afterwards) |
| `rules` | add a rule to `docs/spec.md` with no test; then a test whose name carries a number the spec lacks under a prefix it uses (`BOOK-99` when the spec has `BOOK-1`; an unknown prefix is not checked); then break the listing (a test file that does not compile); then make a rule's only test start with `t.Skip(…)`: each must fail `rules`. A rule ID only in a subtest name or a comment around the test must fail too |
| coverage gate | raise the minimum above the current figure; in an adopted repository, also add an untested file to a critical package |
| `check` runs every gate | the lint violation below: `check` fails, names `lint`, and its output still shows `vuln` and the gates after it running |
| lint additions | `_ = os.Remove("x")` in a scratch file (errcheck with `check-blank`) |
| report-only job | reason through it: a failing step still ends the job as success |

<!-- shared:verify-report -->
<!-- generated from shared/blocks/verify-report.md: edit it there, then run scripts/sync-shared.sh -->
Report what you ran and what each printed. Then give a `Gates:` list with one line for every gate, not only those in the table above: each gate in `check`, mutation, and any that is report-only or was left out. Mark each with one of:

- `proven`: you showed it failing on a deliberate violation, and say which;
- `passes, not proven`: it ran clean but you never showed it failing;
- `not run`: it could not run here, and say why. Add where it has run instead: `not run here, passes in CI` with the CI run you saw, or `not run anywhere` when no CI run exists yet (nothing is pushed, or the job has not run). A gate not run anywhere is written but untested: say that its first CI run is still to be read;
- `not available`: an existing repository's versions cannot run it, so it was left out; say what would make it available and what goes unchecked.

**Your sandbox is not the project.** When your own sandbox stops a gate from running (it blocks ports or the network, or a folder is read-only), do not change code, tests, dependencies or config to get round it. That includes picking another test library or an in-process stand-in because the real one cannot run here, and skipping a test. The gate is `not run`, with the command you ran and what the sandbox refused. Do not say it will pass in CI unless you saw a CI run.
<!-- /shared:verify-report -->

## The contract's files

Each of these exists when the whole contract applies. In an existing repository, adoption.md's exceptions come first.

| File | From |
|---|---|
| `docs/ai-review-log.md` | `templates/ai-review-log.md` |
| `docs/adr/0001-<first decision>.md` | `templates/adr.md` (a good first ADR: standard library first, or the database choice) |
| `scripts/coverage-gate.sh` | `templates/coverage-gate.sh` |
| `scripts/rule-coverage.sh` | `templates/rule-coverage.sh` |
| `scripts/skipped-tests.go` | `templates/skipped-tests.go` |
| `scripts/gitleaks-worktree.toml` | `templates/gitleaks-worktree.toml` (keep its allowlist in step with `.gitignore`) |
