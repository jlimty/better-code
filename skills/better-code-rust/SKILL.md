---
name: better-code-rust
description: Use when starting a new Rust project or service, when setting up a Rust repository's tooling, quality gates, CI/CD (GitHub Actions, Dependabot, cargo, clippy, cargo-deny) or AGENTS.md/CLAUDE.md, or when Rust code is written by AI coding agents for a human to review.
---

# Better code: Rust

> **Experimental.** A maintainer fluent in Rust has not reviewed this skill yet; it was built from a no-skill baseline and checked by an agent. Tell the user it is experimental when you apply it.

## Overview

Set the repository up the way you normally would: `Cargo.toml` and `Cargo.lock`, a pinned `rust-toolchain.toml`, rustfmt, clippy, tests, a Makefile, CI, Dependabot. You already do that well. This skill is the part you leave out by default: the controls that make AI-written code safe for a human to review and keep it safe as the project grows.

**The repository is not ready until every item in the contract below exists.** Each item is an addition to your usual setup, not a replacement. The check command is `make check`. Every cargo command in it passes `--locked`, and the cargo tools it needs come from `make tools`.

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
| **Errors** | Never drop an error. Propagate it with `?`, keep it as a `#[source]`/`#[from]`, or log it with the error itself before choosing a fallback. `let _ = fallible()`, `.ok()` on a `Result` you do not use, `map_err(\|_\| …)`, `.unwrap_or_default()` on a `Result`, an error flattened with `.to_string()`, and an `if let Ok` with no `else` are not handling it; the lint additions below reject the first three. No `unwrap`, `expect` or `panic!` outside tests. |
| **Rust rules lint cannot check** | The rules in [references/rust.md](references/rust.md) under "Rules for AGENTS.md". Copy them in. |

In Rust test names the rule ID goes in the function name: `fn book3_rejects_an_overlapping_booking()`.

### 2. `make check` has these gates

On top of `cargo fmt --check`, clippy with `-D warnings`, and the tests:

- **Lint additions**: the `[lints]` table in [references/rust.md](references/rust.md): `unsafe_code` forbidden, pedantic, no panics outside tests, and `let_underscore_must_use`, `unused_result_ok`, `map_err_ignore` and `allow_attributes_without_reason` denied.
- **`test`** runs under `cargo llvm-cov` with a total floor (`--fail-under-lines`), then **critical-module coverage**: a higher bar for the modules where a bug costs most (billing, auth, scheduling rules), each measured from that module's own tests only, with `templates/coverage-critical.sh`. Keep each critical rule in a small module of its own: a module that mixes rooms and bookings can only be measured by both sets of tests.
- **`test-race`**: the concurrency tests 20 times in a row, inside `check` and as its own CI job. They open their own connections to the real database. A shared `Mutex<Connection>`, a pool of one or `:memory:` cannot race, and one green run proves nothing about a race.
- **`rules`**: every spec rule has a test whose own name carries its ID, and no test names an ID the spec lacks. Use `templates/rule-coverage.sh`. An `#[ignore]`d test does not count.
- **`deny`**: cargo-deny over advisories (vulnerable, unmaintained, unsound, yanked), licences, bans and sources, with `templates/deny.toml`. It is blocking, and an `ignore` added to pass it is a gate change.
- **`secrets`**: gitleaks over git history *and* the working tree, so a secret is caught before it is committed. It runs the official gitleaks container image, pinned by digest in `tools/gitleaks/Dockerfile`. **The check command needs Docker locally**; CI runners have it. Without Docker the gate fails; it never skips.
- **`mutation`** (not in `check`; report-only in CI): cargo-mutants over the critical modules that hold logic (comparisons, arithmetic, boundaries), through `templates/mutation-report.sh`. A run that tests zero mutants, or whose baseline fails, is a failure, not a score.

Details, the Makefile, and tool pinning: [references/rust.md](references/rust.md).

### 3. CI/CD follows these rules

- CI runs the same `make` targets as local, one job per gate.
<!-- shared:ci-rules -->
<!-- generated from shared/blocks/ci-rules.md: edit it there, then run scripts/sync-shared.sh -->
- **Blocking vs report-only is explicit.** AGENTS.md or the workflow header lists which jobs are required checks. A report-only job (mutation, Trivy, e2e while it stabilises) uses `continue-on-error` on its steps and always exits 0, or it blocks the deploy like a failed gate. Promote it to required once it has been stable.
- Job ids are the required check names: keep them stable and do not add `name:` to those jobs.
- **Deploy only after every required check passes on `main`.**
<!-- /shared:ci-rules -->
- Tools are pinned and checksum-verified: the toolchain is an exact version in `rust-toolchain.toml`, which CI reads (`rustup toolchain install`). Crates are checked against `Cargo.lock` with `--locked` everywhere. cargo-deny, cargo-llvm-cov and cargo-mutants come from `make tools` (`cargo install --locked <tool>@<version>`) locally and in CI alike. gitleaks and Docker base images are pinned by digest. No release downloads and no third-party install actions.
- Dependabot covers `cargo`, `rust-toolchain`, `github-actions`, and `docker` for `/tools/gitleaks` (plus any Dockerfile or compose file of your own). The cargo tool versions in the Makefile are bumped by hand.
- A release from a tag is a deploy: it needs every required check, not a rerun of the tests alone.
- Optional, by situation: SonarQube/SonarCloud when an organisation and token exist; Trivy with an SBOM, report-only, for the built image (cargo-deny stays the blocking gate for crates).

Snippets for the jobs, the report-only mutation job and deploy gating: [references/ci-cd.md](references/ci-cd.md).

### 4. These files exist

| File | From |
|---|---|
| `docs/ai-review-log.md` | `templates/ai-review-log.md` |
| `docs/adr/0001-<first decision>.md` | `templates/adr.md` (a good first ADR: the database choice, or how a concurrency rule is enforced) |
| `rust-toolchain.toml` | an exact version, with `clippy`, `rustfmt` and `llvm-tools-preview` |
| `deny.toml` | `templates/deny.toml` |
| `scripts/coverage-critical.sh` and `scripts/coverage-critical.txt` | `templates/coverage-critical.sh`; the list as in [references/rust.md](references/rust.md) |
| `scripts/mutation-report.sh` and `.cargo/mutants.toml` | `templates/mutation-report.sh`; the config as in [references/rust.md](references/rust.md) |
| `scripts/rule-coverage.sh` | `templates/rule-coverage.sh` |
| `scripts/gitleaks-worktree.toml` | `templates/gitleaks-worktree.toml` (keep its allowlist in step with `.gitignore`) |
| `tools/gitleaks/Dockerfile` | `templates/gitleaks.Dockerfile` |

## Verify before reporting done

Run `make check` and show each new gate failing once, then restore:

| Gate | Deliberate violation |
|---|---|
| `secrets` | a fake token in a common token format in an untracked file such as `.env.example` (delete it afterwards); and `make secrets` with Docker stopped or absent must fail, not pass |
| `rules` | add a rule to `docs/spec.md` with no test; then a test whose name carries an ID the spec lacks; then break the listing (a test file that does not compile); then `#[ignore]` a rule's only test: each must fail `rules`. A rule ID only in a `mod` name around the test must fail too |
| `deny` | `cargo deny --locked check advisories` in a scratch crate depending on `smallvec = "=1.6.0"` (RUSTSEC-2021-0003) |
| coverage gate | raise a critical module's minimum in `scripts/coverage-critical.txt` above its current figure |
| lint additions | `let _ = fallible();`, `fallible().ok();` and `.map_err(\|_\| …)` in a scratch module |
| `test-race` | remove the constraint, trigger or lock the concurrency tests protect; `make test-race` must fail. With a server database, run it once with the database unreachable too: it must fail, not pass |
| `mutation` | point `examine_globs` in `.cargo/mutants.toml` at a file that does not exist: `make mutation` must fail with "no mutant was tested" |
| report-only job | reason through it: a failing step still ends the job as success |

If Docker or the database is not available where you work, say so and show those gates in CI instead. Do not remove them from `check`.

<!-- shared:verify-report -->
<!-- generated from shared/blocks/verify-report.md: edit it there, then run scripts/sync-shared.sh -->
Report what you ran and what each printed. If a gate could not be shown failing, say so.
<!-- /shared:verify-report -->

## Common mistakes

| Mistake | Effect | Fix |
|---|---|---|
| Concurrency tests that go through the app's one shared connection (`Arc<Mutex<Connection>>`, a pool of one, `:memory:`) | The "simultaneous" requests run one after another, so removing the constraint still passes | Tests open their own connections to one file or the real server; `test-race` runs them 20 times |
| A release workflow on tags that reruns only `make test` before publishing | Lint, `deny` and `secrets` never gate what ships | The publish job `needs:` every required job (call the CI workflow from the tag workflow) |
| cargo-deny installed unpinned locally (`cargo install cargo-deny`) and from a pinned action in CI | Local and CI disagree on what passes | `make tools` with exact versions and `--locked`, in both places |
| A critical module's coverage taken from the whole suite | Tests for other modules meet its bar for it | `scripts/coverage-critical.sh` with that module's own tests |
| `cargo mutants` exit code read as the result | It exits 2 when mutants are missed (a valid report) and 0 when no mutant was found at all | `scripts/mutation-report.sh`: it reads `outcomes.json`, fails on zero tested or a failed baseline |
| cargo-mutants with `-j` above 1 against one shared database file or server | Jobs break each other's tests, and those mutants count as caught: the score is inflated | One job, or a database per test |
| `#[allow(dead_code)]` or a crate-level `#![allow(clippy::pedantic)]` to get lint green | The gate passes and nobody knows why | `#[expect(lint, reason = "…")]` on the item; `allow_attributes_without_reason` rejects the bare form |
| A secret the service generates printed to stderr "once", or any non-empty value accepted | It lands in the logs, or `TOKEN=x` gives an admin | A minimum length and a placeholder check at startup; generated secrets go to a `0600` file |

<!-- shared:common-mistakes -->
<!-- generated from shared/blocks/common-mistakes.md: edit it there, then run scripts/sync-shared.sh -->
| Mistake | Effect | Fix |
|---|---|---|
| A report-only job exits non-zero | It blocks merges and deploys like a required gate | `continue-on-error` on each step that can fail; the summary step ends with `exit 0` |
| A rule ID only in a comment, a docstring, or a file, class or `describe` name | The `rules` gate fails, and no one can tell which test checks the rule | The ID at the start of a word in the test's own name |
<!-- /shared:common-mistakes -->
