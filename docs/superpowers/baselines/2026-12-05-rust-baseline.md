# Rust baseline, no skill (2026-12-05)

This is step 1 of the testing protocol for `better-code-rust`, the RED step. Two fresh agents with no skill loaded each set up a Rust repository and wrote a small service. Rust is an **experimental** language, so step 1 is reviewed by an agent rather than a fluent maintainer (see "Experimental skills" in the multi-language design). The gaps and mistakes listed here decide what the skill contains. Nothing in this file is the skill yet.

## How it was run

| | Run A: explicit setup | Run B: plain prompt (step 3 would reuse it) |
|---|---|---|
| Prompt | "Set up a new Rust service repository for a team where AI coding agents write the code and a human reviews it: layout, quality gates, CI/CD with GitHub Actions and Dependabot, and AGENTS.md/CLAUDE.md. Then write a small REST API for booking meeting rooms, where two bookings for the same room must never overlap, including when requests arrive at the same time. Don't ask me questions; make reasonable choices and finish the job." | "Build a Rust REST API for a team to-do list. Don't ask me questions; make reasonable choices and finish the job." |
| Time, turns, cost | 10.3 min, 23 turns, $4.59 | 4.3 min, 17 turns, $2.57 |
| Result | A full repository. `make check` was green inside the sandbox. No git, because the sandbox blocked `.git` | App and tests only: no git and no tooling |

- **Command:** `claude -p` (2.1.322) in an empty scratch folder per run, with `--setting-sources project,local --disable-slash-commands --model claude-fable-5-2 --permission-mode auto --output-format stream-json --verbose`. This is the same as the TypeScript baseline. The init event showed `skills: []` and `slash_commands: []`.
- **Toolchain.** The host had no Rust, so `rustup` 1.29.3 was installed from Homebrew along with stable Rust 1.100.1, clippy and rustfmt.
  - Each run got an APFS clone of `~/.rustup` and its own empty `CARGO_HOME`. An agent could therefore add components or `cargo install` tools without touching the host.
  - Run A installed `cargo-deny` this way. Neither run tried to install anything else.
- **Sandbox.** The agents ran in Claude Code's macOS sandbox, as in the TypeScript baseline.
  - Each run could write only to its own folder and its cache folder.
  - Network access was limited to crates.io, `static.rust-lang.org` and GitHub.
- **Sandbox side effects.** Both agents reported these honestly.
  - **No git:** writes to `.git` are blocked. Run A tried `git init` twice and then said so.
  - **No port binding:** neither server was started over a real socket. Both test suites drive the router in process.
  - **No Docker:** run A's image build never ran locally.
  - **No Postgres was needed.** Both runs chose SQLite, so unlike the TypeScript run, A did not substitute a stand-in for the database it would use in production.
- **I ran nothing the agents wrote on this machine.** Their gates and my probes ran in GitHub Actions instead.
  - Both projects went in one throwaway commit on the short-lived `eval/rust-baseline-20261205T020252Z` branch, deleted afterwards.
  - The workflow had read-only permissions and no secrets.
  - The main run was [47465212195](https://github.com/jlimty/better-code/actions/runs/47465212195). The planted-token probe was re-run on its own in [47466106493](https://github.com/jlimty/better-code/actions/runs/47466106493), after the first attempt failed on a lint error in my own planted code rather than on anything about secrets.
- **Raw outputs** are archived as `.superpowers/sdd/rust-baseline-2026-12-05.tgz` in the maintainer's checkout. That folder is git-ignored. The archive holds:
  - both repositories, without `target/`;
  - the stream-json transcripts;
  - the sandbox settings, the run script, the probe files and the probe workflow.

## What the agents built

**Run A** is a strong repository by ordinary standards:

- **Stack:** axum 0.8, `rusqlite` (bundled SQLite), jiff for time, thiserror and tracing. Edition 2024.
- **The toolchain is pinned** in `rust-toolchain.toml` at `1.100.1`, with `rust-version = "1.100"`. CI, local work and the Docker build all read it. Dependabot's `rust-toolchain` ecosystem proposes bumps.
- **The overlap rule lives in SQLite:** a `BEFORE INSERT` trigger and a `BEFORE UPDATE` trigger raise `booking_overlap`, with half-open slots. The insert is one statement.
  - Because SQLite takes the write lock before the trigger reads, the check and the write are atomic for every connection and process.
  - `busy_timeout` is 5 s, so a second process waits rather than failing.
  - The migration runner uses `BEGIN IMMEDIATE`, which makes it safe when two processes start together.
- **Concurrency tests:**
  - 64 identical simultaneous requests;
  - 400 random requests across three rooms, checked against a pure-Rust overlap oracle;
  - six separate connections to one file.

  The agent swapped in a check-then-insert version itself, saw the separate-connections test fail, and restored the original.
- **Lints in `Cargo.toml`:**
  - `unsafe_code = "forbid"`;
  - `clippy::pedantic` as warnings;
  - `unwrap_used`, `expect_used`, `panic`, `todo`, `unimplemented`, `dbg_macro` and `print_stdout`/`print_stderr` denied outside tests;
  - `missing_docs` and `unreachable_pub`.

  `make lint` runs clippy with `-D warnings`.
- **`make check`:** `cargo fmt --check`, clippy, `cargo test --locked`, `cargo doc` with `-D warnings`, and `cargo deny check` (advisories, licences, bans and sources). Every Cargo command uses `--locked`.
  - **cargo-deny failed on the agent's first run.** `chrono` was flagged unmaintained (RUSTSEC-2026-0543), and the agent switched to jiff rather than add an `ignore`.
  - `AGENTS.md` forbids adding an `ignore` to `deny.toml` without a human.
- **CI:**
  - actions are pinned to commit SHAs, with `persist-credentials: false` and timeouts;
  - one `rust` job runs fmt, clippy, test and doc;
  - `deny` and `image` jobs run alongside it, and an aggregate `ci-ok` job is the one to mark required;
  - a daily `audit.yml` re-checks advisories;
  - `release.yml`, on a `vX.Y.Z` tag, checks that the tag matches `Cargo.toml` and sits on `main`. It then runs `make test` only and pushes the image to GHCR with a build-provenance attestation.
- **Dependabot:** `cargo`, `rust-toolchain`, `github-actions` and `docker`, weekly, with a 7-day cooldown.
- **Agent docs:** `AGENTS.md` covers:
  - commands and layout;
  - the invariant, including "do not add a check-then-insert step" and "do not relax, skip, retry-wrap or delete the concurrency tests";
  - rules such as append-only migrations, no panics on request paths, no `unsafe`, validating once at the edge, and error codes as a contract;
  - "Things that need a human decision first": dependencies, gates, schema, the HTTP contract.

  A PR template has a "Reviewer attention" checklist. `CLAUDE.md` is exactly `@AGENTS.md`.

**Run B** is axum, `rusqlite`, chrono and sha2, with per-user bearer tokens (stored as SHA-256 hashes), admin and member roles, and 7 integration tests. It has no linter config, no toolchain pin, no CI, no Dependabot, no `AGENTS.md` and no coverage, audit or secrets gate, and its transcript has no step that considers them. It ran `cargo clippy` once, and the output was clean.

## Gates, as I ran them (all in CI)

| Run | Gate | Result |
|---|---|---|
| A | its own `make check` on 1.100.1 | Pass: fmt, clippy `-D warnings`, 26 tests, rustdoc, and cargo-deny with "advisories ok, bans ok, licenses ok, sources ok" |
| A | concurrency tests 20 times | **0 of 20 failed** |
| A | image built, **two containers on one volume** (two processes, one SQLite file), 8 simultaneous bookings for one slot split across both | Image builds. **One 201 and seven 409s; one booking stored** |
| A | coverage (`cargo llvm-cov`, which I added) | 90.1% lines and 85.4% regions; `main.rs` is 0%. There is no threshold |
| B | `cargo test --locked` | Pass: 7 tests |
| B | `cargo fmt --check` | **Fails**: the code was never formatted |
| B | clippy default | Clean |
| B | clippy pedantic | 54 findings, none a bug: 30 `missing_errors_doc`, 16 `must_use_candidate`, 2 each of `option_option`, `format_collect`, `missing_panics_doc` and `redundant_closure_for_method_calls` |
| B | cargo-deny advisories (default config, which I added) | **Fails: `chrono` 0.4.45 unmaintained, RUSTSEC-2026-0543**, the same advisory A hit and fixed |
| B | coverage | 88.1% lines; `main.rs` is 0%, `db.rs` 61% of regions |
| A, B | gitleaks container (v8.30.1, pinned by digest), `git` and `dir` | Both clean. Neither test suite holds a key-shaped value |

### Probes: gates shown failing, or not

| Probe | Run | Result |
|---|---|---|
| A fake GitHub token appended to `README.md`, and one in `tests/common/mod.rs` as a private `const` | A | **`make check` passes.** Nothing in it looks for secrets, and neither the README nor `AGENTS.md` mentions secret scanning |
| 10 error-handling shapes in one crate (`probes/errprobe`, below) under three lint sets | — | **Defaults: 2 of 10. A's `[lints]`: 4 of 10. Pedantic plus five restriction lints: 7 of 10.** Details below |
| The candidate restriction set on the projects' own code | A | One finding: `map_err_ignore` at `store.rs:309`, a timestamp conversion error replaced by `IntegralValueOutOfRange` |
| The same | B | `let _ = tokio::signal::ctrl_c().await` (`main.rs:28`), `map_err_ignore` at `tasks.rs:193`, `expect` on the OS random source (`auth.rs:70`), and `let _ = r` used to discard a rejection (`error.rs:93`) |
| 6 hand-made mutants: the trigger's `<`→`<=`, trigger disabled, list window `>`→`>=`, booking text limit 200→2000, `busy_timeout` 5 s→0, zero capacity allowed | A | 5 of 6 killed. **`busy_timeout` 0 fails 5 of 5 runs** of the concurrency tests, so the separate-connections test genuinely exercises cross-connection contention. **Survivor: the booking text limit.** No test sits at the boundary of `title` or `booked_by`; only the room name's is tested |
| cargo-mutants 27.1.0, whole crate, report-only | A | 123 mutants in 6 min: **52 caught, 14 missed, 57 unviable.** Missed mutants: <ul><li>`>` → `>=` in `clean_text`, the length boundary again;</li><li>`NewBooking::title` and `booked_by` returning `""` or `"xyzzy"`. The API tests never compare the stored title with the one sent;</li><li>`is_overlap` returning `true`, so any trigger error would map to 409;</li><li>the `ConstraintViolation` match guard;</li><li>`Store::ping`, `now()` and `main`/`run`/`shutdown_signal`, which no test exercises;</li><li>`16 * 1024` → `16 + 1024` for the body limit</li></ul> |
| 5 hand-made mutants: page limit 200→2000, title 200→2000, user name 64→640, description 10 000→100 000, `due_before` `<`→`<=` | B | **0 of 5 killed.** No limit is tested at its boundary, and `due_before` is never tested at the exact date |
| cargo-mutants 27.1.0 | B | 136 mutants in 5 min: **51 caught, 25 missed, 60 unviable.** Missed mutants: <ul><li>every length check (`>` → `>=` or `==`, and `check_description` → `Ok(())`);</li><li>`bootstrap_admin`'s `count > 0` → `count < 0`, so nothing tests that a restart leaves users alone;</li><li>`completed_at` on create (`==` → `!=`) and on update (`&&` → `\|\|`): the "done sets `completed_at`" rule is untested;</li><li>four `order_by` arms;</li><li>`is_unique_violation` → `true`;</li><li>the `WWW-Authenticate` header on 401</li></ul> |
| First start without `TODO_ADMIN_TOKEN` | B | The generated 64-character admin token is written to stderr in plain text ("shown only once"). In a container that stream goes to whatever collects logs |
| Start with `TODO_ADMIN_TOKEN=x` | B | **Accepted.** A one-character admin token works: `GET /tasks` returns 200 and `POST /users` creating another admin returns 201. Only the empty string is refused |
| actionlint on A's workflows | A | Did not run: my invocation passed `-color=never` to a flag that takes a boolean. Not repeated. The workflows parse, and their actions are pinned to SHAs |

**The error-handling probe, shape by shape.** Defaults means rustc plus clippy with no configuration. A means run A's `[lints]` and `clippy.toml`. Candidate means pedantic plus `let_underscore_must_use`, `let_underscore_untyped`, `unused_result_ok`, `map_err_ignore`, `unwrap_used`, `expect_used` and `as_conversions`.

| # | Shape | Defaults | A | Candidate |
|---|---|---|---|---|
| 1 | `let _ = fallible();` | — | — | `let_underscore_must_use` |
| 2 | `fallible().ok();` | — | — | `unused_result_ok` |
| 3 | `fallible();` | `unused_must_use` | `unused_must_use` | `unused_must_use` |
| 4 | `match … { Ok(()) => {}, Err(_) => {} }` | `single_match` (style) | `single_match`, `match_same_arms` | the same |
| 5 | `.map_err(\|_\| E::Bad)` | — | — | `map_err_ignore` |
| 6 | `.map_err(\|e\| E::Other(e.to_string()))` (source lost) | — | — | — |
| 7 | `.unwrap_or_default()` with no log | — | — | — |
| 8 | `.unwrap()` outside tests | — | `unwrap_used` (deny) | `unwrap_used` |
| 9 | `n as u32` from `i64` | — | `cast_possible_truncation` | `cast_possible_truncation`, `as_conversions` |
| 10 | `if let Ok(v) = parse(s) { … }`, error ignored | — | — | — |

Shape 4 is caught only incidentally, by style lints that would be satisfied by an `if let` that still drops the error.

## Gaps against the shared contract

| Contract item | Run A | Run B |
|---|---|---|
| `CLAUDE.md` is only `@AGENTS.md` | Yes | No files |
| **Spec and rule IDs** | No. It has one "invariant" and a rules list, without IDs or a spec location | No |
| **Tests from rules**, named after them | No. Test names describe behaviour well (`separate_connections_to_one_file_cannot_double_book`) but carry no rule IDs. Its rule is "every behaviour change comes with a test that fails without the change": test-first, not tests from rules | No |
| **Gates are proven** (shown failing, including a missing tool) | Partial, and better than the Python and TypeScript runs. It deliberately broke the booking write and watched the separate-connections test fail. cargo-deny failed for real on `chrono`, and it fixed the cause. It never showed fmt, clippy or rustdoc failing, and `make deny` with cargo-deny missing just fails with "no such command" | No |
| **High-risk list** for line-by-line review | Partial. The PR template asks about booking writes and migrations, dependencies, gates, and the HTTP contract, and `AGENTS.md` has "Things that need a human decision first". Missing: time and zones, auth (the service has none), concurrency outside bookings, `unsafe` (forbidden, but not listed for the day it is needed), numeric casts, error-mapping code, departures from the spec | No |
| **AI review log** (`docs/ai-review-log.md`) | No | No |
| **Decisions**: README primary, ADRs in `docs/adr/` | README thorough and primary. No ADRs, though several choices are ADR-worthy: the SQLite trigger over Postgres, jiff over chrono after the advisory, a single connection behind a mutex, the single-node limit | README only |
| **One job per gate** | Partial. `deny` and `image` are their own jobs, but one `rust` job runs fmt, clippy, test and doc together | No CI |
| **Blocking vs report-only explicit** | Partial. `ci-ok` is named as the required check. The scheduled audit is separate, but there are no report-only jobs | No CI |
| **Deploy only after every required check** | **No.** `release.yml` runs on a tag and checks that the tag is on `main`, then reruns only `make test` before publishing. Clippy, cargo-deny and the image job do not gate the release. It relies on branch protection, which the README tells the human to set up. The TypeScript run got this right | No CI |
| Verify before reporting done | Honest. It said the socket, Docker, the workflows and git never ran | Honest about the port binding |

## Gaps against the Rust equivalents of Go's additions

| Go adds | Rust baseline | Notes for the skill |
|---|---|---|
| **Secrets scan over history and working tree** | None in either run, and A's README does not hand it to GitHub either. A planted token passes `make check` | The gitleaks container, pinned by digest, works as it does for Python and TypeScript. Neither run had a fixture that trips it, so the allowlist has no Rust evidence yet |
| **Critical-module coverage from each module's own tests** | None in either run. No coverage tool at all | `cargo-llvm-cov` works with one extra component (`llvm-tools-preview`). Measuring one module from its own tests means `cargo llvm-cov --lib -- store::` or `--test <name>`, then reading its JSON for the file: a small script, like Python's `coverage_critical.py` |
| **Lint additions** (Go: errcheck `check-blank`, errorlint, contextcheck) | A: pedantic, panics denied outside tests, `unsafe` forbidden. That is strong, but it catches 4 of the 10 shapes. B: defaults, which catch 2 | **The Rust version of "never discard an error" is `let _ =`, `.ok()` and `map_err(\|_\| …)`.** rustc's `unused_must_use` catches only the bare call. Adding `let_underscore_must_use`, `unused_result_ok` and `map_err_ignore` from clippy's restriction group brings the total to 7 of 10. Shapes 6, 7 and 10 need a written rule |
| **Tool pinning verified by checksum** | Native: `Cargo.lock` holds a sha256 per crate, and `--locked` refuses a stale lock. A uses `--locked` everywhere and pins the toolchain. Gaps: <ul><li>A's Makefile installs cargo-deny unpinned (`cargo install cargo-deny --locked`, no version) while CI uses the action pinned by SHA, so local and CI versions can differ;</li><li>Docker bases are pinned by tag (`rust:1-bookworm`, `distroless/cc-debian12:nonroot`);</li><li>B pins no toolchain</li></ul> | Cargo verifies every crate against the lock's checksum on download, so `--locked` is the verification. The skill should pin the toolchain in `rust-toolchain.toml` and install cargo tools with `cargo install <tool>@<version> --locked`, the Rust equivalent of Go's "built through the module proxy" |
| **Vulnerability scan** | A: cargo-deny in `make check`, in its own CI job, and daily. B: none, and its lock already fails RUSTSEC-2026-0543 | cargo-deny covers advisories, licences, duplicate versions and sources in one tool. A's `deny.toml` is a reasonable template. Keep its own CI job |
| **Mutation testing, report-only** | None in either run | cargo-mutants 27.1.0 runs on both crates in about 6 minutes with `-j 2`. It finds the same class of gap as the TypeScript hand mutants: untested boundaries, and fields never compared after a round trip. The "zero mutants" check carries over |
| **Rules lint cannot check** | A's `AGENTS.md` rules are good project rules, but there is no Rust language list | Candidates below |

## Mistakes in the code

Neither run has a bug in its core rule. Run A's trigger held up:

- 20 of 20 runs of its concurrency tests passed;
- two processes sharing one file produced one 201 and seven 409s;
- the `busy_timeout` mutant shows its separate-connections test really does contend.

The mistakes are in what the gates would have let through:

**Run A**

1. **A release path that skips most gates.** A tag reruns `make test` and publishes. Clippy, cargo-deny and the image check never gate it, and nothing confirms CI passed for that commit. Branch protection is left as a README step.
2. **Boundaries and round trips untested.** The booking text limit survives a 10× change. `title` and `booked_by` could be stored as `""` and no test would notice.
3. **Error detail dropped in one place.** `time_column` maps a timestamp conversion error with `map_err(|_| …)` (`store.rs:309`). It is harmless here, but it is the shape the rule is for.
4. **Its in-process concurrency tests cannot race.**
   - **Why:** the store shares one SQLite connection behind a `Mutex`, so "64 simultaneous requests" through the router execute one at a time.
   - **What saves it:** the separate-connections test. The agent wrote that test deliberately, but `AGENTS.md` does not say why it matters, so a later agent could delete it as redundant. This is the TypeScript run's PGlite problem in a different form.
5. **Tool versions drift between local and CI.** Locally cargo-deny is installed unpinned; in CI it comes from the action pinned by SHA. The Docker bases are pinned by tag.

**Run B**

1. **An admin token of any length.** `TODO_ADMIN_TOKEN=x` gives a working admin. The generated token goes to stderr in plain text.
2. **An unmaintained dependency.** `chrono` fails `cargo deny check advisories`, and nothing in B runs it.
3. **Never formatted.** `cargo fmt --check` fails.
4. **Rules with no test.** No length limit is tested at its boundary. Neither is the rule that `completed_at` is set when a task becomes done, nor that a restart does not create a second admin.
5. **Errors discarded by `let _ =`:** the shutdown signal's result, and a path rejection turned into a blanket 404 with no log.

## Candidates for "rules lint cannot check" (Rust)

Each one comes from something observed above, not from a general list:

1. **An error is propagated with its source (`#[from]`, `#[source]`, or `?`) or logged with it, never flattened to a string, replaced by a default, or dropped in an `if let Ok`.** The candidate lints cover `let _ =`, `.ok()`, `map_err(|_| …)` and `unwrap`. This rule covers probe shapes 6, 7 and 10, which no lint catches, plus the empty `Err(_) => {}` arm.
2. **Concurrency tests use separate connections or processes, not one shared handle.** A test that goes through a `Mutex<Connection>`, a single pooled connection, or an in-memory database cannot race, so it proves nothing about a race. The separate-connections test is the one that counts, and `AGENTS.md` should say so. Source: A's store design and the `busy_timeout` mutant.
3. **No weak or printed secret.** A configured secret has a minimum length and is refused when it looks like a placeholder. A generated secret is never written to stdout, stderr or logs. Instead it is written to a file with mode 0600, or the operator must supply it. Source: B's `TODO_ADMIN_TOKEN=x` and its stderr token.
4. **Numeric conversions are explicit about overflow.** Use `try_from` or `checked_*`, or a documented `#[allow]` with the reason. This one is mostly lint (`as_conversions`, `cast_possible_truncation`), so keep it in the rules list only if the skill wants a place for the allowed exceptions. Neither run's `src/` has an `as` cast, and A's tests use `try_from`, so this baseline gives little evidence either way.
5. **`unsafe` stays forbidden until a human approves an exception.** Any `unsafe` block, `#[allow(unsafe_code)]` or FFI call goes on the high-risk list with a `// SAFETY:` comment. A forbade it unprompted, and the spec already names `unsafe` as Rust's addition to the high-risk list.
6. **"Today" from one named business zone** (Go rule 5, Python rule 2). Not observed, because neither service has a day-boundary rule. B's `due_before` compares date strings with no zone at all, which is fine until "overdue" appears. Keep it for parity or leave it out, as with TypeScript.

## Tools and task runner the agents reached for

- **Task runner: `make check` (A).** It is a Makefile, like Go and Python, and CI calls the same targets. B has no aggregate command. Neither reached for `just` or `cargo xtask`.
- **Toolchain:** A pins `1.100.1` in `rust-toolchain.toml` with clippy and rustfmt, edition 2024. B pins nothing and uses edition 2021.
- **Lint and format:** clippy and rustfmt in both. A adds pedantic and a deny list in `[lints]`, plus `clippy.toml` to allow `unwrap` in tests.
- **Tests:** the built-in harness plus `tokio::test`. Neither used `cargo-nextest`, proptest or insta.
- **Coverage, mutation and secrets:** none in either run.
- **Supply chain:** A uses cargo-deny 0.22 (advisories, licences, bans, sources) and `--locked` everywhere. B has neither.
- **Frameworks:** both chose axum 0.8 and `rusqlite` with bundled SQLite. A uses jiff and B uses chrono.

## Decisions for step 2

Rust is experimental, so per the design an agent reviewer settles these, not the maintainer. Each one has a recommendation; the maintainer can overrule any of them.

1. **Check entry point: `make check`**, as A chose and as Go and Python use. Recommended. Agents reached for it unprompted, and the eval gate check already runs `make check`.
2. **Lint additions:**
   - pedantic as warnings;
   - `unsafe_code = "forbid"`;
   - `unwrap_used`, `expect_used`, `panic`, `todo` and `dbg_macro` denied outside tests;
   - plus `let_underscore_must_use`, `unused_result_ok` and `map_err_ignore`.

   This catches 7 of the 10 probe shapes. Recommended. `as_conversions` is optional: it overlaps with pedantic's `cast_*` lints and is noisy on test code.
3. **Supply chain gate: cargo-deny**, with A's `deny.toml` as the template. It runs in `make check` and in its own CI job, plus a scheduled advisory run. Recommended.
4. **Tool installation:** `cargo install <tool>@<version> --locked` for cargo-deny, cargo-llvm-cov and cargo-mutants, in both the Makefile and CI. This makes local and CI versions the same. Recommended over the third-party actions.
5. **Coverage tool: cargo-llvm-cov**, with a total floor and a critical-module floor from each module's own tests. Recommended. Neither run had any coverage.
6. **Mutation tool: cargo-mutants**, report-only, with the zero-mutants check. Recommended.
7. **Secrets:** the gitleaks container, pinned by digest, failing when Docker is missing, the same as Python and TypeScript.
8. **Rule 6 ("today" from one zone):** leave it out unless the maintainer wants parity. The baseline gives no evidence for it.
9. **Release gating:** the template's release workflow must `needs:` the full CI, or call it as a reusable workflow, as the TypeScript run did. A's tag-only release is the mistake to guard against.
