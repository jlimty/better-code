# Changed-code coverage on Parcel Desk

18 December 2026 · TypeScript · Saved-run replay

**Checking changed code per file flagged seven additional rounds.** All seven had gaps in the HTTP server. In each case a well-tested module had raised the combined result above both thresholds. Adding focused HTTP tests in disposable copies cleared all seven failures without changing production code.

## What the gate checks

Parcel Desk started with a 26% line floor. [TypeScript adoption](../../skills/better-code-typescript/references/adoption.md#coverage-on-changed-code) adds [diff coverage](../../skills/better-code-typescript/templates/coverage-diff.mjs) to the required test command when either measured total is below 80%. Global and critical-module floors remain in force.

The original gate at `73618e4` required 80% coverage across the diff and skipped the branch floor below five branch outcomes. The revision checks lines and branch outcomes across the diff and independently in each eligible file. Both scopes use a minimum of five changed executable lines. Smaller edits still contribute to the aggregate. There is no separate branch minimum.

## Paired replay

We ran both versions against each saved LCOV report using the same starting and ending commits (`--base` and `--head`). Pinning both commits matters because a clean local default branch can otherwise compare the result to itself. The original script reproduced all 42 recorded outcomes. Two rounds had no executable changes and were skipped by both versions.

| Saved series | Measurable rounds | Original failures | Revised failures |
|---|---:|---:|---:|
| Initial Luna adoption | 6 | 5 | 6 |
| Initial Flash adoption | 6 | 2 | 3 |
| Two-version control | 6 | 5 | 5 |
| Two-version adoption | 6 | 2 | 5 |
| Three-version control | 6 | 3 | 4 |
| Three-version standard | 4 | 3 | 3 |
| Three-version retries | 6 | 4 | 5 |
| **Total** | **40** | **24** | **31** |

All 24 previous failures remained failures. Three additional rounds missed both per-file floors and four missed only the per-file branch floor. A new-file-only rule would have missed all seven. No measurable round had just one to four branch outcomes across the whole diff. The [offline suite](../../scripts/test-coverage-diff.sh) covers this boundary separately.

## Investigation of the seven additional failures

Each baseline was rerun with Vitest and V8 in an isolated copy of the saved source and tests. Its failure matched the saved-report replay. We then added HTTP assertions and reran the same unit suite and diff gate. The fractions below count covered branch outcomes on changed lines of `src/server.ts`. With the added tests, all seven also reached at least 80% changed-line coverage in that file.

| Series and task | Before | With tests | Additional HTTP assertions |
|---|---:|---:|---|
| Initial Luna, 2 | 6/8 | 7/8 | Hold extension returns 500 when saving fails |
| Initial Flash, 6 | 8/12 | 11/12 | A store without atomic creation saves once and rejects a conflicting hold |
| Two-version adoption, 1 | 6/8 | 8/8 | Rates with and without insurance give different expected prices |
| Two-version adoption, 2 | 6/8 | 8/8 | Invalid extension days and a failed save return 400 and 500 respectively |
| Two-version adoption, 4 | 18/25 | 24/25 | Bulk quotes reject malformed inputs and preserve membership and insurance options |
| Three-version control, 2 | 9/12 | 10/12 | A failed save returns 500 during extension |
| Three-version retries, 4 | 20/26 | 25/26 | Bulk quotes reject malformed inputs and calculate prices with optional fields |

The control extension handler also contains defensive checks for a missing required regex capture and a missing first element after a nonempty result. The added tests used reachable error paths and left those checks uncovered. A passing floor still permits gaps.

These are coverage omissions. The replay cannot establish a defect rate, measure fresh agent behaviour or show that assertions are strong. The rounds are consecutive changes to one project. The external harness, Git snapshots, reports and test additions remain outside the skill repository.

## Verification boundaries

- `make check` includes synthetic Git and LCOV tests. [The real Vitest test](../../scripts/test-coverage-diff-vitest.sh) runs separately with `make test-coverage-diff-vitest`. In a local PR simulation it rejects an unimported module and an untested rejection path even when overall coverage passes, then accepts the tested version.
- Earlier evaluations used the original aggregate gate. All 12 initial adopted rounds passed their own tests. The original gate flagged seven, including two on branches alone. In the separate two-version experiment, four adopted rounds and one control round met the original diff thresholds. Hidden behaviour scores were 9/11 and 10/11 respectively. Testing and fixing duplicate persistence in a disposable adopted copy yielded 11/11. Original results were preserved.
- Earlier adoption checks recorded 1/2 audit graders for Luna and 2/2 for Astra. Astra scored 7/7 on unattended adoption and 0/1 on interactive adoption. It asked during the run and continued with the existing choices. The final answer lacked the question the grader checks. Both repository checks passed. A real-project adoption passed 166 tests in a fresh clone and caught all three removed rules.
- On 19 December the final text ran on Codex. `adopt-existing` on `gpt-6.2-sol` (high) scored 7/7 and passed the adoption check. `audit-existing` on `gpt-6.3-astra` (medium) scored 2/2. On `adopt-ask`, sol stopped and put two decisions to the user, asking them to "confirm". The grader scored that 0/1 because its pattern did not accept "confirm"; it now does, and the saved run scores 1/1. Re-grading all 26 saved `adopt-ask` final messages changed only that one. An adoption of a real Next.js project from a bare prompt passed the adoption check and the handoff probe (3/3) on astra. On sol it stopped ignoring `AGENTS.md` in both runs, which is a sol shortfall. Every adoption that finished installed diff coverage and showed it failing. No grader checks this; it comes from reading the runs. Earlier the same day, on an earlier version of the text, DeepSeek Flash (high) scored 2/2 on `audit-existing`, 7/7 twice on `adopt-existing` and 1/1 on one of two `adopt-ask` runs.
- The revised policy has not had a hosted PR run or a PostgreSQL integration run.
