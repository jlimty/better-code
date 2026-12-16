---
name: better-code-go
description: Use when starting a new Go project, service, API or CLI, or when asked to set up or audit a Go repository's quality gates, CI/CD (GitHub Actions, Dependabot, golangci-lint, govulncheck, go test), AGENTS.md or review controls for AI-written code. Not for routine feature work or bug fixes; a repository that has these controls carries them in its AGENTS.md.
---

# Better code: Go

## Overview

Set the repository up the way you normally would: layout, Makefile, golangci-lint, pinned tools, CI, Dependabot. This skill is the part you leave out by default: the controls that make AI-written code safe for a human to review and keep it safe as the project grows.

**When the whole contract applies (see Scope), the repository is not ready until every item below exists.** Each item is an addition to your usual setup, not a replacement.

<!-- shared:scope -->
## Scope

How much of this skill applies depends on the task:

| Task | What applies |
|---|---|
| A new repository | The whole contract. |
| The user asks to adopt these controls in an existing repository | The whole contract, added to what is there: merge into its check command, CI and instruction files, and keep their content. Read [references/adoption.md](references/adoption.md) first: each gate starts from the repository's current state. |
| The user asks for one part (CI, one gate, `AGENTS.md`) | That part only, built on the controls the repository already has, and the verify step for each gate you add or change. In an existing repository, first read what [references/adoption.md](references/adoption.md) says about that part. |
| The user asks for an audit or a review of the controls | A report: each contract item as present, missing or weaker than described, with the file and line. Change nothing unless asked: when you finish, the repository holds the same files as when you started, ignored ones included. Run its checks in a clone outside it (in a scratch folder as Verify says, dependencies installed there) and report what each printed. A check you cannot run that way is `not run`, with the reason. |
| Feature work or a bug fix in a repository that already has the contract | The repository's `AGENTS.md`. Add nothing from here again. |
| Feature work or a bug fix in a repository without the contract | Do the task. Add no contract file, gate, CI job or instruction file. In your final message, say in a line or two which controls are missing and offer to add them. |

The user's request and the repository's own instruction files come first, then any other skill that sets how the work is done (planning, test-first, review). This skill adds controls to a repository and replaces none of those.

Paths under `references/` and `templates/` are relative to the folder this file is in, not to the project you are working on. Copy a template file as it is (`cp`, or your file tools where the shell cannot read this folder), then change only what this skill says to change; do not retype it.
<!-- /shared:scope -->

### Which reference to read

| File | Read it when |
|---|---|
| [references/go.md](references/go.md) | you add or change a gate |
| [references/ci-cd.md](references/ci-cd.md) | you add or change CI, Dependabot or a deploy |
| [references/adoption.md](references/adoption.md) | you add these controls to an existing repository |
| [references/database.md](references/database.md) | the project's tests use a database or another service |
| [references/http-server.md](references/http-server.md) | the project serves HTTP requests (an API or web service) |
| [references/verify.md](references/verify.md) | you are proving gates before reporting done |
| [references/optional-ci.md](references/optional-ci.md) | the user asks for SonarQube, Semgrep, Trivy/SBOM or browser tests, or the repository already has Sonar config, a browser UI or an SBOM/SAST job |

For an audit, read each one that fits the repository (except `verify.md`). They say what to check for; change nothing.

## The contract

### 1. AGENTS.md has these sections

<!-- shared:agents-md-sections -->
The rules live in `AGENTS.md`, which most agents read directly. A new repository also gets a `CLAUDE.md` containing only `@AGENTS.md`, for Claude Code. An existing `CLAUDE.md` keeps its content, plus `@AGENTS.md` unless `AGENTS.md` is ignored ([adoption.md](references/adoption.md)). Besides your usual commands, layout and conventions, `AGENTS.md` contains each of these, worded for the project:

| Section | What it must say |
|---|---|
| **Spec and rule IDs** | Where the spec lives. Each behaviour rule has an ID, which starts a list item's bold label (`- **BOOK-1** …`, `- **BOOK-1 Overlaps:** …`) or a table row's first cell (`\| BOOK-1 \| … \|`). If there is no spec yet, create it with the first rules before the code. A fenced code block holds examples, not rules. With the `rules` gate, the header of `scripts/rule-coverage.sh` has the exact format. |
| **Tests from rules** | Tests are written from the rule IDs, not from the implementation. Every rule has a test whose own name carries its ID at the start of a word (a comment, docstring, file, class, subtest or `describe` name does not count), and that is not skipped unconditionally (see the language reference for the runner's skip rules; the reviewer checks conditional and in-body skips). The gate fails on an unknown ID under a prefix the spec still uses; when a prefix loses its last rule, remove its tests in the same change. |
| **Gates are proven** | A new or changed gate is shown failing on a deliberate violation before it is trusted, including when its own tool is missing or crashes. |
| **Your sandbox is not the project** | When the agent's own sandbox stops a gate (blocked ports or network, a read-only folder, a package that will not install), the agent changes no code, tests, dependencies or config to get round it, and does not run the gate another way: not on a different set of packages from the lock file, against a stand-in, or with a test skipped. The gate is `not run` in the handoff, with the command and what the sandbox refused. A CI pass is claimed only when a CI run was seen. |
| **High-risk changes** | Agents flag these for the human to read line by line before commit: money or numeric arithmetic (overflow, rounding), time and time zones, concurrency, SQL and transactions, auth and input validation, CI gates and deploy settings, new dependencies, any departure from the spec. |
| **AI review log** | Every AI mistake found goes in `docs/ai-review-log.md` (copy `templates/ai-review-log.md`): what went wrong, what caught it, the fix, and a guardrail decision. Prefer the strongest that fits: a lint rule, then a test, then an AGENTS.md rule, or "none" with a reason. |
| **Handoff** | Every change ends with a final message (and a pull request description, when there is one) that has two labelled parts, even when one is empty. `High-risk:` each high-risk part as a file with a line range, or a named function, constraint or migration, so the reviewer can open it without searching; `none` when nothing on the list was touched. `Review log:` the mistake and guardrail decision added to `docs/ai-review-log.md`, or "no mistake of mine to log". |
| **Decisions** | `README.md` is the primary documentation, updated in the same change. A decision whose reasoning must survive goes in `docs/adr/NNNN-title.md` (copy `templates/adr.md`; context, decision, consequences). Record the first decision (`0001-*.md`) on setup; when a decision is revisited, amend its record or supersede it in the same change. |
<!-- /shared:agents-md-sections -->

| Section | What it must say |
|---|---|
| **Errors** | Never ignore an error. Handle it or return it with context. `_ = f()` is not handling it, and neither is a comment saying nothing can be done. |
| **Go rules lint cannot check** | Copy in "Rules for AGENTS.md" from [references/go.md](references/go.md). |

### 2. `make check` has these gates

On top of formatting, lint, tests with `-race`, and `govulncheck`:

- **`secrets`**: gitleaks over git history *and* the working tree (copy `templates/gitleaks-worktree.toml` to `scripts/gitleaks-worktree.toml` and keep its allowlist in step with `.gitignore`), so a secret is caught before it is committed.
<!-- shared:secrets-fixtures -->
- **Test values for secret settings** must not look like real secrets. gitleaks flags a key-like name (`API_KEY`, `token`, `secret`) set to a long random-looking literal, such as 16 mixed hex digits, in tests as well, so `secrets` fails in CI even where you could not run it. Use a low-entropy value such as `"kkkkkkkkkkkkkkkk"`, and do not allowlist test files: a real key pasted into a test must still fail.
<!-- /shared:secrets-fixtures -->
- **`rules`**: every spec rule has a test whose own name carries its ID, and no test names an ID the spec lacks under a prefix it uses. Use `templates/rule-coverage.sh` and `templates/skipped-tests.go`. A test whose first statement is `t.Skip` does not count.
- **Coverage gate with critical packages**: a total minimum, plus a higher bar for the packages where a bug costs most (billing, auth, scheduling rules), each measured from that package's own tests only. Each critical bar sits above the total minimum (95 against 80; 100 when the total is 100). In an adopted repository the gate also checks a per-file baseline, written from a fresh `make test` profile before the Makefile turns it on: a new file needs the default bar, and a listed file may not gain uncovered statements ([references/adoption.md](references/adoption.md#go-specifics)). Use `templates/coverage-gate.sh`.
- **Every gate runs**: `make check` runs each gate even after one fails, prints `check: not run:` for any gate that skipped locally via `CHECK_NOT_RUN`, and fails at the end naming every failed gate (see [references/go.md](references/go.md#makefile-targets)).
- **Lint additions**: the `errcheck`, `errorlint`, `contextcheck` and related settings in [references/go.md](references/go.md), merged into your `.golangci.yml`.
- **`test-race`**, when requests can write to a database concurrently: concurrency tests run 20 times (`go test -race -count=20`) against the real engine over separate connections, guarded by `templates/needs-env.sh` ([references/database.md](references/database.md)).
- **`test-server`**, when a new project starts a server: the only tests that open a port ([references/http-server.md](references/http-server.md)).
- **A gate that needs a database or another service** goes through `templates/needs-env.sh` ([references/database.md](references/database.md)): `test-race`, and `test` too where the whole suite needs it. In CI it always runs.
- **`mutation`** (not in `check`; report-only in CI): mutation testing over a list of directories, starting with the critical packages that hold logic (comparisons, arithmetic). A critical package with nothing to mutate (only locking and storage calls) stays off the list, with the reason in a Makefile comment, because a run that tests zero mutants is a failure.

Details, commands and tool pinning: [references/go.md](references/go.md).

### 3. CI/CD follows these rules

- CI runs the same `make` targets as local, one job per gate.
<!-- shared:ci-rules -->
- **Blocking vs report-only is explicit.** AGENTS.md or the workflow header lists which jobs are required checks. The list only documents them: a branch ruleset on `main` that requires those checks is what blocks a merge, and only a repository admin can set it, so say in your final message that it still has to be set. A report-only job (mutation, Trivy, e2e while it stabilises) must end as success whatever its tool finds, or it blocks deploys; see [references/ci-cd.md](references/ci-cd.md#report-only-job-pattern) for the pattern and promotion.
- Job ids are the required check names: keep them stable and do not add `name:` to those jobs.
- **Deploy only after every required check passes on `main`.**
<!-- /shared:ci-rules -->
- CI installs Go from `go-version-file: go.mod`, so the `go` line in go.mod names the Go you build and format with (`go version`): keep the line `go mod init` wrote, and raise it when you upgrade. A lower line puts an older gofmt in CI, which can align code differently and fail the formatting gate there while it passes locally.
- Tools are built from source through the Go module proxy and pinned in go.mod files (no GitHub release downloads, which fail during outages and skip checksum verification).
- Dependabot covers the root module, every `tools/*` module, and `github-actions`.
- Add jobs from [references/optional-ci.md](references/optional-ci.md) only when its trigger above holds; govulncheck stays the blocking vulnerability gate.

Snippets for the report-only job, the secrets job and deploy gating: [references/ci-cd.md](references/ci-cd.md).

## Verify before reporting done

Run `make check` and show each new or changed gate failing once on a deliberate violation, then restore: read [references/verify.md](references/verify.md) for each gate's proof and the full files checklist.

`check` ends with a `check: not run:` line naming each gate that needs something this machine lacks (such as `test-race` or `test` without its database). List each as `not run` and show it in CI. Do not remove any of them from `check`, and do not start a database or a container to run one unless the user has said you may.

<!-- shared:verify-report -->
**Scratch work outside the repository goes in a folder you made.** Create it with `mktemp -d`, as in `mktemp -d "${TMPDIR:-/tmp}/proof.XXXXXX"`, never under a fixed name such as `/tmp/proof`: other sessions share the temp folder. Leave these folders in place: list them in your final message and offer to delete them.

Report what you ran and what each printed. Then give a `Gates:` list with one line for every gate, not only those in [references/verify.md](references/verify.md): each gate in `check`, mutation, and any that is report-only or was left out. Mark each with one of:

- `proven`: you showed it failing on a deliberate violation, and say which;
- `passes, not proven`: it ran clean but you never showed it failing;
- `not run`: it could not run here, and say why. Add where it has run instead: `not run here, passes in CI` with the CI run you saw, or `not run anywhere` when no CI run exists yet (nothing is pushed, or the job has not run). A gate not run anywhere is written but untested: say that its first CI run is still to be read;
- `not available`: an existing repository's versions cannot run it, so it was left out; say what would make it available and what goes unchecked.

**Your sandbox is not the project** (see section 1): never work round a sandbox block with stand-ins, skipped tests or config changes; mark the gate `not run` with what was refused, and claim CI only when you saw the run.
<!-- /shared:verify-report -->
