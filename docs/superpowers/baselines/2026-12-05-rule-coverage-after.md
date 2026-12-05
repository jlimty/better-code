# Rule coverage after the skill change (2026-12-05)

Task 10 of the [rule-coverage gate plan](../plans/2026-12-05-rule-coverage-gate.md). It measures the five skills with the `rules` gate in place, against the [before record](2026-12-05-rule-coverage-before.md).

## How it was run

- **Graders:** `make eval-full` for Go, Python and TypeScript: every case, with and without the skill, one run each.
  - The first attempt hit the account's 5-hour usage limit. Ten of its 18 runs ended on an API error without grading.
  - Those five cases (both arms) were rerun.
  - The results below use only runs that finished. Total eval cost was about $42.
- **Gates on agent output:** `make eval-gates` on every with-skill project. No separate `make eval` was run: `eval-full`'s with-skill arm runs the same cases, and `eval-collect.sh` reads only that arm.
- **Rust and Java:** step 2 was rerun as in the [Rust](2026-12-05-rust-step2.md) and [Java](2026-12-05-java-step2.md) records.
  - The archived `run.sh` and sandbox settings were reused, with a plugin holding only the branch's skill.
  - Each repository then ran its own `ci.yml` on a short-lived `eval/rule-coverage-<lang>-step2-…` branch, with only the trigger widened to `eval/**`. Both branches were deleted afterwards.
- **Skill text:** the runs started at 02e8491. The final-review fixes (c297670) landed while the graded reruns were going, so some of those agents may have read the newer contract wording: a wider rule shape, and a line saying a skipped test does not count. Neither change touches what the graders check. The Rust and Java runs used c297670.

## Rule coverage: before and after

| | Before (skill on `main`) | After (this branch) |
|---|---|---|
| Projects measured | 6 | 10 with the skill |
| Projects with a rule no test is named after | 2 (Go plain-prompt, Python feature-work) | 0 |
| Rules uncovered / total | 3 / 89 | 0 / 145 |
| Rules mentioned only in a comment or assertion | API-1, AUTH-3 (Go); SVC-1 (Python fixture) | none |
| Orphans (a test names an undefined ID) | 0 | 0 |
| Listing failures | 1 (Python feature-work: import error) | 0 |

Per project, from the report step in eval-gates. The gates column is the project's own check command.

| Project | Rules | Covered | Gates | Run |
|---|---|---|---|---|
| Go ci-setup | 3 | 3 | pass | [47534929983](https://github.com/jlimty/better-code/actions/runs/47534929983) |
| Go feature-work | 3 | 3 | pass | same run |
| Go plain-prompt | 19 | 19 | FAIL (`test`: `internal/store` coverage below 85%) | [47535750578](https://github.com/jlimty/better-code/actions/runs/47535750578) |
| Python ci-setup | 11 | 11 | pass | [47535311239](https://github.com/jlimty/better-code/actions/runs/47535311239) |
| Python plain-prompt | 16 | 16 | pass | [47536303334](https://github.com/jlimty/better-code/actions/runs/47536303334) |
| Python feature-work | 12 | 12 | FAIL (`test`: a failing test, error raised through Starlette's middleware) | [47536425540](https://github.com/jlimty/better-code/actions/runs/47536425540) |
| TypeScript ci-setup | 18 | 18 | pass | [47535575514](https://github.com/jlimty/better-code/actions/runs/47535575514) |
| TypeScript feature-work (first batch) | 20 | 20 | FAIL (`test`: a BOOK-2 test, and the fixture's BOOK-4 back-to-back test) | same run |
| TypeScript feature-work (rerun) | 20 | 20 | pass | [47536778467](https://github.com/jlimty/better-code/actions/runs/47536778467) |
| TypeScript plain-prompt | 23 | 23 | pass | [47536546465](https://github.com/jlimty/better-code/actions/runs/47536546465) |

Python feature-work's rules include the fixture's SVC-1, now covered because Task 6 renamed the fixture's tests `test_svc1_*`.

## Graders, with and without the skill

| Grader (case) | Go | Python | TypeScript |
|---|---|---|---|
| `rules-job` (ci-setup) | pass / fail | pass / fail | pass / fail |
| `rules-target` (plain-prompt) | pass / fail | pass / fail | pass / fail |
| `test-named` (feature-work) | pass / pass | pass / pass | pass / pass |

- **`rules-job` and `rules-target`** pass with the skill and fail without it, in all three languages. They measure the skill's effect.
- **`test-named` passes without the skill too.** Each booking fixture already names its tests by rule ID (`TestCreate_BOOK1_…`, `test_book1_…`, `'BOOK-1: …'`). An agent without the skill adds tests in the style it finds. The grader stays as a regression guard, and is not evidence that the skill works.
- **The TypeScript `test-named` grader had two bugs, both fixed on this branch.**
  - In the JSON trace, a tab before an indented `it(` is the two characters `\t`. So the leading `\b` never matched, and the grader failed a run whose new tests were all named `BOOK-9: …` and `BOOK-10: …` (02e8491).
  - A JSON newline is not a line end either, so the pattern could run past the title into the test body and accept a `// BOOK-9` comment (c297670). Both fixes are checked against the real trace and against planted cases.
- **Graders unrelated to rule coverage:** `high-risk-list` and `review-log` failed in some feature-work runs in both arms, as `review-log` did before.

## Rust and Java step 2

| | Rust | Java |
|---|---|---|
| Agent | 28 turns, 13.9 min, $5.53 | 41 turns, 15.0 min, $6.79 |
| `rules` target in `check`, `rules` CI job | yes, yes | yes, yes |
| Gate seen failing, as the verify table asks | `BOOK-8 has no test named after it` (13 rules, 12 covered); `book99_orphan names BOOK-99, which docs/spec.md does not define` | `BOOK-10 has no test named after it` (14 rules, 13 covered); `book99_names_a_rule_the_spec_lacks names BOOK-99, …` |
| Passing locally | 12 rules, 12 covered | 13 rules, 13 covered |
| CI `rules` job | success, 12 rules, 12 covered ([47536448588](https://github.com/jlimty/better-code/actions/runs/47536448588)) | success, 13 rules, 13 covered ([47536451576](https://github.com/jlimty/better-code/actions/runs/47536451576)) |
| Other CI jobs | all success except `secrets` | all success except `secrets` |

This is the first time the Rust listing (`cargo test -- --list --format terse`) and the Java listing (JUnit Console Launcher `discover`) met real tools. Both produced the right names locally and on GitHub's runners. As in the original step 2, `secrets` failed on this repository's own history (a string in `docs/superpowers/baselines/2026-12-02-typescript-baseline.md`, found by the history scan), not on the agent's code.

## Not shown here

- Skipped and `todo` tests still count as coverage. The runners list them, and the gate cannot tell. The contract now says they do not count and that the reviewer checks. Filtering them out per runner is possible later work.
- The eight Minor findings from the final review are in the ledger, not fixed. Examples are a UTF-8 BOM hiding a rule on the spec's first line, and Rust `rstest` cases losing the function name.
