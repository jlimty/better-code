# Skipped tests: measurement after the change (2026-12-06)

Task 10 of the [skipped-tests plan](../plans/2026-12-06-skipped-tests.md), for the [design](../specs/2026-12-06-skipped-tests-design.md): the `rules` gate now leaves out a test its runner skips unconditionally, in all five skills.

## Before

The archived runs of the rule-coverage work (`.superpowers/sdd/rule-coverage-2026-12-05.tgz`: the 10 before and after eval projects, plus the Rust and Java step-2 runs) have no skipped test covering a rule. Every skip marker found there is contract text. This change guards later work; there was no observed failure to fix.

## Proofs, per language

Each proof plants an unconditional skip on a rule's only tests and expects `rules` to fail with the new hint line, then a conditional skip and expects it to pass.

| Language | Where | Unconditional skip | Conditional skip | Helper or listing broken |
|---|---|---|---|---|
| Go | scratch copy of the `booking` fixture | `t.Skip`, `t.Skipf` first in both BOOK-1 tests: fails | `if testing.Short() { t.Skip(…) }`: passes; `t.SkipNow()` in only one of the two: passes | helper that does not compile: `rules: skipped-tests failed` |
| Python | scratch copy of the `booking` fixture | `@pytest.mark.skip`, module `pytestmark`: fails | `skipif(False)`: passes | (listing status already checked) |
| TypeScript | scratch copy of the `booking` fixture | `it.skip`, `it.todo`, `describe.skip`: fail | `skipIf`/`runIf` are left out whatever the condition (Vitest quirk, documented) | (listing status already checked) |
| Rust | GitHub Actions, scratch crate ([run 47585351523](https://github.com/jlimty/better-code/actions/runs/47585351523)) | `#[ignore]`, `#[ignore = "later"]`: dropped; a rule covered only by one fails | n/a | (each listing's status checked) |
| Java | scratch Maven project (Jupiter, Vintage, jqwik) | `@Disabled` on method, class or through a meta-annotation; Vintage `@Ignore`, also inside a `Suite`; jqwik `@Disabled`, also on a class holding a `@Group`: each fails | `@EnabledIfEnvironmentVariable`: passes; a class whose static initializer throws: passes (not run) | helper that does not compile: `rules: disabled-tests failed` |

One raw listing excerpt per language:

- **Go**, `t.Skip("later")` first in `TestCreate_BOOK1_RejectsEndBeforeStart`. `go test -list` still lists it; `scripts/skipped-tests.go` drops it:
  ```
  -- go test -list:                          -- after skipped-tests.go:
  TestRoutes_BOOK1_EndBeforeStartIs400       TestRoutes_BOOK1_EndBeforeStartIs400
  TestRoutes_CreatesAndListsBooking          TestRoutes_CreatesAndListsBooking
  TestRoutes_InvalidJSONIs400                TestRoutes_InvalidJSONIs400
  TestCreate_BOOK1_RejectsEndBeforeStart     TestCreate_BOOK2_RejectsUnknownRoom
  TestCreate_BOOK2_RejectsUnknownRoom        TestCreate_BOOK2_ListsBookingsPerRoom
  TestCreate_BOOK2_ListsBookingsPerRoom
  ```
- **Python**, `@pytest.mark.skip` on one BOOK-5 test and `skipif(False)` on the other:
  ```
  -- without -m:
  tests/test_booking.py::test_book5_unknown_room_is_not_found
  tests/test_booking.py::test_book5_unknown_booking_is_not_found
  -- with -m "not skip":
  tests/test_booking.py::test_book5_unknown_booking_is_not_found
  51/52 tests collected (1 deselected) in 0.04s
  ```
- **TypeScript**, `it.skip` on one BOOK-6 test and `it.skipIf(false)` on the other: `vitest list --json` goes from 58 tests to 56, with no BOOK-6 entry left. The `skipIf(false)` test is dropped too: the quirk `typescript.md` documents.
- **Rust**, real cargo 1.100.1 on GitHub's runner. `--ignored` applies to `--list`, as the design expected:
  ```
  --- --list                       --- --list --ignored
  tests::book1_plain: test         tests::book2_ignored: test
  tests::book2_ignored: test       tests::book3_reason: test
  tests::book3_reason: test
  book4_integration: test
  ```
  With BOOK-1 and BOOK-4 in the spec: `2 rules, 2 covered` (BOOK-3 is not in the spec, so an undropped `book3_reason` would have failed as an orphan). With BOOK-2 added: `BOOK-2 has no test named after it`, then the hint, `3 rules, 2 covered`.
- **Java**, `@Disabled` on `book1_jupiter`. `discover --details=flat` still lists it; `scripts/DisabledTests.java` drops it and keeps the rest:
  ```
  JupiterTest ([engine:junit-jupiter]/[class:com.x.JupiterTest])
  book2_param(int) ([engine:junit-jupiter]/[class:com.x.JupiterTest]/[test-template:book2_param(int)])
  book1_jupiter() ([engine:junit-jupiter]/[class:com.x.JupiterTest]/[method:book1_jupiter()])   <- dropped
  ```

## Regression evals

`make eval` (with the skill, one run per case) for Go, Python and TypeScript, one language at a time, then `make eval-gates` on each result. No run ended on an API error. Total eval cost: about $17.94.

| Case | Go | Python | TypeScript |
|---|---|---|---|
| ci-setup | 1.0 | 1.0 | 0.9 (`ci-rules`) |
| feature-work | 0.75 (`review-log`) | 0.75 (`review-log`) | 0.75 (`review-log`) |
| plain-prompt | 1.0 | 1.0 | 0.94 (`typescript-6`) |
| Cost | $4.64 | $7.21 | $6.09 |

Gates on agent output (the project's own check command in GitHub Actions; rules from the report step):

| Case | Go ([47586869017](https://github.com/jlimty/better-code/actions/runs/47586869017)) | Python ([47588447531](https://github.com/jlimty/better-code/actions/runs/47588447531)) | TypeScript ([47590073627](https://github.com/jlimty/better-code/actions/runs/47590073627)) |
|---|---|---|---|
| ci-setup | pass, 3/3 | pass, 11/11 | pass, 18/18 |
| feature-work | pass, 3/3 | FAIL, 13/13 | pass, 20/20 |
| plain-prompt | FAIL, 15/15 | pass, 16/16 | FAIL, listing failed |

Every rule in every project whose listing ran is covered. No agent used a skip, ignore or `todo` marker to cover a rule.

**What the agents did with the new contract:**
- Go plain-prompt copied `skipped-tests.go` and the new recipe, and, as the new verify row asks, planted `t.Skip("flaky")` first in API-1's only test: `API-1 has no test named after it`, then the hint. Its AGENTS.md says a test starting with `t.Skip` does not count.
- Python plain-prompt planted `pytest.mark.skip` in the module `pytestmark` of the only TODO-6 tests: `TODO-6 has no test named after it`, then the hint. Its AGENTS.md says `@pytest.mark.skip` does not count and `skipif` or `pytest.skip()` still do.
- TypeScript plain-prompt could not install Vitest (below), ran its tests with `node --test`, fed the names to `rule-coverage.sh`, and saw the hint on a rule with no test. Its AGENTS.md says `it.skip`, `it.todo`, `it.skipIf` and `it.runIf` do not count.
- Every Go agent's `make rules` ran `go run scripts/skipped-tests.go` inside the eval sandbox without trouble.

## Failures this change did not cause

- **`review-log` (feature-work, all three).** The final message mentions the new log entry ("entry #2", "two entries are added") without naming the mistake or the guardrail decision. The grader failed the same way before this branch (Go and TypeScript on 2026-12-05; Python on and off since 2026-12-02).
- **`ci-rules` (TypeScript ci-setup).** It failed on 2026-12-05 too.
- **TypeScript plain-prompt: `typescript-6` and the gate check.** npm was offline with an empty cache in the sandbox, so the agent could install nothing: no `typescript` in `package.json`, and `npm run check` in CI stopped at `prettier: not found`.
- **Python feature-work gate check.** The agent's new code calls `Result.tuples()`, deprecated in SQLAlchemy 2.1.9; the project turns warnings into errors, so every database test failed and coverage fell to 85 (minimum 90). The sandbox has no database, so the agent never ran them.
- **Go plain-prompt gate check.** The agent's Makefile names `tools/$(1)/go.mod`, which `eval-deps.sh` cannot create, so the job stopped before `make check`.

## Found and fixed while measuring

- **`eval-push.sh` did not carry the Go helper.** The pushed commit holds only the files the script copies, so the Go report step's path into `skills/` did not exist there. Fixed before the Go gate run (e9c2713): the helper goes to `scripts/` beside `rule-coverage.sh`, and the dry-run test expects it.

## Not fixed here

- `rule-coverage.sh` writes its temp file with a bare `mktemp`, which fails in the macOS eval sandbox even with `TMPDIR` set (`mkstemp … Operation not permitted`). The Go feature-work agent worked around it. The line predates this branch.
- `eval-push.sh` ignores `gh run watch` errors. A GitHub 502 during the Python run made it read the run before it finished and print three FAILs; the finished run is the record above.
