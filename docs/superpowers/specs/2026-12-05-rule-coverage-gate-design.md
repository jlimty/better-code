# Design: rule-coverage gate

Date: 2026-12-05. Status: approved by the maintainer (2026-12-05).

## Intent

Every skill tells agents, in `AGENTS.md`, to write tests from the spec's rule IDs and to name each test after the rule it checks. Nothing checks that. A rule with no test is invisible until someone reads the spec and the test list side by side.

Lauren Tan's talk "All Code Is Slop (Except Mine)" (AI Engineer CODE, November 2026) argues that a correction an agent keeps needing belongs in a deterministic check, not in more prose: code is reproducible, instructions are not. This design applies that to our own contract. "Tests from rules" stops being only an instruction and becomes a blocking gate in every skill's check command.

## Goals

- A blocking gate, `rules`, in every skill's check command and CI, that fails when:
  - a rule ID in `docs/spec.md` has no test whose **name** carries it;
  - a test name carries a rule ID that is not in the spec (a typo, or a rule that was removed);
  - the spec has no rules, or the test list is empty (the gate cannot prove anything, so it fails rather than passing).
- One shared script holds the matching logic, identical in all five skills.
- Each skill supplies one command that lists its test names using the test runner's own listing.
- The gate is shown failing on each of those three conditions, per the "Gates are proven" rule.

## Non-goals

- Judging whether a test actually checks its rule. Mutation testing already does that, as a report.
- Mapping rules to source code (traceability from rule to implementation).
- Coverage of rules that live outside `docs/spec.md` (ADRs, `AGENTS.md` conventions).

## Anti-goals

- **A gate that passes on a mention.** A comment, docstring or cross-reference such as `# … is the same slot (BOOK-3).` inside a BOOK-1 test must not count as BOOK-3's test. That loophole is the reason for this design (see Approaches).
- **A gate that passes when its listing command fails.** A missing tool, a build failure or a runner crash must fail the gate, not produce an empty list that reads as "nothing to check".
- **An escape hatch.** No inline "untested" marker in v1. See "Decisions".

## Constraints

- Shared text lives in `shared/`. A script in `shared/templates/` is copied into every skill's `templates/` by `scripts/sync-shared.sh`, and `make check` fails if a skill is out of date.
- A shared change that alters what agents are told to do means running the regression evals for each stable skill (README, "Shared text"). Changing a skill means running the motivating scenario without the change first (README, "Changing a skill").
- Agent-written code runs only in the eval sandbox or in GitHub Actions, never on the maintainer's machine.
- The kept eval workspaces from earlier runs are gone (`/private/tmp` was cleared), so the "without the change" evidence comes from new runs.
- The eval sandbox has no network. Listing commands that need a build (Go, Rust, Java) may not run there; the gate check in GitHub Actions (`make eval-gates`) is where it is proven on agent output.

## Approaches considered

| | Approach | Trade-off | Outcome |
|---|---|---|---|
| A | Any mention of the ID in a test file, comments included | One text search, no per-language work, no contract change. But cross-references and comments count as coverage, so the gate passes over exactly the gap it is meant to find. The Python fixture already contains such a cross-reference | Rejected |
| B | Test names only, found by a per-language regex over test declarations | No build needed. Brittle: annotations on the line above, decorators, multi-line declarations, template-string titles | Rejected |
| C | Test names only, from each runner's own listing, matched by one shared script | Accurate names, from which each skill keeps only the test's own name. Costs five listing commands to maintain and a build before the gate runs. Go's listing misses `t.Run` subtests | **Chosen by the maintainer** |

## Decisions

Marked **(maintainer)** where the maintainer decided; the rest are the designer's calls, open to correction.

1. **Names only, from the runner's listing (maintainer).** The contract drops "or a comment" from "Tests from rules".
2. **Spec format.** Agents already write rules in two shapes, and both are rules:
   - a list item that starts with the bold ID: `- **BOOK-1** A booking's end…`, with punctuation allowed inside or after the bold (`**BOOK-1:**`, `**BOOK-1.**`, `**BOOK-1**:`) (the Go fixtures);
   - a table row whose first cell is the ID, bold or not: `| BOOK-1 | … |` (the Python and TypeScript fixtures).

   An ID is uppercase letters (and digits after the first letter), a hyphen, and a number: `BOOK-1`, `AUTH-12`, `S3-2`. Any other mention of an ID in the spec (a cross-reference in prose, a later table cell, a heading) is not a rule. The shared "Spec and rule IDs" row states both shapes. A rule ID defined twice fails the gate.
3. **What counts as the name (maintainer).** Only the test's own name: the Go test function, the pytest function without its file, class or parametrize id, the innermost Vitest title without its file or `describe` titles, the Rust test function without its module path, and the Java method without its class. A `@DisplayName` does not count: JUnit's generated display names (`IndicativeSentences`) include the enclosing `@Nested` class name, so counting them would let a class name cover a rule. Grouping by rule (`describe('BOOK-3')`, a `TestBook3` class, a file `test_book3.py`, a `mod book3`) does not cover the rule. Each skill's listing command strips that context before the names reach the shared script, so the script sees one bare name per line.
4. **Matching.** Case-insensitive. The separator between prefix and number may be `-`, `_` or nothing, so `BOOK-12` matches `BOOK12`, `book_12`, `BOOK-12` and `book12`. The prefix must start a word (preceded by the start of the name or a non-alphanumeric character) and the number must not be followed by a digit, so `BOOK-1` does not match `BOOK10` and `BOOK-1` does not match `EBOOK1`. CamelCase that buries the ID mid-word (`createBook6Allows`) does not match; the contract asks for the ID at the start of a word, as every step record already shows.
5. **Orphan IDs fail.** A test name carrying an ID that is not a rule in the spec fails the gate. This catches typos (`BOOK-11` when the spec stops at 10) and tests left behind when a rule is removed. To tell an ID in a test name from ordinary words, the script only considers prefixes that appear in the spec: a test named `test_http2_...` is not an orphan unless `HTTP` is a spec prefix.
6. **No exemptions in v1.** Rule IDs are for behaviour rules, and behaviour can be tested. Something that cannot be tested is a note or an ADR, not an ID'd rule. If eval runs show agents writing hollow tests to satisfy an untestable rule, revisit with a visible, reasoned exemption.
7. **Gate name and placement.** Make target and CI job id `rules`, blocking, in `make check` (`npm run check` for TypeScript). It runs after the tests build, so the listing reuses the build.
8. **Script interface.** `sh scripts/rule-coverage.sh SPEC` reads test names, one per line, on standard input. Each skill's target pipes its runner listing into it, with the pipeline's failure propagated (the listing command's exit status checked, not lost in the pipe). Output: each uncovered rule, each orphan ID, and a summary line (`rule-coverage: 12 rules, 11 covered`); exit 1 on any failure, 0 otherwise. POSIX `sh` plus `grep`/`sed`/`awk`, like the other shared scripts, so it runs on macOS and Linux runners.
9. **Listing commands, one per skill.** Starting points, each to be confirmed against the skill's fixture:
   - Go: `go test -list '.*' ./...`, keeping lines that start with `Test`, `Fuzz` or `Example`. Subtests are not listed, so the rule ID goes in the top-level test name (the fixtures already do this). Build tags the check uses (an `integration` tag, say) are passed to the listing too.
   - Python: `pytest --collect-only -q`, keeping `path::name[params]` lines. Collects everything, regardless of markers the test run deselects.
   - TypeScript: `vitest list`, whose lines carry the file, describe and test titles.
   - Rust: `cargo test -- --list --format terse` over every test target the check runs, keeping lines ending in `: test`.
   - Java: Maven has no listing command, and the Surefire and Failsafe XML reports are not used: `make check` reruns `verify` with narrower selections into the same `target/*-reports` directories without `clean`, so reports from deleted or renamed tests would linger and count, and a separate CI job would have to rerun every test or depend on the `verify` job's artifacts. Instead, `test-compile` the project and list the tests with the JUnit Platform Console Launcher's `discover` command over the test classpath (unit and integration test classes), pinned as a Maven dependency like the skill's other tools. This lists without running, the same as the other four languages, and needs no database. If `discover` proves unworkable, fall back to the reports with a `rules` target that deletes them first and runs `verify` itself, and record why.
   The listing covers the same tests the check runs, and no fewer: a rule tested only by an integration test is still covered.
   In CI, `rules` is its own job, like every gate: it checks out, builds or collects the tests, and lists them. It does not depend on another job's artifacts.
10. **Script tests.** `scripts/test-rule-coverage.sh`, run by the repo's `make check`, covers: a covered spec, an uncovered rule, an orphan ID, an orphan with a non-spec prefix (ignored), digit boundaries (`BOOK-1` vs `BOOK10`), each separator form, a cross-reference in spec prose (not a rule), an empty spec, an empty list, and a missing spec file.

## Contract changes

- `shared/blocks/agents-md-sections.md`:
  - **Spec and rule IDs**: each rule is a list item starting with its bold ID (`- **BOOK-1** …`).
  - **Tests from rules**: drop "or a comment"; each rule has at least one test whose name carries its ID; the `rules` gate enforces it.
- `shared/blocks/common-mistakes.md`: replace the "Tests named after functions only" row with one about the gate: a rule ID only in a comment or docstring does not count.
- Each `SKILL.md`: the `rules` gate in the gates list, its listing command (detail in `references/`), a row in "Verify before reporting done" (add a spec rule with no test; add a test naming an ID not in the spec), and the file table (`scripts/rule-coverage.sh` from `templates/`).
- Each skill's CI reference: a `rules` job.
- Eval fixtures (`skills/*/evals/fixtures/*`) gain the `rules` target and job, and pass it.
- Eval graders: `ci-setup` checks for a `rules` job; `plain-prompt` checks for the `rules` target in the check command. The `feature-work` `test-named` graders of Go, Python and TypeScript stop accepting a comment (`// BOOK-3`, `# BOOK-3`) and accept only a rule ID in a test name, so the eval does not contradict the contract. Each new or changed grader is seen failing (baseline arm or planted output) before it counts, which means a `make eval-full` run per stable skill.
- Fixture tests that do not carry a rule ID in their name (for example the Python fixtures' `SVC-1` tests) are renamed so the fixtures pass the gate.

## Rollout and evidence

1. **Before the change.** Run `feature-work` and `plain-prompt` for each stable skill (Go, Python, TypeScript) with the current skills, collect the projects (`scripts/eval-collect.sh`), and run the new script over each project's spec and test listing in GitHub Actions. Record how many projects have an uncovered rule or a rule covered only by a comment. If none do, the gate still guards later feature work, but the record says so plainly.
2. **Make the change**, sync, and update fixtures.
3. **After the change.** Run `make eval` and `make eval-gates` for each stable skill; `make eval-full` for the new graders. Rust and Java run step 2 of the testing protocol again.
4. Record both in `docs/superpowers/baselines/` as a dated step record per skill.

## Left to the builder

- The exact `grep`/`awk` for name extraction per runner, including how each runner prints parametrized and nested names.
- Whether the Go listing needs `-run` or tags per package, and how to keep the listing's exit status in a Makefile pipe (`set -o pipefail` is not POSIX; a temporary file or an explicit status check is).
- The wording of each changed contract row, within the repo's plain style.
