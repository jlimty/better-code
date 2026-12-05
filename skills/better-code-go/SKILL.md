---
name: better-code-go
description: Use when starting a new Go project or service, when setting up a Go repository's tooling, quality gates, CI/CD (GitHub Actions, Dependabot, SonarQube, Trivy) or AGENTS.md/CLAUDE.md, or when Go code is written by AI coding agents for a human to review.
---

# Better code: Go

## Overview

Set the repository up the way you normally would: layout, Makefile, golangci-lint, pinned tools, CI, Dependabot. You already do that well. This skill is the part you leave out by default: the controls that make AI-written code safe for a human to review and keep it safe as the project grows.

**The repository is not ready until every item in the contract below exists.** Each item is an addition to your usual setup, not a replacement.

## The contract

### 1. AGENTS.md has these sections

<!-- shared:agents-md-sections -->
<!-- generated from shared/blocks/agents-md-sections.md: edit it there, then run scripts/sync-shared.sh -->
`CLAUDE.md` contains only `@AGENTS.md`. Besides your usual commands, layout and conventions, `AGENTS.md` contains each of these, worded for the project:

| Section | What it must say |
|---|---|
| **Spec and rule IDs** | Where the spec lives. Behaviour rules carry IDs (`BOOK-1`, `AUTH-3`), and each rule is a list item whose bold label starts with its ID (`- **BOOK-1** …`, `- **BOOK-1 Overlaps:** …`) or a table row whose first cell starts with the ID (`\| BOOK-1 \| … \|`). If there is no spec yet, say rules get IDs as they are written. |
| **Tests from rules** | Tests are written from the rule IDs, not from the implementation. Every rule has at least one test whose own name carries its ID at the start of a word (`TestCreateBooking_BOOK3_RejectsOverlap`, `test_book3_rejects_overlap`, `'BOOK-3: rejects an overlap'`); a comment, a docstring, or the name of the file, class or `describe` block around the test does not count, and neither does a skipped or `todo` test. The `rules` gate checks the names, and fails on a test name that carries an ID the spec does not define, and leaves out a test its runner skips unconditionally (`it.skip`, `it.todo`, `@pytest.mark.skip`, `#[ignore]`, `@Disabled`, a Go test whose first statement is `t.Skip`). A skip with a condition still counts, and the gate cannot see a skip inside a test body, so the reviewer checks those. A test that only restates the code proves nothing. |
| **Gates are proven** | A new or changed gate is shown failing on a deliberate violation before it is trusted, including when its own tool is missing or crashes. |
| **High-risk changes** | Agents flag these for the human to read line by line before commit: money or numeric arithmetic (overflow, rounding), time and time zones, concurrency, SQL and transactions, auth and input validation, CI gates and deploy settings, new dependencies, any departure from the spec. |
| **AI review log** | Every AI mistake found goes in `docs/ai-review-log.md`: what went wrong, what caught it, the fix, and a guardrail decision. Prefer the strongest guardrail that fits: a lint rule, then a test, then an AGENTS.md rule, or "none" with a reason. |
| **Decisions** | `README.md` is the primary documentation, updated in the same change. A decision whose reasoning must survive goes in `docs/adr/NNNN-title.md` (context, decision, consequences). |
<!-- /shared:agents-md-sections -->

| Section | What it must say |
|---|---|
| **Errors** | Never ignore an error. Handle it or return it with context. `_ = f()` is not handling it, and neither is a comment saying nothing can be done. |
| **Go rules lint cannot check** | The rules in [references/go.md](references/go.md) under "Rules for AGENTS.md". Copy them in. |

### 2. `make check` has these gates

On top of formatting, lint, tests with `-race`, and `govulncheck`:

- **`secrets`**: gitleaks over git history *and* the working tree, so a secret is caught before it is committed.
- **`rules`**: every spec rule has a test whose own name carries its ID, and no test names an ID the spec lacks. Use `templates/rule-coverage.sh` and `templates/skipped-tests.go`. A test whose first statement is `t.Skip` does not count.
- **Coverage gate with critical packages**: a total minimum, plus a higher bar for the packages where a bug costs most (billing, auth, scheduling rules), each measured from that package's own tests only. Use `templates/coverage-gate.sh`.
- **Lint additions**: the `errcheck`, `errorlint`, `contextcheck` and related settings in [references/go.md](references/go.md), merged into your `.golangci.yml`.
- **`mutation`** (not in `check`; report-only in CI): mutation testing over a list of directories, starting with the critical packages that hold logic (comparisons, arithmetic). A critical package with nothing to mutate (only locking and storage calls) stays off the list, with the reason in a Makefile comment, because a run that tests zero mutants is a failure.

Details, commands and tool pinning: [references/go.md](references/go.md).

### 3. CI/CD follows these rules

- CI runs the same `make` targets as local, one job per gate.
<!-- shared:ci-rules -->
<!-- generated from shared/blocks/ci-rules.md: edit it there, then run scripts/sync-shared.sh -->
- **Blocking vs report-only is explicit.** AGENTS.md or the workflow header lists which jobs are required checks. A report-only job (mutation, Trivy, e2e while it stabilises) uses `continue-on-error` on its steps and always exits 0, or it blocks the deploy like a failed gate. Promote it to required once it has been stable.
- Job ids are the required check names: keep them stable and do not add `name:` to those jobs.
- **Deploy only after every required check passes on `main`.**
<!-- /shared:ci-rules -->
- Tools are built from source through the Go module proxy and pinned in go.mod files (no GitHub release downloads, which fail during outages and skip checksum verification).
- Dependabot covers the root module, every `tools/*` module, and `github-actions`.
- Optional, by situation: SonarQube/SonarCloud when an organisation and token exist; Trivy with an SBOM, report-only, when licences or a supply-chain inventory matter (govulncheck stays the blocking vulnerability gate); browser tests, report-only until stable, when there is a UI.

Snippets for the report-only job, the secrets job and deploy gating: [references/ci-cd.md](references/ci-cd.md).

### 4. These files exist

| File | From |
|---|---|
| `docs/ai-review-log.md` | `templates/ai-review-log.md` |
| `docs/adr/0001-<first decision>.md` | `templates/adr.md` (a good first ADR: standard library first, or the database choice) |
| `scripts/coverage-gate.sh` | `templates/coverage-gate.sh` |
| `scripts/rule-coverage.sh` | `templates/rule-coverage.sh` |
| `scripts/skipped-tests.go` | `templates/skipped-tests.go` |
| `scripts/gitleaks-worktree.toml` | `templates/gitleaks-worktree.toml` (keep its allowlist in step with `.gitignore`) |

## Verify before reporting done

Run `make check` and show each new gate failing once, then restore:

| Gate | Deliberate violation |
|---|---|
| `secrets` | a file containing a fake token in a common token format, in the working tree (delete it afterwards) |
| `rules` | add a rule to `docs/spec.md` with no test; then a test whose name carries an ID the spec lacks; then break the listing (a test file that does not compile); then make a rule's only test start with `t.Skip(…)`: each must fail `rules`. A rule ID only in a subtest name or a comment around the test must fail too |
| coverage gate | raise the minimum above the current figure |
| lint additions | `_ = os.Remove("x")` in a scratch file (errcheck with `check-blank`) |
| report-only job | reason through it: a failing step still ends the job as success |

<!-- shared:verify-report -->
<!-- generated from shared/blocks/verify-report.md: edit it there, then run scripts/sync-shared.sh -->
Report what you ran and what each printed. If a gate could not be shown failing, say so.
<!-- /shared:verify-report -->

## Common mistakes

| Mistake | Effect | Fix |
|---|---|---|
| A critical package's coverage measured with `-coverpkg=./...` | Other packages' tests meet its bar for it | A separate profile from that package's own tests |
| `gitleaks dir` with no config | Scans ignored build output and coverage files | `--config scripts/gitleaks-worktree.toml` with an allowlist |
| A gate that ignores its tool's exit status (`out=$(gofmt -l .)` alone) | Passes when the tool is missing or crashes | `out=$(gofmt -l .) \|\| exit 1`, then test the output |
| Mutation run with the default timeout | Every mutant "times out" and the score reads 0% | `--timeout-coefficient` (see go.md) |

<!-- shared:common-mistakes -->
<!-- generated from shared/blocks/common-mistakes.md: edit it there, then run scripts/sync-shared.sh -->
| Mistake | Effect | Fix |
|---|---|---|
| A report-only job exits non-zero | It blocks merges and deploys like a required gate | `continue-on-error` on each step that can fail; the summary step ends with `exit 0` |
| A rule ID only in a comment, a docstring, or a file, class or `describe` name | The `rules` gate fails, and no one can tell which test checks the rule | The ID at the start of a word in the test's own name |
<!-- /shared:common-mistakes -->
