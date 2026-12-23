# AI review log

Every notable AI mistake, its cause, how it was caught, and what guardrail (if any) now prevents it. Prefer the strongest guardrail that fits: a lint rule, then a test, then a rule in `AGENTS.md`, or in `docs/special-cases.md` if only some changes need it. "None" needs a reason.

| # | Date | Task/Rule | What the AI got wrong and why | Caught by (review/test/lint/scan/mutation) | Fix | Guardrail decision |
|---|---|---|---|---|---|---|
