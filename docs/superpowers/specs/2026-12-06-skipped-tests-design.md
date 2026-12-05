# Design: skipped tests do not cover a rule

Date: 2026-12-06. Status: approved by the maintainer (2026-12-06).

## Intent

The `rules` gate (design 2026-12-05) passes when every spec rule has a test whose own name carries its ID. A test that is skipped, ignored, disabled or a `todo` placeholder still counts today. `it.todo("AUTH-3: …")` has no body at all and satisfies the gate.

The contract already says such a test does not count, and leaves it to the reviewer, because the gate "cannot see that a test is skipped". The final review of the gate graded this Important: it is the inline "untested" marker the gate design rules out ("no escape hatch"), and every runner has one. This design makes the gate see the markers, in all five skills.

## Evidence so far

- **No observed failure yet.** In the archived runs (`.superpowers/sdd/rule-coverage-2026-12-05.tgz`: the 10 before/after eval projects, and the Rust and Java step-2 runs), no agent covered a rule with a skipped test. Every skip marker found there is contract text (`AGENTS.md`, a PR template). The change guards later work. The predicted case is a rule the agent cannot easily test (the before record's AUTH-3 timing rule), where a placeholder is the cheapest way to turn the gate green.
- **What each runner reports** (checked on 2026-12-06, Rust excepted):

  | Runner | Skipped tests in the listing today |
  |---|---|
  | Vitest `list --json` | Already left out: `it.skip`, `it.todo`, `describe.skip`, `it.concurrent.skip` (run on 5.1.2). `formatCollectedAsJSON` drops skipped tests in 2.1.9 (by mode), and in 3.2.7, 4.1.12 and 5.1.2 (by state); read in each release's `dist`. Quirk on 5.1.2: `skipIf(cond)` and `runIf(cond)` tests are left out too, **whatever the condition**: four tests that all run, one listed |
  | pytest `--collect-only` | Listed. `-m "not skip"` drops `@pytest.mark.skip` (and a class or module `pytestmark`) without running anything. `--setup-plan` evaluates `skipif` conditions, in the listing job's environment |
  | `cargo test -- --list` | Listed. Not run here (no cargo). libtest's `--ignored` filter applies to `--list`, so `--list --ignored` should print only the `#[ignore]` tests |
  | JUnit `discover` | Listed, `@Disabled` like any other test. Dry-run mode (`junit.platform.execution.dryRun.enabled`) reports every test as skipped, disabled or not, so it cannot tell them apart. The annotation is in the compiled class |
  | `go test -list` | Listed. `t.Skip` is a call at run time; nothing in the listing shows it |

## Goals

- A test skipped **unconditionally** by its runner's marker does not cover a rule, in every skill:
  - TypeScript: `it.skip`, `test.skip`, `it.todo`, `describe.skip` (and their `concurrent` forms);
  - Python: `@pytest.mark.skip`, also as a class or module `pytestmark`;
  - Rust: `#[ignore]`, with or without a reason;
  - Java: `@Disabled` (Jupiter), `@Ignore` (JUnit 4 through Vintage) and jqwik's `@Disabled`, on the method, its class or an enclosing class, directly or as a meta-annotation;
  - Go: a `Test` or `Fuzz` function whose first statement is `t.Skip(…)`, `t.Skipf(…)` or `t.SkipNow()` on its own `*testing.T` or `*testing.F` parameter.
- When a rule is uncovered, the gate's output says that skipped and `todo` tests do not count, so an agent that sees the failure knows why its placeholder did not help.
- Each language's check is shown failing on a planted skipped test before it is trusted ("Gates are proven").

## Non-goals

- **Conditional skips.** `@pytest.mark.skipif`, `@EnabledIf…`/`@DisabledOnOs`, `skipIf`/`runIf`, and Go's `if os.Getenv("DATABASE_URL") == "" { t.Skip(…) }` still count. They gate a test on its environment, which is legitimate, and the CI `rules` job has no database: evaluating the conditions there would mark every database-gated test as skipped.
- **Skips inside the body.** `pytest.skip()` in a test body, or a Go `t.Skip` after other statements, runs only at test time. The reviewer still checks these, and the contract says so.
- **Empty or trivial tests.** `def test_book3(): pass` counts. Judging what a test checks stays a non-goal (mutation testing reports it).
- **`xfail`, `it.fails`, `#[should_panic]`.** These tests run.

## Anti-goals

- **A gate that passes because its skip check failed.** A helper that crashes, or a tool that is missing, must fail the gate, not leave every test counted. Same rule as the listing itself.
- **A test that runs, dropped as skipped.** That fails loud (an uncovered rule) rather than falsely green, but it is still wrong. Three known cases, each documented, not worked around (see Decisions): Vitest's `skipIf`/`runIf` quirk; a pytest `skip` marker that a `conftest.py` hook adds by environment; and a Rust test whose module path and name repeat, one `#[ignore]`d, in two test targets.

## Constraints

- POSIX `sh`, BSD and GNU, `set -eu`, messages prefixed with the script name, as in the gate design.
- Shared text only in `shared/`, then `make sync`; `make check` passes after every task.
- Agent-written code runs only in the eval sandbox or GitHub Actions. The committed fixtures, and scratch projects written for the check, may run locally.
- The listing must not need a database or run any test. Loading a test class must not run its static initializers.
- No new third-party dependency in any skill. The helpers use each language's standard library and the classpath the project already has.
- This repository's CI (`check.yml`) runs `make check` on `ubuntu-latest`, which ships Go and a JDK but has no setup step for either.
- Eval runs spend the maintainer's Claude usage: ask before each one.

## Approaches considered

| | Approach | Trade-off | Outcome |
|---|---|---|---|
| A | Close the cheap three (Vitest is already done; Python `-m`; Rust `--ignored`); document Go and Java as reviewer-checked gaps | Little code. Leaves the loophole in two of five skills | Rejected |
| B | All five. Go and Java each get a small helper program in their own language, run from source by the `rules` target | Two helpers to write, test and maintain, and a Go and JDK dependency in this repo's `make check`. No loophole left for an unconditional marker | **Chosen by the maintainer** |
| C | Evaluate skips at run time (pytest `--setup-plan`, running the suite and reading results) | Catches conditional skips too, but in the wrong environment (no database in the `rules` job), and Go and Java would have to run tests | Rejected |

## Decisions

Marked **(maintainer)** where the maintainer decided; the rest are the designer's calls, open to correction.

1. **All five languages (maintainer).** Approach B.
2. **Only unconditional markers.** See Non-goals. One rule in every language, independent of the environment the listing runs in.
3. **TypeScript: no listing change.** Vitest already leaves skipped and `todo` tests out of `vitest list`, and has since at least 2.1.9 (Evidence so far). `typescript.md` says so, names the versions checked, and documents the `skipIf`/`runIf` quirk: a rule's only test must not be wrapped in either, or the rule shows as uncovered. No workaround: the quirk fails loud, and patching around Vitest's listing would mean parsing test files. No version guard either: the JSON has no skip field to check, the behaviour has held for four major versions, and a guard would fail every Dependabot major bump until someone re-checks. The designer's call; the risk left is a future Vitest that lists skipped tests again, which the gate would not notice.
4. **Python: `-m "not skip"`** on the pytest listing (Makefile and docs). `-o addopts=` already clears any project `-m`, so this is the only marker expression in force. `-m` also drops a `skip` marker that a `conftest.py` hook adds at collection, for example when `DATABASE_URL` is unset, so such tests show as uncovered in the CI `rules` job. The designer's call: accept it and document it in `python.md` (a test skipped by environment uses `@pytest.mark.skipif`, which `-m "not skip"` keeps), rather than a third helper. It fails loud, and the skill already treats a missing database as a failure, not a skip.
5. **Rust: subtract the ignored listing.** The `rules` target lists twice, `-- --list --format terse` and `-- --list --format terse --ignored`, each with its status checked, and drops every full line (module path included) of the second from the first before the module paths are stripped. The second run reuses the first's build. The terse listing does not name the test target, so if two targets print the same line (`book3_overlap` at the top of both `tests/http.rs` and `tests/store.rs`) and one is `#[ignore]`d, both are dropped. The designer's call: accept it and document it in `rust.md`; it fails loud, and listing per target would make the recipe much larger for a rare case.
6. **Go: `scripts/skipped-tests.go`.** A stdlib-only program (`go/parser`, `go/ast`), marked `//go:build ignore` so `./...`, `go vet` and golangci-lint leave it alone, run as `go run scripts/skipped-tests.go`. It reads the `go test -list` output on standard input and prints the test names to keep: the `Test`/`Fuzz`/`Example` lines, minus the skipped ones (Goals). It pairs each name with its package through the `ok  <import path>` line that ends each package's block, and finds the package's test files from the module path in `go.mod` and the directory. It replaces the current `grep`. A name it cannot pair, or a test file it cannot parse, is an error.
7. **Java: `scripts/DisabledTests.java`.** A single-file program run from source by the JDK Maven reports (`"$jdk/bin/java" -cp <test classpath> scripts/DisabledTests.java`; Java 11+, the skill uses 25). It reads the `discover --details=flat` lines on standard input and prints them back minus the disabled tests (Goals), before the existing `sed`s. It takes the class from the unique ID's `[class:…]`, `[nested-class:…]` or `[runner:…]` segment and the method from the last segment, loads classes with `Class.forName(name, false, loader)` so no static initializer runs, and matches annotations by type name, so it needs no JUnit or jqwik classes to compile. A class it cannot load is an error.
8. **The hint line.** `rule-coverage.sh` prints one extra line after the uncovered rules, when there is at least one: skipped and `todo` tests are not listed, so they do not count. Wording is the builder's; existing messages stay as they are, so the 36 tests keep matching.
9. **Helper tests in this repo.** `make check` gets `scripts/test-skipped-tests.sh` (Go) and `scripts/test-disabled-tests.sh` (Java). Each builds small fixtures in a temporary directory (for Java, stand-in annotation classes with the real type names, compiled with `javac`), runs the helper, and checks what it keeps. A missing `go`, `java` or `javac` fails the test script; it does not skip. CI needs no new setup step because the runner image has both.
10. **Fixtures in step.** The Go fixtures get `scripts/skipped-tests.go` and the new `rules` recipe; the Python fixtures get `-m "not skip"`. The TypeScript fixtures need no change.
11. **eval-gates report step in step**, for Python (`-m "not skip"`) and Go (the helper from this repository's copy). It is report-only; if running the Go helper against a project outside this module proves awkward, the builder may leave Go's report unfiltered and say so in the step.

## Contract changes

- `shared/blocks/agents-md-sections.md`, **Tests from rules**: replace "it cannot see that a test is skipped, so the reviewer checks that" with: the gate leaves out tests skipped by a marker (named per language in each skill's reference); a skip with a condition still counts, and a skip inside the test body is invisible to the gate, so the reviewer checks those.
- Each skill's reference (`go.md`, `python.md`, `typescript.md`, `rust.md`, `java.md`): the new recipe where it changes, and one bullet on what is left out and what is not.
- Each `SKILL.md`: the file table gains the helper (Go, Java), and the `rules` bullet says skipped tests do not count.

## Rollout and evidence

1. **Before the change:** the archived runs (Evidence so far). No new runs.
2. **Make the change.** For each language, plant an unconditional skip on a rule's only test and see `rules` fail, then a conditional skip and see it pass:
   - Go, Python, TypeScript: in scratch copies of the `booking` fixtures, locally.
   - Java: a scratch Maven project with Jupiter, Vintage and jqwik tests, locally (as for the deferred minors).
   - Rust: in GitHub Actions, on a scratch project pushed to an `eval/**` branch (maintainer OK first), deleted afterwards.
3. **After the change:** the regression evals for Go, Python and TypeScript (`make eval` and `make eval-gates`), because the recipes agents copy change. Ask before each run. Record the results in `docs/superpowers/baselines/2026-12-06-skipped-tests.md`, with one raw listing excerpt per language.

## Left to the builder

- The helpers' internals: how the Go helper finds test files per package (build tags are ignored, as a skipped test absent from the listing is harmless), and how the Java helper resolves an overloaded method (by name and parameter list where practical).
- Keeping each helper's exit status in the Makefile pipelines, as the listings already do.
- The wording of every changed doc line and the hint line, in the repo's plain style.
