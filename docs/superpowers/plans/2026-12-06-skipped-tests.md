# Skipped Tests Do Not Cover a Rule: Implementation Plan

> **For agentic workers:** REQUIRED SUB-SKILL: Use superpowers:subagent-driven-development (recommended) or superpowers:executing-plans to implement this plan task-by-task. Steps use checkbox (`- [ ]`) syntax for tracking.

**Goal:** A test that its runner skips unconditionally stops covering a spec rule in the `rules` gate of all five skills.

**Architecture:** Each skill's `rules` listing leaves skipped tests out before the names reach the shared `rule-coverage.sh`. TypeScript needs nothing (Vitest already omits them), Python adds `-m "not skip"`, Rust subtracts the `--ignored` listing, and Go and Java each get a small helper program in their own language that filters the listing. The shared script gains one hint line, and the shared contract row stops saying the gate cannot see skips.

**Tech Stack:** POSIX sh and awk, Make, Go standard library (`go/parser`, `go/ast`), Java 17+ single-file source launch with reflection, pytest marker expressions, libtest `--list --ignored`.

**Spec:** `docs/superpowers/specs/2026-12-06-skipped-tests-design.md` (builds on `docs/superpowers/specs/2026-12-05-rule-coverage-gate-design.md`). Read both.

## Global Constraints

- Work on branch `skipped-tests`. The first commit adds the spec and this plan.
- POSIX `sh`, BSD and GNU, `set -eu`, messages prefixed with the script name, as in the gate design.
- Shared text only in `shared/`, then `make sync`; `make check` passes after every task.
- Agent-written code runs only in the eval sandbox or GitHub Actions. The committed fixtures, and scratch projects written for the check, may run locally.
- The listing must not need a database or run any test. Loading a test class must not run its static initializers.
- No new third-party dependency in any skill. The helpers use each language's standard library and the classpath the project already has.
- This repository's CI (`check.yml`) runs `make check` on `ubuntu-latest`, which ships Go and a JDK but has no setup step for either.
- Eval runs spend the maintainer's Claude usage: ask before each one.
- Only unconditional markers drop a test. `skipif`, `@EnabledIf…`/`@DisabledOnOs`, `skipIf`/`runIf` and a Go `t.Skip` under an `if` still count.
- A helper that fails, or a missing tool, fails the gate (`rules: … failed`), never passes it. Never pipe a helper's output on where its exit status is lost.
- Every commit ends with `Co-Authored-By: Claude Opus 5.5 <noreply@anthropic.com>`.

## Review Focus

1. **Two Go packages with the same test name, one skipped.** Only the skipped one is dropped (pairing by package). Test: `same_name_two_packages` in Task 2.
2. **A Java test class whose static initializer throws** (it would connect to a database). The helper must not run it, and keeps its tests. Test: `static_init_not_run` in Task 4.
3. **A helper that cannot do its job** (a Go package outside the module, a Go test file that does not parse, an unloadable Java class, names after the last `ok` line). It exits 1 with a message, and the `rules` target reports `rules: … failed`. Tests: `package_outside_module`, `unparsable_test_file`, `unpaired_names` (Task 2), `unloadable_class` (Task 4).
4. **`@Disabled` on an enclosing class of a `@Nested` class, and on a superclass's inherited test method** (`[method:com.x.BaseTest#name()]`). Both drop the test. Tests: `nested_in_disabled_outer`, `inherited_disabled_method` in Task 4.
5. **Skip markers that are not on the test itself**: a pytest `pytestmark` on the class or module, a Vitest `describe.skip`. Both drop the test. Planted in the proofs of Tasks 6 and 8.

---

### Task 1: Shared hint line and contract row

**Files:**
- Modify: `shared/templates/rule-coverage.sh` (the `END` block)
- Modify: `shared/blocks/agents-md-sections.md` (the **Tests from rules** row)
- Test: `scripts/test-rule-coverage.sh`
- Then: `make sync`, and copy `shared/templates/rule-coverage.sh` over `skills/*/evals/fixtures/*/scripts/rule-coverage.sh`

**Interfaces:**
- Produces: the stderr line `rule-coverage: a skipped, ignored, disabled or todo test is not listed, so it covers no rule`, printed once after the uncovered-rule lines, only when at least one rule is uncovered.

- [ ] **Step 1: Write the failing tests** at the end of `scripts/test-rule-coverage.sh`, in the file's `run`/`expect` style:
  - `hint_when_uncovered`: spec `- **BOOK-1** a\n- **BOOK-2** b\n`, names `book1\n`; expect exit 1, stdout `rule-coverage: 2 rules, 1 covered`, stderr containing both `BOOK-2 has no test named after it` and `is not listed, so it covers no rule`.
  - `no_hint_when_covered`: spec `- **BOOK-1** a\n`, names `book1\n`; expect exit 0 and stderr not containing `covers no rule` (add an `expect_no_err NAME SUBSTRING` helper beside `expect`).
  - `no_hint_for_orphan_only`: spec `- **BOOK-1** a\n`, names `book1\nbook2\n`; expect exit 1 and stderr not containing `covers no rule`.
- [ ] **Step 2: Run** `sh scripts/test-rule-coverage.sh`. Expected: `FAIL hint_when_uncovered`, `3 failed` or fewer (the two "no hint" cases may already pass).
- [ ] **Step 3: Implement.** In the `END` block, set a flag in the uncovered branch, and after the rule loop, before the orphans, call `err(...)` with the line above when the flag is set. Add one comment line to the script's header: test names come from the runner's listing, which leaves skipped tests out.
- [ ] **Step 4: Change the contract row.** In `shared/blocks/agents-md-sections.md`, replace `; it cannot see that a test is skipped, so the reviewer checks that.` with:
  `, and leaves out a test its runner skips unconditionally (\`it.skip\`, \`it.todo\`, \`@pytest.mark.skip\`, \`#[ignore]\`, \`@Disabled\`, a Go test whose first statement is \`t.Skip\`). A skip with a condition still counts, and the gate cannot see a skip inside a test body, so the reviewer checks those.`
- [ ] **Step 5: Sync and copy.** `make sync`, then copy the shared script over the six fixture copies.
- [ ] **Step 6: Run** `make check`. Expected: `all passed` and exit 0.
- [ ] **Step 7: Commit** `shared/`, `scripts/test-rule-coverage.sh`, `skills/` (synced copies and fixtures): "rule-coverage: say that skipped tests cover no rule".

### Task 2: Go helper `skipped-tests.go`

**Files:**
- Create: `skills/better-code-go/templates/skipped-tests.go`
- Create: `scripts/test-skipped-tests.sh`
- Modify: `Makefile` (`check` runs `sh scripts/test-skipped-tests.sh` after `test-rule-coverage.sh`; update the header comment)

**Interfaces:**
- Produces: `go run scripts/skipped-tests.go`, run in the module root (it reads `./go.mod`). Stdin: `go test -list '.*' ./...` output. Stdout: the kept test names, one per line, in listing order. Exit 1 with `skipped-tests: <reason>` on stderr for any error below.
- Behaviour:
  - A name line matches `^(Test|Fuzz|Example)\w*$`. Names are buffered until a line `^ok\s+(\S+)\s`, which gives their package's import path. `?   <pkg> [no test files]` lines and any other line are ignored, as the old `grep` did.
  - The package directory is `.` plus the import path with the `go.mod` module path removed. A path that is neither the module path nor under `<module path>/` is an error. So are names left after the last `ok` line, a missing `go.mod` or `module` line, and a `*_test.go` file that does not parse.
  - A function is skipped when it is a top-level `func` without receiver, named `Test…` or `Fuzz…`, with one parameter of type `*<testing import name>.T` or `.F`, whose first body statement is an expression statement calling `<that parameter>.Skip(…)`, `.Skipf(…)` or `.SkipNow()`. Every `*_test.go` file in the directory is parsed, build tags ignored.
  - The file starts with `//go:build ignore` and a comment saying how to run it and what it drops; standard library only.

- [ ] **Step 1: Write `scripts/test-skipped-tests.sh`** in the style of `test-rule-coverage.sh` (`pass`/`fail`, temp dir, exit 1 on any failure; `go` missing is a failure: `test-skipped-tests: go not found`). Fixture module `example.com/m` (`go.mod`: `go 1.21`), packages `a` and `b`. Each case runs `go test -list '.*' ./...` in the module and pipes it into `go run "$HELPER"` (the template path), comparing stdout with an expected list. Cases:
  - `drops_unconditional`: in `a`, `TestA_BOOK1_Plain` (kept), `TestA_BOOK2_Skip` (`t.Skip("later")`), `TestA_BOOK3_Skipf` (`t.Skipf("%s", "x")`), `TestA_BOOK4_SkipNow`, `FuzzA_BOOK5` with `f.Skip()` first, `ExampleA` (kept, with an `// Output:` comment); expected `TestA_BOOK1_Plain`, `ExampleA`.
  - `keeps_conditional`: `if os.Getenv("NOPE") == "" { t.Skip("needs NOPE") }` first: kept.
  - `keeps_later_skip`: `x := 1; _ = x; t.Skip()`: kept.
  - `other_param_name`: `func TestA_BOOK6(tt *testing.T) { tt.Skip() }`: dropped.
  - `other_receiver_not_param`: `var other testing.TB` at package level and `other.Skip()` first: kept (it is not the parameter; give it a nil-safe body that is never run, since listing runs nothing).
  - `renamed_testing_import`: `import tst "testing"`, `func TestA_BOOK7(t *tst.T) { t.Skip() }`: dropped.
  - `external_test_package`: a `package a_test` file with a skipped test: dropped; listed in `a`'s block.
  - `same_name_two_packages`: `TestShared_BOOK8` skipped in `a`, plain in `b`; expected output keeps exactly one `TestShared_BOOK8`.
  - `package_outside_module`: stdin `TestX\nok  \tother.com/x\t0.1s\n` (no `go test`): exit 1, stderr contains `skipped-tests:`.
  - `unpaired_names`: stdin `TestX\n`: exit 1.
  - `unparsable_test_file`: a fixture `a/bad_test.go` holding `func (`; stdin `TestX\nok  \texample.com/m/a\t0.1s\n`: exit 1.
  - `no_go_mod`: run in an empty directory: exit 1.
- [ ] **Step 2: Run** `sh scripts/test-skipped-tests.sh`. Expected: every case FAILs (the helper does not exist yet).
- [ ] **Step 3: Implement `skipped-tests.go`** per the behaviour above (`func main()`, errors through one `fail(format string, args ...any)` that prints `skipped-tests: …` and exits 1).
- [ ] **Step 4: Run** the script. Expected: `all passed`.
- [ ] **Step 5: Wire into `make check`** and run `make check`. Expected: exit 0. Run `go vet` on a copy of the helper (`go vet` with the file path) and `gofmt -l` on it: both clean.
- [ ] **Step 6: Commit** the helper, test script and Makefile: "Go: skipped-tests helper for the rules gate".

### Task 3: Go wiring, fixtures and proof

**Files:**
- Modify: `skills/better-code-go/references/go.md` (the `rules` recipe and its "Why each detail" bullets)
- Modify: `skills/better-code-go/SKILL.md` (the `rules` gate bullet, the file table, the "Verify before reporting done" `rules` row)
- Modify: `skills/better-code-go/evals/fixtures/{booking,ci-service}/Makefile`
- Create: `skills/better-code-go/evals/fixtures/{booking,ci-service}/scripts/skipped-tests.go` (copies of the template)
- Modify: `.github/workflows/eval-gates.yml` (the Go branch of "Rule coverage (report-only)")

**Interfaces:**
- Consumes: `go run scripts/skipped-tests.go` (Task 2).

- [ ] **Step 1: Change the recipe** in `go.md` and both fixture Makefiles to:
  ```make
  rules:
  	@out=$$(go test -list '.*' $(GO_TEST_TAGS) ./...) || { printf '%s\n' "$$out" >&2; echo "rules: go test -list failed" >&2; exit 1; }; \
  	names=$$(printf '%s\n' "$$out" | go run scripts/skipped-tests.go) || { echo "rules: skipped-tests failed" >&2; exit 1; }; \
  	printf '%s\n' "$$names" | sh scripts/rule-coverage.sh docs/spec.md
  ```
  and the comment above it: the helper keeps the test names and drops tests whose first statement is `t.Skip`.
- [ ] **Step 2: Docs.** In `go.md`: replace the `grep` bullet with one on the helper (what it drops, that a `t.Skip` under a condition or after other statements still counts, that it runs from the module root and is `//go:build ignore` so `./...` and the linters skip it). In `SKILL.md`: the gate bullet adds "Use … and `templates/skipped-tests.go`"; the file table gets `| scripts/skipped-tests.go | templates/skipped-tests.go |`; the verify row adds "then make a rule's only test start with `t.Skip(…)`" to the list that must fail `rules`.
- [ ] **Step 3: Copy the helper** into both fixtures' `scripts/`, and add a case `fixture_copies_match` to `scripts/test-skipped-tests.sh`: both `skills/better-code-go/evals/fixtures/{booking,ci-service}/scripts/skipped-tests.go` exist and are byte-identical to the template (`cmp`). Run `make check`. Expected: exit 0.
- [ ] **Step 4: Fixture gates.** `make rules` in both fixtures. Expected: `rule-coverage: 2 rules, 2 covered` (booking) and `3 rules, 3 covered` (ci-service), exit 0.
- [ ] **Step 5: Proof, in a scratch copy of the booking fixture** (`git ls-files | tar` into the scratchpad):
  - add `t.Skip("later")` as the first statement of `TestCreate_BOOK1_RejectsEndBeforeStart`, run `make rules`: exit 1, stderr `BOOK-1 has no test named after it` and the hint line. Note: `TestRoutes_BOOK1_EndBeforeStartIs400` also covers BOOK-1; skip it too, then confirm the failure;
  - change both to `if os.Getenv("NOPE") != "" { t.Skip() }`: exit 0;
  - replace `skipped-tests.go` with a file that does not compile: exit 1, `rules: skipped-tests failed`.
- [ ] **Step 6: eval-gates.** In the Go branch of the names `case`, replace the `grep` with `go run "$GITHUB_WORKSPACE/skills/better-code-go/templates/skipped-tests.go" < "$list" > "$names" || echo "skipped-tests failed"` (report-only, so it reports and goes on). Check the YAML parses and the step's script passes `sh -n`.
- [ ] **Step 7: Commit**: "Go: rules gate leaves out skipped tests".

### Task 4: Java helper `DisabledTests.java`

**Files:**
- Create: `skills/better-code-java/templates/DisabledTests.java`
- Create: `scripts/test-disabled-tests.sh`
- Modify: `Makefile` (`check` runs it after `test-skipped-tests.sh`)

**Interfaces:**
- Produces: `"$jdk/bin/java" -cp <test classpath> scripts/DisabledTests.java < discover-output`. Stdout: every input line, in order, except test lines whose test is disabled. Exit 1 with `disabled-tests: <reason>` on stderr when a class cannot be loaded.
- Behaviour:
  - A test line ends in ` ([engine:…]/…)` with a last segment of type `method`, `test-template`, `test-factory`, `test` or `property`. Other lines pass through unchanged.
  - The test class: `[class:X]` or `[runner:X]` gives `X`; each later `[nested-class:Y]` appends `$Y`. The method: the last segment's value up to `(`, without any `%5B…` suffix; a `Owner#name` value means the method is declared in `Owner` (look it up there).
  - Classes load with `Class.forName(name, false, DisabledTests.class.getClassLoader())`. `ClassNotFoundException` or `LinkageError` is the exit-1 error, naming the class.
  - Disabled means a disabling annotation, directly or as a meta-annotation (transitively, each annotation type visited once), on: the test class or any enclosing class (`getAnnotations()`, so `@Inherited` ones count), or any method with that name declared in the lookup class or its superclasses (any overload disabled drops the test: that fails loud, never falsely green).
  - Disabling annotation type names, matched by name so nothing needs JUnit to compile: `org.junit.jupiter.api.Disabled`, `org.junit.Ignore`, `net.jqwik.api.Disabled`.
  - Compiles on Java 17 (the repo CI's JDK); header comment on how to run it.

- [ ] **Step 1: Write `scripts/test-disabled-tests.sh`** (same style). JDK: `$JAVA_HOME/bin` if set, else the runtime `mvn -v` reports if `mvn` exists, else `java`/`javac` on `PATH`; fail with `test-disabled-tests: no JDK found` if `javac -version` does not run. Compile into a temp dir: stand-in annotations (`org.junit.jupiter.api.Disabled`, `org.junit.Ignore`, `net.jqwik.api.Disabled`, `org.junit.jupiter.api.condition.EnabledIfEnvironmentVariable`, all `@Retention(RUNTIME)`) and test classes in `com.x`. Feed hand-written discover lines (shape: `name() ([engine:junit-jupiter]/[class:com.x.JupiterTest]/[method:name()])`, as in `java.md`) and compare stdout. Cases:
  - `drops_disabled_method`: `book1_plain` kept, `book2_disabled` dropped; container and summary lines kept.
  - `meta_annotation`: `@Later` (itself `@Disabled`) on `book3_meta`: dropped.
  - `disabled_class`: `@Disabled class DisabledClassTest { void book4_x() }`: dropped.
  - `nested_in_disabled_outer`: `@Disabled class OuterTest { @Nested class Inner { void book5_x() } }`, line `…/[class:com.x.OuterTest]/[nested-class:Inner]/[method:book5_x()]`: dropped.
  - `inherited_disabled_method`: `BaseTest` with `@Disabled void book6_x()`, `SubTest extends BaseTest`, line `…/[class:com.x.SubTest]/[method:com.x.BaseTest#book6_x()]`: dropped.
  - `overload_any_disabled`: `book7_over()` plain and `@Disabled book7_over(int)`; line `[test-template:book7_over(int)]` and `[method:book7_over()]`: both dropped.
  - `vintage_ignore`: `@Ignore` on `book8_v` in `VintageTest`, lines `[engine:junit-vintage]/[runner:com.x.VintageTest]/[test:book8_v(com.x.VintageTest)]` and a parameterized `…/[test:%5B0%5D]/[test:book8_v%5B0%5D(com.x.VintageTest)]`: both dropped.
  - `jqwik_disabled`: `net.jqwik.api.Disabled` on `book9_p`, line `[engine:jqwik]/[class:com.x.JqwikTests]/[property:book9_p(int)]`: dropped.
  - `keeps_conditional`: `@EnabledIfEnvironmentVariable` on `book10_c`: kept.
  - `static_init_not_run`: `class BoomTest { static { if (true) throw new IllegalStateException("static init ran"); } void book11_x() {} }`: kept, exit 0.
  - `unloadable_class`: a line naming `com.x.Missing`: exit 1, stderr contains `disabled-tests:` and `com.x.Missing`.
- [ ] **Step 2: Run** `sh scripts/test-disabled-tests.sh`. Expected: every case FAILs.
- [ ] **Step 3: Implement `DisabledTests.java`** per the behaviour above.
- [ ] **Step 4: Run** the script. Expected: `all passed`.
- [ ] **Step 5: Wire into `make check`**; run `make check`. Expected: exit 0.
- [ ] **Step 6: Commit**: "Java: DisabledTests helper for the rules gate".

### Task 5: Java wiring and proof

**Files:**
- Modify: `skills/better-code-java/references/java.md` (the `rules` recipe, its comment and bullets)
- Modify: `skills/better-code-java/SKILL.md` (gate bullet, file table, verify row)

**Interfaces:**
- Consumes: `scripts/DisabledTests.java` (Task 4).

- [ ] **Step 1: Change the recipe.** After the `out=…` capture, add `kept=$$(printf '%s\n' "$$out" | "$$jdk/bin/java" -cp "<the same classpath as discover>" scripts/DisabledTests.java) || { echo "rules: disabled-tests failed" >&2; exit 1; }; \` and feed `"$$kept"` (not `"$$out"`) to the existing `sed`s. Hold the classpath in one make variable used by both commands.
- [ ] **Step 2: Docs.** `java.md`: one bullet on what the helper drops (the three annotations, on method, class or enclosing class, meta-annotations included), what still counts (`@EnabledIf…`, `@DisabledOnOs`, `assumeTrue` in the body), and that it loads classes without running static initializers. `SKILL.md`: gate bullet names `templates/DisabledTests.java`; file table row `| scripts/DisabledTests.java | templates/DisabledTests.java |`; verify row adds "then put `@Disabled` on a rule's only test".
- [ ] **Step 3: Proof on a scratch Maven project** (Jupiter, Vintage and jqwik, as built for the deferred minors: pom with `junit-bom` 6.1.3, `junit-vintage-engine`, `junit` 4.13.2, `jqwik` 1.9.3, the two `maven-dependency-plugin` executions from `java.md`; `MVN := mvn -B -ntp`; the recipe copied from `java.md` with `sed`, not retyped; `scripts/` holding `rule-coverage.sh` and `DisabledTests.java`; a spec with one rule per engine):
  - all plain: exit 0, every rule covered;
  - `@Disabled` on the Jupiter rule's only test: exit 1, that rule uncovered, hint line;
  - `@Ignore` on the Vintage one, then jqwik's `@Disabled` on the jqwik one: each exit 1;
  - `@EnabledIfEnvironmentVariable(named = "NOPE", matches = ".+")` instead: exit 0;
  - a test class with a throwing static initializer: exit 0 (not run).
  Paste the raw `discover` lines and the gate output into the task report.
- [ ] **Step 4: Run** `make check`. Expected: exit 0.
- [ ] **Step 5: Commit**: "Java: rules gate leaves out disabled tests".

### Task 6: Python

**Files:**
- Modify: `skills/better-code-python/references/python.md` (recipe and bullets)
- Modify: `skills/better-code-python/SKILL.md` (gate bullet, verify row)
- Modify: `skills/better-code-python/evals/fixtures/{booking,ci-service}/Makefile`
- Modify: `.github/workflows/eval-gates.yml` (the Python listing command)

- [ ] **Step 1: Recipe.** Add `-m "not skip"` to `uv run pytest --collect-only -q -o addopts=` in `python.md`, both fixture Makefiles and the eval-gates step (there after `-o addopts=`).
- [ ] **Step 2: Docs.** `python.md`, one bullet: `-m "not skip"` drops `@pytest.mark.skip`, also as a class or module `pytestmark`; `@pytest.mark.skipif` and `xfail` still count, and `pytest.skip()` in a body is invisible to the gate. Second bullet: a `conftest.py` hook that adds `skip` by environment (for example when `DATABASE_URL` is unset) makes those tests uncovered in the CI `rules` job, which has no database; skip by environment with `@pytest.mark.skipif` instead. `SKILL.md`: the gate bullet adds "A test marked `@pytest.mark.skip` does not count."; the verify row adds "then mark a rule's only test `@pytest.mark.skip`".
- [ ] **Step 3: Fixture gates.** `make rules` in both fixtures. Expected: `11 rules, 11 covered`, exit 0 each.
- [ ] **Step 4: Proof, in a scratch copy of the booking fixture:** pick a rule with one test (find it in the listing), then:
  - `@pytest.mark.skip(reason="later")` on it: exit 1, that rule uncovered, hint line;
  - the same as a class `pytestmark` (if the test is in a class) or a module `pytestmark`: exit 1;
  - `@pytest.mark.skipif(False, reason="x")` instead: exit 0.
- [ ] **Step 5: Run** `make check`. Expected: exit 0.
- [ ] **Step 6: Commit**: "Python: rules gate leaves out skipped tests".

### Task 7: Rust

**Files:**
- Modify: `skills/better-code-rust/references/rust.md` (recipe and bullets)
- Modify: `skills/better-code-rust/SKILL.md` (gate bullet, verify row)

- [ ] **Step 1: Recipe** in `rust.md`:
  ```make
  RUST_LIST := cargo test --locked --workspace --all-targets -- --list --format terse
  rules: ## …
  	@out=$$($(RUST_LIST)) || { printf '%s\n' "$$out" >&2; echo "rules: cargo test listing failed" >&2; exit 1; }; \
  	ign=$$($(RUST_LIST) --ignored) || { printf '%s\n' "$$ign" >&2; echo "rules: cargo test listing (--ignored) failed" >&2; exit 1; }; \
  	printf '%s\n' "$$out" | IGNORED="$$ign" awk 'BEGIN { n = split(ENVIRON["IGNORED"], a, "\n"); for (i = 1; i <= n; i++) skip[a[i]] = 1 } !($$0 in skip)' \
  		| sed -n -e 's/: test$$//p' | sed -e 's/.*:://' | sh scripts/rule-coverage.sh docs/spec.md
  ```
- [ ] **Step 2: Local check with a stub `cargo`.** In the scratchpad: a `cargo` script on `PATH` that prints a canned listing (`tests::book1_a: test`, `tests::book2_b: test`, `book2_c: benchmark`) and, when its arguments include `--ignored`, only `tests::book2_b: test`; a spec with BOOK-1 and BOOK-2; the recipe extracted from `rust.md` with `sed`. Expected: exit 1, `BOOK-2 has no test named after it`. Then make the stub exit 101 on `--ignored`: exit 1, `rules: cargo test listing (--ignored) failed`. Then an empty ignored listing: exit 0.
- [ ] **Step 3: Docs.** `rust.md` bullets: the second listing and what it drops (`#[ignore]`, with or without a reason); a `#[should_panic]` test still counts; the duplicate-line case (two targets printing the same path and name, one ignored, drop both: give each target's rule test a distinct name). `SKILL.md`: the gate bullet adds "An `#[ignore]`d test does not count."; the verify row adds "then `#[ignore]` a rule's only test".
- [ ] **Step 4: Run** `make check`. Expected: exit 0.
- [ ] **Step 5: Commit**: "Rust: rules gate leaves out ignored tests".

### Task 8: TypeScript

**Files:**
- Modify: `skills/better-code-typescript/references/typescript.md` (bullets)
- Modify: `skills/better-code-typescript/SKILL.md` (verify row)

- [ ] **Step 1: Docs.** `typescript.md`, one bullet: `vitest list` already leaves out `it.skip`, `it.todo`, `describe.skip` and their `concurrent` forms, so they cover no rule (checked in Vitest 2.1.9, 3.2.7, 4.1.12 and 5.1.2; after a major Vitest bump, plant an `it.skip` on a rule's only test and see `rules` fail). And: `skipIf` and `runIf` tests are left out whatever their condition (Vitest 5.1.2), so a rule's only test must not use either. `SKILL.md`: the gate bullet adds "`vitest list` leaves out `it.skip` and `it.todo` tests, so they do not count."; the verify row adds "then make a rule's only test `it.skip` or `it.todo`".
- [ ] **Step 2: Proof, in a scratch copy of the booking fixture** (`npm ci --ignore-scripts` in the scratch copy, never in the fixture: `make check` reads every `.md` under `skills/`, including `node_modules`):
  - `it.skip` on a rule's only test: `npm run rules` exit 1, hint line;
  - `it.todo("<same title>")`: exit 1;
  - the test inside `describe.skip`: exit 1;
  - plain again: exit 0.
- [ ] **Step 3: Run** `make check`. Expected: exit 0.
- [ ] **Step 4: Commit**: "TypeScript: document that skipped tests cover no rule".

### Task 9: Rust proof in GitHub Actions

Ask the maintainer before pushing. Nothing here runs locally.

- [ ] **Step 1: Scratch crate** in the scratchpad: a library crate with `rust-toolchain.toml` (stable), `#[cfg(test)] mod tests` holding `book1_plain`, `book2_ignored` (`#[ignore]`), `book3_reason` (`#[ignore = "later"]`), and `tests/it.rs` holding `book4_integration`; `docs/spec.md` with BOOK-1, BOOK-4; `scripts/rule-coverage.sh`; the `rules` target copied from `rust.md` with `sed`; a workflow running `make rules` on push to `eval/**`.
- [ ] **Step 2: Push** to `eval/skipped-tests-rust` in this repository (after the maintainer's OK). Expected: green, `2 rules, 2 covered`. Then add BOOK-2 to the spec and push: red, `BOOK-2 has no test named after it`. Paste both raw listings (`--list` and `--list --ignored`) from the log into the task report.
- [ ] **Step 3: Delete** the branch (`git push origin --delete eval/skipped-tests-rust`).

### Task 10: Regression evals and the record

Ask the maintainer before each eval run.

- [ ] **Step 1:** For Go, Python and TypeScript: `make eval EVAL_SKILL=skills/better-code-<lang> EVAL_RESULT=<file>`, then `make eval-gates RESULT=<file>`. Drop runs that ended on an API error first. Run them one language at a time (three at once hit the 5-hour limit last time).
- [ ] **Step 2: Write** `docs/superpowers/baselines/2026-12-06-skipped-tests.md`: before (the archived runs: no skip marker covered a rule), the per-language proofs from Tasks 3 to 9 with one raw listing excerpt each, the eval and gate results, and anything that failed for reasons this change did not cause.
- [ ] **Step 3: Run** `make check`; commit the record: "Skipped tests: measurement after the change".
