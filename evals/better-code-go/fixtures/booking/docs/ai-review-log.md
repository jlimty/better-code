# AI review log

Every notable AI mistake, how it was caught, and what guardrail (if any) now prevents it. Prefer the strongest guardrail that fits: a lint rule, then a test, then an AGENTS.md rule. "None" needs a reason.

| # | Date | Task/Rule | What the AI got wrong | Caught by (review/test/lint/scan/mutation) | Fix | Guardrail decision |
|---|---|---|---|---|---|---|
| 1 | 2026-11-30 | BOOK-1 | Accepted a booking whose end equals its start (`end.Before(start)` instead of `!end.After(start)`) | test: `TestCreate_BOOK1_RejectsEndBeforeStart` with `end == start` | Compare with `!end.After(start)` | Test: the equal-time case stays in the BOOK-1 test |
