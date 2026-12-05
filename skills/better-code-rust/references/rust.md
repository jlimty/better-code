# Rust details for better-code-rust

## Rules for AGENTS.md

Lint cannot check these. Copy them into the project's AGENTS.md.

1. **An error keeps its source, or is logged with it.** Propagate with `?`, wrap with `#[from]` or `#[source]` (thiserror), or log the error itself before choosing a fallback. Never flatten it to a string (`map_err(|e| MyError::Other(e.to_string()))`), replace it with a default (`.unwrap_or_default()`, `.unwrap_or(0)` on a `Result`), or drop it in an `if let Ok(v) = …` with no `else`. An empty `Err(_) => {}` arm is not handling it. The lint additions below catch `let _ =`, `.ok()` and `map_err(|_| …)`; this rule covers the shapes no lint catches.

   ```rust
   #[derive(Debug, thiserror::Error)]
   pub enum StoreError {
       #[error("database error")]
       Database(#[from] rusqlite::Error),   // the source stays attached
   }
   ```

2. **A concurrency rule is enforced by the database, and the tests that prove it use separate connections.** A constraint, a trigger, a unique index or a row lock holds the rule; a "check, then insert" in Rust never does. When many writers target one parent row (one room, one account), lock that row first (`SELECT … FOR UPDATE` in PostgreSQL; a single statement or `BEGIN IMMEDIATE` in SQLite, with `busy_timeout` set) so they queue instead of failing or deadlocking.

   The concurrency tests open their **own connections** (several `Connection::open` on one file, or a pool of size > 1 against the real server). A test that goes through the app's shared handle (`Arc<Mutex<Connection>>`, a pool of one, `:memory:`) runs the "simultaneous" requests one after another and passes with the rule removed. Against a server database, the test panics when `DATABASE_URL` is unset: it never passes on a stand-in.

   One green run proves nothing about a race: the concurrency tests run 20 times in a row as the `test-race` gate, inside `make check` and in CI. Show it failing once with the constraint or lock removed.

3. **No weak, placeholder or printed secret.** A configured secret has a minimum length and is refused at startup when it is empty, short or a documented placeholder. Example config (`.env.example`, README snippets) holds empty values. A secret the service generates is never written to stdout, stderr or a log: write it to a file with mode `0600`, or make the operator supply one.

4. **`unsafe` needs a human.** `unsafe_code` is forbidden crate-wide. A change that needs it (FFI, a performance hack) goes to the human first: it gets an ADR, a `// SAFETY:` comment on every block, and a place on the high-risk list.

5. **Every lint suppression names the lint and gives a reason.** `#[allow(clippy::…, reason = "…")]` or, better, `#[expect(…, reason = "…")]`, which warns when the suppression is no longer needed. Never at crate level for a whole category, and never to make `make lint` pass on new code without a row in `docs/ai-review-log.md`. `allow_attributes_without_reason` rejects a bare `#[allow]`.

## Lint additions

Merge into the project's `Cargo.toml` (a workspace puts them under `[workspace.lints]` and each member says `lints.workspace = true`). `make lint` runs clippy with `-D warnings`, so pedantic warnings fail too.

```toml
[lints.rust]
unsafe_code = "forbid"

[lints.clippy]
pedantic = { level = "warn", priority = -1 }
# Pedantic noise with no bug behind it; allowed for the whole crate.
missing_errors_doc = "allow"
must_use_candidate = "allow"
# Never drop an error silently (AGENTS.md "Errors").
let_underscore_must_use = "deny"   # let _ = fallible();
unused_result_ok = "deny"          # fallible().ok();
map_err_ignore = "deny"            # .map_err(|_| MyError::Bad)
# No panics outside tests.
unwrap_used = "deny"
expect_used = "deny"
panic = "deny"
todo = "deny"
unimplemented = "deny"
dbg_macro = "deny"
# Every suppression says why.
allow_attributes_without_reason = "deny"
```

and `clippy.toml`:

```toml
allow-unwrap-in-tests = true
allow-expect-in-tests = true
allow-panic-in-tests = true
allow-dbg-in-tests = true
```

On a probe of ten ways to lose an error, rustc and clippy's defaults flag 2, and this set flags 7. The other three (an error flattened to a string, a default on error, an ignored `if let Ok`) are rule 1. Show `let_underscore_must_use`, `unused_result_ok` and `map_err_ignore` failing once in a scratch module; none of them is on by default.

## Tool pinning

Cargo checks every downloaded crate against the sha256 in `Cargo.lock`, and `--locked` refuses a lock that would change. That is the verification: every cargo command in the Makefile and CI passes `--locked`.

- **The toolchain** is pinned to an exact version in `rust-toolchain.toml`, which rustup, CI and the Docker build all read. Dependabot's `rust-toolchain` ecosystem proposes bumps.

  ```toml
  [toolchain]
  channel = "1.100.1"
  components = ["clippy", "rustfmt", "llvm-tools-preview"]
  profile = "minimal"
  ```

- **Cargo tools** (cargo-deny, cargo-llvm-cov, cargo-mutants) are installed by `make tools` with an exact version and `--locked`: crates.io checks each crate's checksum, and `--locked` builds the tool from its own published lock. The versions live in the Makefile, and CI calls the same target, so local and CI never differ. Do not install them from a third-party action or a release binary. Dependabot does not see these versions: bump them by hand and say so in the PR.
- **gitleaks** is not a Rust tool: it runs as a container pinned by digest (`templates/gitleaks.Dockerfile` → `tools/gitleaks/Dockerfile`). To read the current digest without Docker:

  ```sh
  tok=$(curl -fsS "https://ghcr.io/token?scope=repository:gitleaks/gitleaks:pull" | jq -r .token)
  curl -fsSI -H "Authorization: Bearer $tok" \
    -H 'Accept: application/vnd.oci.image.index.v1+json' \
    https://ghcr.io/v2/gitleaks/gitleaks/manifests/v8.30.1 | grep -i docker-content-digest
  ```

- **Docker base images** for the service are pinned by digest (`FROM rust:1.100.1-bookworm@sha256:…`), and Dependabot's `docker` ecosystem keeps them current.

## Makefile targets

```make
# Exact versions: crates.io checksums each crate and --locked builds the tool
# from its own published Cargo.lock. Bump by hand (Dependabot cannot see these).
CARGO_DENY_VERSION     := 0.22.3
CARGO_LLVM_COV_VERSION := 0.9.3
CARGO_MUTANTS_VERSION  := 27.1.0

check: fmt-check lint test test-race deny secrets ## Every blocking gate

tools: ## Install the pinned cargo tools (no-op when already installed)
	cargo install --locked cargo-deny@$(CARGO_DENY_VERSION)
	cargo install --locked cargo-llvm-cov@$(CARGO_LLVM_COV_VERSION)
	cargo install --locked cargo-mutants@$(CARGO_MUTANTS_VERSION)

fmt-check:
	cargo fmt --all --check

lint:
	cargo clippy --all-targets --locked -- -D warnings

test: ## All tests with the total floor, then each critical module from its own tests
	cargo llvm-cov --locked --fail-under-lines 85
	sh scripts/coverage-critical.sh

# A race or deadlock that fails one run in five passes a single run.
test-race: ## The concurrency tests 20 times in a row; one failure is a bug
	cargo test --locked --test concurrency --no-run
	@for i in $$(seq 20); do \
		cargo test --locked -q --test concurrency || { echo "test-race: failed on run $$i" >&2; exit 1; }; \
	done

deny: ## Advisories, licences, bans and sources (cargo-deny)
	cargo deny --locked check

# gitleaks as a container pinned by digest. Run from the repository root on
# `.`, so the worktree allowlist sees relative paths. Needs Docker: without it
# the target fails, which is the point (a missing tool is not a pass).
GITLEAKS_IMAGE := $(shell sed -n 's/^FROM //p' tools/gitleaks/Dockerfile)
GITLEAKS = docker run --rm --user "$$(id -u):$$(id -g)" -v "$$PWD:/repo:ro" -w /repo $(GITLEAKS_IMAGE)
secrets: ## gitleaks over git history and the working tree (needs Docker)
	@[ -n "$(GITLEAKS_IMAGE)" ] || { echo "secrets: no FROM line in tools/gitleaks/Dockerfile" >&2; exit 1; }
	$(GITLEAKS) git --redact -v .
	$(GITLEAKS) dir --redact -v --config scripts/gitleaks-worktree.toml .

# Report only, not part of check. See "Mutation testing".
mutation: ## cargo-mutants over the critical modules in .cargo/mutants.toml
	sh scripts/mutation-report.sh
```

If the concurrency tests live in another file, change `--test concurrency` in both lines. `.gitignore` gets `/target`, `mutants.out*/`, `lcov.info` and `.env`; keep the gitleaks worktree allowlist in step.

## Critical-module coverage

`cargo llvm-cov --fail-under-lines` sets the total floor over the whole suite. The critical modules get a higher bar from their own tests only, listed in `scripts/coverage-critical.txt`:

```text
# path                    min  tests that exercise this module's rules (cargo test selection)
src/booking/overlap.rs    100  --lib -- booking::overlap::
src/booking/store.rs       95  --test booking_rules --test concurrency
```

`scripts/coverage-critical.sh` (from `templates/coverage-critical.sh`) runs `cargo llvm-cov` once per line with only that selection and reads the line coverage of that one file. It fails when those tests fail, when the path matches no measured file, or when coverage is below `min`. It needs `jq`. List the tests that exercise that module's rules, not every test that happens to reach it, and keep each critical rule in a small module of its own: a module that mixes rooms and bookings can only be measured by both sets of tests.

## Mutation testing

Run cargo-mutants as a report on the critical modules that hold logic (comparisons, arithmetic, boundaries). List them in `.cargo/mutants.toml`; a module with nothing to mutate (only storage calls) stays off the list, with the reason in a comment.

```toml
# .cargo/mutants.toml
examine_globs = ["src/booking/overlap.rs", "src/booking/store.rs"]
```

`scripts/mutation-report.sh` (from `templates/mutation-report.sh`) runs it and reads `mutants.out/outcomes.json`. A run whose baseline tests fail, or that tests zero mutants, is a failure, not a score; a run with missed mutants is a valid report that lists them. cargo-mutants runs one job by default; keep it at one when the tests share a database file or server, or parallel jobs break each other's tests and those mutants count as caught. A "missed" mutant means a change to the code left every test green: add the test that catches it, or record it as equivalent (no behaviour change) in the AI review log. Record the first score in the log as a baseline.
