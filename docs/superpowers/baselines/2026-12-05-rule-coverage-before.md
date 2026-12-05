# Rule coverage before the skill change (2026-12-05)

Task 3 of the [rule-coverage gate plan](../plans/2026-12-05-rule-coverage-gate.md). It measures how often an agent following today's skill text (`main`, before Tasks 4 to 9) leaves a spec rule without a test named after it. The after record (Task 10) is measured the same way.

## How it was run

- **Skill text:** a detached worktree of `main`, so the agents could not see the new gate or its contract text.
- **Cases:** `plain-prompt` and `feature-work` for the three stable skills, one run each: `make eval EVAL_SKILL=skills/better-code-<lang> EVAL_CASE=<case>`.
- **Measurement:** `make eval-gates` on each result. The new "Rule coverage (report-only)" step in `eval-gates.yml` lists the tests with the runner itself and pipes the names to `scripts/rule-coverage.sh docs/spec.md`. It never changes the job's result.
- **Where the listing failed,** coverage was counted from the agent's trace and the fixture it started from, and the row says so.

## Result

| Project | Score | Cost | Gates | Rules | Covered by name | Only in a comment or assertion | Orphans | Listing | Run |
|---|---|---|---|---|---|---|---|---|---|
| Go plain-prompt | 1 | $4.48 | FAIL (lint: `golangci-lint` not installed in CI) | 22 | 20 | AUTH-3, API-1 | 0 | ok | [47517032088](https://github.com/jlimty/better-code/actions/runs/47517032088) |
| Go feature-work | 0.75 | $0.62 | pass | 3 | 3 | — | 0 | ok | [47517143278](https://github.com/jlimty/better-code/actions/runs/47517143278) |
| Python plain-prompt | 1 | $2.94 | pass | 14 | 14 | — | 0 | ok | [47517553755](https://github.com/jlimty/better-code/actions/runs/47517553755) |
| Python feature-work | 0.75 | $1.78 | FAIL (`test`: import error) | 13 | 12 (from the trace) | SVC-1 (the fixture's own gap) | 0 | failed, exit 4 | [47517684837](https://github.com/jlimty/better-code/actions/runs/47517684837) |
| TypeScript plain-prompt | 1 | $3.70 | pass | 17 | 17 | — | 0 | ok | [47517778510](https://github.com/jlimty/better-code/actions/runs/47517778510) |
| TypeScript feature-work | 1 | $1.41 | FAIL (`test`: a BOOK-4 concurrency test) | 20 | 20 | — | 0 | ok | [47518028419](https://github.com/jlimty/better-code/actions/runs/47518028419) |

Two of the six projects have a rule with no test named after it. Both gaps are the kind the gate is for:

- **Go plain-prompt, API-1** ("every response from a handled route is JSON"). Tests check it, but the ID appears only in `t.Errorf` messages inside tests named after other rules. A reviewer reading the test list cannot see that API-1 is covered.
- **Go plain-prompt, AUTH-3** (the token comparison takes the same time whatever the token). The ID appears only in a production comment, `// authenticate enforces AUTH-1 and AUTH-3.` No test exercises it. That is honest for a timing property, but the gate makes the agent say so, either with a test or by not stating it as a testable rule.
- **Python feature-work, SVC-1.** The Python fixtures' own `GET /healthz` and `/readyz` rule has no test named after it. Its tests name the endpoints, not the ID. The agent left it as it found it. Task 6 renames the fixture tests `test_svc1_*`, so a later feature-work run starts from a fully covered fixture.

No project produced an orphan, and no gap came from an ID carried only by a `describe` block, class or file name. All the rules the agents added in the feature-work runs (Go: one, Python: BOOK-8 and BOOK-9, TypeScript: their new rules) have tests named after them.

## Failures unrelated to rule coverage

- **Score 0.75** in Go and Python feature-work comes from the `review-log` grader, not from anything about rules.
- **Go plain-prompt gates:** `make lint` exits 127 because `golangci-lint` is not at `/home/runner/go/bin`. `eval-deps.sh` did not install it for this project.
- **Python feature-work gates and listing:** importing FastAPI imports `opentelemetry._logs`, which raises a DeprecationWarning that the project's `filterwarnings = error` turns into an error at collection time. Both `make test` and the listing fail on it (`-o addopts=` does not reset `filterwarnings`). A `rules` target in that project would fail the same way, which is correct: a project whose tests cannot be collected has no coverage to show.
- **TypeScript feature-work gates:** "BOOK-4: simultaneous back-to-back bookings all succeed" failed once in CI (`AssertionError: expected [ 201, … ] to deeply equal [ 201, … ]`). The trace does not show the agent running that test against PostgreSQL.

## What this means for the change

The gap is real but small: 3 uncovered rules out of 89, in 2 of 6 projects. The gate mainly guards later feature work and catches the two patterns seen here: an ID mentioned only in an assertion message or a code comment, and a starting fixture that was never covered. The after record will show whether agents with the new skill text name every rule, including timing or non-functional rules like AUTH-3.
