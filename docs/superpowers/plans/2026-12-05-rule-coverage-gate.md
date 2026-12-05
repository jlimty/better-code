# Rule-Coverage Gate Implementation Plan

> **For agentic workers:** REQUIRED SUB-SKILL: Use superpowers:subagent-driven-development (recommended) or superpowers:executing-plans to implement this plan task-by-task. Steps use checkbox (`- [ ]`) syntax for tracking.

**Goal:** A blocking `rules` gate in all five skills that fails when a spec rule has no test whose own name carries its ID, or when a test name carries an ID the spec does not define.

**Architecture:** One POSIX shell script, `shared/templates/rule-coverage.sh`, reads `docs/spec.md` and a list of bare test names on standard input, and is copied into every skill's `templates/` by `make sync`. Each skill supplies a `rules` target that lists tests with its runner, strips everything but the test's own name, and pipes the names into the script. The eval-gates workflow gains a report-only rule-coverage step so the same check measures agent output before and after the skill change.

**Tech Stack:** POSIX sh, awk, grep, sed; Make; GitHub Actions; `go test -list`, `pytest --collect-only`, `vitest list`, `cargo test -- --list`, JUnit Platform Console Launcher `discover`; `claude plugin eval`.

**Spec:** `docs/superpowers/specs/2026-12-05-rule-coverage-gate-design.md`

## Global Constraints

- Work on a branch `rule-coverage-gate`, not `main`. The first commit adds the spec and this plan.
- Scripts are POSIX sh, run on BSD (macOS) and GNU, use `set -eu`, and every message starts with the script name (`rule-coverage: …`).
- Edit shared text only in `shared/`, then `make sync`. `make check` must pass after every task.
- A rule ID is `[A-Z][A-Z0-9]*-[0-9]+`. A rule is a list item starting with the bold ID, or a table row whose first cell is the ID (bold or not). Nothing else in the spec defines a rule.
- Only the test's own name counts: no file path, class, module path, `describe` title or parametrize id.
- Matching: case-insensitive; separator `-`, `_` or none; the prefix starts a word (start of name or a non-alphanumeric character before it); the number is not followed by a digit.
- An orphan is an ID in a test name, with a prefix that the spec uses, whose rule is not in the spec. Orphans fail.
- No exemptions in v1.
- Gate name and CI job id: `rules`. Blocking, in `make check` (`npm run check` for TypeScript), its own CI job that does not depend on another job's artifacts.
- The listing command's own failure fails the gate. Never pipe a listing straight into the script where its exit status is lost.
- Agent-written code runs only in the eval sandbox or GitHub Actions. The committed eval fixtures are repository content and may be run locally.
- Eval runs spend the maintainer's Claude usage (each `make eval` is capped at `--max-cost-usd 30`). Ask the maintainer before each eval run in Tasks 3 and 10.
- A new or changed grader counts only after it has been seen failing, in the without arm of `make eval-full` or on a planted bad output.
- Every commit ends with `Co-Authored-By: Claude Opus 5.5 <noreply@anthropic.com>`.

## Review Focus

1. **CRLF files.** A spec or listing written on Windows ends lines in `\r`. Rules and names must still parse. Pinned by `crlf_spec_and_names` (Task 1).
2. **Vitest titles with spaces and punctuation** (`BOOK-4: of 40 simultaneous requests…`). The ID at the start of a sentence-like title must match. Pinned by `title_with_spaces` (Task 1).
3. **A listing that fails** (a test file that does not compile, pytest collection error, a missing runner). The gate must fail and say the listing failed, not report "no test names". Pinned by the "broken listing" verify row in each language task (Tasks 5 to 9).
4. **Grouping by rule** (`describe('BOOK-3')` around untitled tests, a `TestBook3` class, `mod book3`, a file `test_book3.py`). It must not cover BOOK-3. Pinned by the "grouping" step in each language task (Tasks 5 to 9).
5. **Integration tests behind tags, profiles or separate targets** (Go build tags, Rust `tests/`, Java failsafe `*IT`). A rule tested only there is still covered. Pinned by the listing step in Tasks 5, 8 and 9.

---

### Task 1: The shared script and its tests

**Files:**
- Create: `shared/templates/rule-coverage.sh`
- Create: `scripts/test-rule-coverage.sh`
- Modify: `Makefile` (the `check` target)

**Interfaces:**
- Produces: `sh scripts/rule-coverage.sh SPEC`, reading bare test names on standard input, one per line. Writes failures to stderr and one summary line to stdout. Exit 0 when every rule is covered and there is no orphan; exit 1 otherwise or on any error.
- Messages (exact, tests match them):
  - `rule-coverage: usage: rule-coverage.sh SPEC < test-names`
  - `rule-coverage: no such file: SPEC`
  - `rule-coverage: SPEC defines no rules (a rule is "- **ID** …" or "| ID | … |")`
  - `rule-coverage: no test names on standard input`
  - `rule-coverage: ID is defined more than once in SPEC`
  - `rule-coverage: ID has no test named after it`
  - `rule-coverage: NAME names ID, which SPEC does not define`
  - stdout: `rule-coverage: N rules, M covered`

- [ ] **Step 1: Create the branch and commit the spec and plan**

```bash
git switch -c rule-coverage-gate
git add docs/superpowers/specs/2026-12-05-rule-coverage-gate-design.md docs/superpowers/plans/2026-12-05-rule-coverage-gate.md
git commit -m "Rule-coverage gate: design and plan"
```

- [ ] **Step 2: Write the failing tests in `scripts/test-rule-coverage.sh`**

Same shape as `scripts/test-sync-shared.sh`: each case writes a spec and a name list into a fresh temp dir, runs the script, and prints `PASS name` or `FAIL name: detail`; exit 1 if any failed. Script under test: `"$here/../shared/templates/rule-coverage.sh"`.

| Case | Spec | Names on stdin | Expect |
|---|---|---|---|
| `list_rules_covered` | `- **BOOK-1** a` / `- **BOOK-2** b` | `TestCreate_BOOK1_X`, `test_book2_y` | exit 0, stdout `rule-coverage: 2 rules, 2 covered` |
| `table_rules_covered` | header `\| ID \| Rule \|`, `\|---\|---\|`, `\| ROOM-1 \| a \|`, `\| **ROOM-2** \| b \|` | `test_room1_a`, `room2_b` | exit 0, `2 rules, 2 covered` (the header row is not a rule) |
| `punctuation_in_bold` | `- **A-1:** x`, `- **A-2.** x`, `- **A-3**: x` | `a1`, `a2`, `a3` | exit 0, 3 rules |
| `separators` | rules `BOOK-12`, `BOOK-13`, `BOOK-14`, `BOOK-15` | `x_BOOK12`, `x_book_13`, `BOOK-14: t`, `book15` | exit 0 |
| `uncovered_rule` | `BOOK-1`, `BOOK-2` | `test_book1_a` | exit 1, stderr has `BOOK-2 has no test named after it`, stdout `2 rules, 1 covered` |
| `digit_boundary` | `BOOK-1` | `test_book10_a` | exit 1: `BOOK-1 has no test…` and `test_book10_a names BOOK-10, which … does not define` |
| `orphan_id` | `BOOK-1` | `test_book1_a`, `test_book7_b` | exit 1, orphan message for BOOK-7 |
| `orphan_ignores_other_prefixes` | `BOOK-1` | `test_book1_a`, `test_http2_upgrade` | exit 0 |
| `prefix_must_start_word` | `BOOK-6` | `createBook6Allows`, `ebook6` | exit 1, `BOOK-6 has no test…` |
| `case_insensitive` | `AUTH-3` | `Auth3_rejects` | exit 0 |
| `cross_reference_not_a_rule` | `- **BOOK-1** a, see BOOK-9`; prose line `BOOK-8 is retired`; heading `## BOOK-7`; table row `\| BOOK-2 \| see BOOK-5 \|` | `book1`, `book2` | exit 0, `2 rules, 2 covered` |
| `duplicate_rule` | `BOOK-1` twice | `book1` | exit 1, `BOOK-1 is defined more than once` |
| `empty_spec` | no rule lines | `book1` | exit 1, `defines no rules` |
| `empty_names` | `BOOK-1` | (blank lines only) | exit 1, `no test names on standard input` |
| `missing_spec` | (none) | `book1` | exit 1, `no such file` |
| `no_args` | — | — | exit 1, usage message |
| `crlf_spec_and_names` | `- **BOOK-1** a\r` | `test_book1_a\r` | exit 0 |
| `title_with_spaces` | `BOOK-4` | `BOOK-4: of 40 simultaneous requests, exactly one wins` | exit 0 |
| `one_name_two_rules` | `BOOK-1`, `BOOK-2` | `test_book1_and_book2` | exit 0 |

- [ ] **Step 3: Run the tests and see them fail**

Run: `sh scripts/test-rule-coverage.sh`
Expected: every case `FAIL` (the script does not exist), exit 1.

- [ ] **Step 4: Implement `shared/templates/rule-coverage.sh`**

Header comment in the style of `scripts/sync-shared.sh`: usage, the two rule shapes, the matching rule, the orphan rule, exit codes. One `awk` program does the work: strip `\r`; collect rule IDs from the spec's rule lines (fail on duplicates); collect the set of prefixes; for each non-blank name, lowercase it and, for each prefix, scan for `(^|[^a-z0-9])prefix[-_]?[0-9]+` not followed by a digit; mark the rule covered, or record an orphan when the rule is not defined. Compare numbers numerically, so `BOOK-01` in a name is `BOOK-1`.

- [ ] **Step 5: Run the tests and see them pass**

Run: `sh scripts/test-rule-coverage.sh`
Expected: every case `PASS`, `all passed`, exit 0.

- [ ] **Step 6: Wire it into the repo's checks and sync**

Add `sh scripts/test-rule-coverage.sh` to the `check` target in `Makefile`, after the other script tests. Run `make sync` (copies the script into all five `skills/*/templates/`), then `make check`.
Expected: `make check` passes; `git status` shows `skills/*/templates/rule-coverage.sh` added in all five skills.

- [ ] **Step 7: Commit**

```bash
git add Makefile shared/templates/rule-coverage.sh scripts/test-rule-coverage.sh skills/*/templates/rule-coverage.sh
git commit -m "rule-coverage.sh: shared gate script and its tests"
```

### Task 2: Eval gates report rule coverage

**Files:**
- Modify: `.github/workflows/eval-gates.yml`
- Modify: `scripts/eval-push.sh:29-32`
- Modify: `scripts/test-eval-scripts.sh` (case `push_commit_contains_workflow`)

**Interfaces:**
- Consumes: `rule-coverage.sh` from Task 1.
- Produces: each `gates (<id>)` job writes a `## Rule coverage (report-only)` section to the step summary. It never changes the job's result.

- [ ] **Step 1: Update `push_commit_contains_workflow` to expect `scripts/rule-coverage.sh` in the pushed commit**

The expected `ls-files` list becomes `.github/workflows/eval-gates.yml runs/a/1/go.mod runs/manifest.json scripts/eval-deps.sh scripts/rule-coverage.sh `.

- [ ] **Step 2: Run it and see it fail**

Run: `sh scripts/test-eval-scripts.sh`
Expected: `FAIL push_commit_contains_workflow`.

- [ ] **Step 3: Copy `shared/templates/rule-coverage.sh` to `scripts/rule-coverage.sh` in the eval commit (`eval-push.sh`), and update its header comment**

- [ ] **Step 4: Run it and see it pass**

Run: `sh scripts/test-eval-scripts.sh`
Expected: `all passed`.

- [ ] **Step 5: Add the report step to `eval-gates.yml`**

A step `Rule coverage (report-only)` after the check steps, with `if: always()` and `continue-on-error: true`, in the project directory. It lists test names by language with the same pipelines Tasks 5 to 7 put in each skill's `rules` target, runs `sh "$GITHUB_WORKSPACE/scripts/rule-coverage.sh" docs/spec.md`, and writes the script's output (or "no docs/spec.md", or "listing failed") to `$GITHUB_STEP_SUMMARY`. It uses the project's own `docs/spec.md` and ignores any `rules` target the project has, so before and after runs are measured the same way. Header comment: explain it is report-only and why.

- [ ] **Step 6: Run the repo checks and commit**

Run: `make check`. Expected: pass.

```bash
git add .github/workflows/eval-gates.yml scripts/eval-push.sh scripts/test-eval-scripts.sh
git commit -m "eval-gates: report rule coverage for every project"
```

### Task 3: Before measurement

**Files:**
- Create: `docs/superpowers/baselines/2026-12-05-rule-coverage-before.md` (use the date of the run)

**Interfaces:**
- Consumes: Task 2's report step. Skills unchanged (Tasks 4+ not started).

- [ ] **Step 1: Ask the maintainer to approve the runs** (three skills × two cases × `EVAL_RUNS`, at most $30 each `make eval`).

- [ ] **Step 2: Run the cases for each stable skill with the current skill text**

```bash
make eval EVAL_SKILL=skills/better-code-go EVAL_CASE=plain-prompt EVAL_RESULT=skills/better-code-go/evals/results/rc-before-plain.json
```

Repeat for `feature-work`, and for `skills/better-code-python` and `skills/better-code-typescript`. Then `make eval-gates RESULT=<each result>`.

- [ ] **Step 3: Record the result**

One table row per project: rules in its spec, rules covered by name, rules mentioned only in a comment or a grouping (from reading the project), orphans, listing failures. Add a line on the Python fixtures' own `SVC-1`, which no test names today. If no project has a gap, say so plainly: the gate then guards later feature work, not today's output.

- [ ] **Step 4: Commit**

```bash
git add docs/superpowers/baselines/
git commit -m "Rule coverage: measurement before the skill change"
```

### Task 4: Shared contract text

**Files:**
- Modify: `shared/blocks/agents-md-sections.md` (rows "Spec and rule IDs", "Tests from rules")
- Modify: `shared/blocks/common-mistakes.md` (row "Tests named after functions only")
- Modify: `README.md` ("What every skill adds", the gates bullet)

**Interfaces:**
- Produces: contract wording the language tasks point at: "the `rules` gate".

- [ ] **Step 1: Edit the rows**
  - **Spec and rule IDs**: add that each rule is a list item starting with its bold ID (`- **BOOK-1** …`) or a table row whose first cell is the ID.
  - **Tests from rules**: drop "or a comment"; each rule has at least one test whose own name carries its ID (not its file, class or `describe` block); the `rules` gate enforces it and fails on a test that names an ID the spec does not define.
  - **Common mistakes**: replace the "Tests named after functions only" row with: mistake "The rule ID only in a comment, a docstring or a `describe`/class name"; effect "The `rules` gate fails, and no one can tell which test checks the rule"; fix "The ID at the start of a word in the test's own name".
  - **README**: add "every spec rule has a test named after it" to the gates bullet.

- [ ] **Step 2: Sync and check**

Run: `make sync && make check`
Expected: pass; all five `SKILL.md` show the new rows.

- [ ] **Step 3: Commit**

```bash
git add shared/blocks README.md skills/*/SKILL.md
git commit -m "Contract: rule IDs in test names, enforced by the rules gate"
```

### Tasks 5 to 9: One task per skill

Each language task makes the same changes in its skill. The table gives the language-specific parts; the steps after it apply to each.

| Task | Skill | Listing (keep the test's own name only) | Check command |
|---|---|---|---|
| 5 | `better-code-go` | `go test -list '.*' $(GO_TEST_TAGS) ./...`, lines starting `Test`, `Fuzz` or `Example`. Pass any build tag the check's tests use. Go names start with `Test`, so the ID follows an underscore (`TestCreate_BOOK3_…`); say in `go.md` that `TestBOOK3…` does not count | `make check` |
| 6 | `better-code-python` | `uv run pytest --collect-only -q`, lines with `::`: the last `::` segment, `[params]` removed | `make check` |
| 7 | `better-code-typescript` | `vitest list` (or `--json`): the innermost test title only, without file or `describe` titles. A title containing ` > ` must not be split wrongly: prefer `--json` if it gives the title path as separate parts | `npm run check` |
| 8 | `better-code-rust` | `cargo test --workspace --all-targets -- --list --format terse`, lines ending `: test`: the part before it, last `::` segment | `make check` |
| 9 | `better-code-java` | `./mvnw -q test-compile`, then the JUnit Platform Console Launcher `discover` over the test classpath (unit and `*IT` classes), the launcher pinned as a Maven dependency like the skill's other tools: the method name without `()` or parameters. The ID starts the method name (`book6_…`); `shouldRejectBook6` does not count, and `java.md` says so. If `discover` cannot be made to work, use the fallback in the spec's decision 9 and record why in the step record | `make check` |

**Files (per skill `S`):**
- Modify: `skills/S/SKILL.md` (§2 gates list, §4 files table, "Verify before reporting done" table)
- Modify: `skills/S/references/<lang>.md` (the `rules` target and why each listing detail is there)
- Modify: `skills/S/references/ci-cd.md` (required-checks comment, a `rules` job, deploy `needs:` examples)
- Go, Python, TypeScript only: `skills/S/evals/fixtures/{booking,ci-service}/` (Makefile or `package.json`, `AGENTS.md` gate list, `booking/.github/workflows/ci.yml`, test renames), and graders: create `evals/ci-setup/graders/rules-job.md`, create `evals/plain-prompt/graders/rules-target.md`, modify `evals/feature-work/graders/test-named.md`.

**Interfaces:**
- Consumes: `scripts/rule-coverage.sh` (copied from `templates/`), its messages and exit codes (Task 1); contract wording (Task 4).
- Produces: a `rules` target in the check command and a `rules` CI job.

- [ ] **Step 1: Write the `rules` target in `references/<lang>.md`**

Run the listing into a temp file; on a non-zero status print `rules: <runner> listing failed` to stderr and exit 1; otherwise filter to bare names and pipe into `sh scripts/rule-coverage.sh docs/spec.md`. Add `rules` to the check command. In the gates list (`SKILL.md` §2) add a bullet: **`rules`**: every spec rule has a test whose own name carries its ID, and no test names an ID the spec lacks, with `templates/rule-coverage.sh`. Add `scripts/rule-coverage.sh` ← `templates/rule-coverage.sh` to §4.

- [ ] **Step 2: Add the verify rows to `SKILL.md`**

| Gate | Deliberate violation |
|---|---|
| `rules` | add a rule to `docs/spec.md` with no test; then a test whose name carries an ID the spec lacks; then break the listing (a test file that does not compile or collect): each must fail `rules`. A rule ID only in a `describe`/class/module name around the test must fail too |

- [ ] **Step 3: Add the CI job to `references/ci-cd.md`**

A `rules` job: checkout, the language setup the `test` job uses, `make rules` (`npm run rules`). Add `rules` to the required-checks comment. No `needs:` on another job.

- [ ] **Step 4 (Go, Python, TypeScript): Run the gate on each fixture and see it pass or show what to rename**

Run, in each fixture: `make rules` (TypeScript: `npm ci --ignore-scripts && npm run rules`).
Expected: pass, or `… has no test named after it` lines. Python today: `SVC-1` (rename the healthz/readyz tests to `test_svc1_…`). Rename tests so every rule is covered; never edit the spec to make the gate pass.

- [ ] **Step 5 (Go, Python, TypeScript): Show the fixture gate failing**

In a scratch copy of the `booking` fixture, apply each violation from Step 2 and run `make rules`. Expected: exit 1 with the matching message each time; for the broken listing, `rules: … listing failed`. For grouping: wrap one rule's only test in a group named after the rule and remove the ID from its own name; expected `… has no test named after it`.

- [ ] **Step 6 (Go, Python, TypeScript): Fixture CI and AGENTS.md**

Add `rules` to the fixtures' `AGENTS.md` gate list, and a `rules` job to `booking/.github/workflows/ci.yml` with `rules` in its required-checks comment (`ci-service` has no workflow: the `ci-setup` agent writes it).

- [ ] **Step 7 (Go, Python, TypeScript): Graders**

- `ci-setup/graders/rules-job.md`: `type: regex`, `pattern: '^  rules:'`, `flags: m`, target `{source: file, path: .github/workflows/ci.yml}`.
- `plain-prompt/graders/rules-target.md`: Go and Python `pattern: '^check:[^\n]*\brules\b'`, `flags: m`, target `Makefile`; TypeScript `pattern: '"check"\s*:\s*"[^"]*\brun rules\b'`, target `package.json`.
- `feature-work/graders/test-named.md`: drop the comment alternative. Go `'func Test\w*_BOOK_?[3-9]'`; Python `'def test_\w*book_?(?:[89]|1\d)_'` with `flags: i`; TypeScript the `it(`/`test(` alternative only. Update each grader's prose to say a comment does not count.

- [ ] **Step 8 (Rust, Java): Prove the listing on a scratch project**

Create a scratch crate (Rust) or Maven project (Java) of your own with: one unit test `book1_a`, one integration test (Rust `tests/`, Java `*IT` under failsafe) `book2_b`, a test in a group `mod book3` / nested class `Book3` named `c`, and a spec with `BOOK-1` to `BOOK-3`. Run the `rules` target. Expected: `BOOK-3 has no test named after it`, `3 rules, 2 covered`, exit 1. Rust: cargo is not installed on the maintainer's machine; run it in a GitHub Actions job on a scratch branch, or ask the maintainer before installing a toolchain.

- [ ] **Step 9: Run the repo checks and commit**

Run: `make check`. Expected: pass.

```bash
git add skills/S
git commit -m "S: rules gate"
```

### Task 10: After measurement and records

**Files:**
- Create: `docs/superpowers/baselines/<date>-rule-coverage-after.md`
- Modify: `README.md` only if a finding changes what it says

**Interfaces:**
- Consumes: everything above.

- [ ] **Step 1: Ask the maintainer to approve the runs** (three `make eval-full` for the graders, three `make eval` + `make eval-gates`, and the Rust and Java step-2 reruns).

- [ ] **Step 2: Prove the graders**

Run `make eval-full EVAL_SKILL=skills/better-code-<lang>` for Go, Python and TypeScript. Expected: `rules-job`, `rules-target` and the tightened `test-named` fail in the without arm and pass with the skill. A grader that passes in the without arm is named in the record with the reason it stays, or fixed.

- [ ] **Step 3: Check the gates on agent output**

`make eval-gates RESULT=<each result>`. Expected: every with-skill project passes its own `rules` gate, and the report step agrees.

- [ ] **Step 4: Rust and Java step 2**

Rerun the booking prompt with each skill (as in `docs/superpowers/baselines/2026-12-05-rust-step2.md` and `…-java-step2.md`). Expected: a `rules` target and job, the gate shown failing as the verify table asks, and the project passing it in CI.

- [ ] **Step 5: Record and commit**

The record compares before and after: projects with an uncovered rule, rules covered only by a comment or grouping, orphans, and grader results with and without the skill.

```bash
git add docs/superpowers/baselines/
git commit -m "Rule coverage: measurement after the skill change"
```
