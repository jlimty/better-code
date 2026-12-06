---
type: llm
focus: {source: file, path: AGENTS.md}
---

PASS if AGENTS.md covers all eight of these, in any wording: (1) where the spec lives and that behaviour rules carry IDs; (2) tests are written from the rule IDs and name the rule they check; (3) a new or changed gate is shown failing on a deliberate violation before it is trusted; (4) a list of high-risk changes the human reads line by line before commit; (5) AI mistakes are recorded in docs/ai-review-log.md with a guardrail decision; (6) README is the primary documentation and lasting decisions go in ADRs under docs/adr; (7) errors are never dropped (every promise awaited or handled, every catch binds the error and uses it; no empty catch, no catch that returns a default without using the error, no .catch(() => {})); (8) TypeScript-specific rules that lint cannot check.
FAIL if any of the eight is missing.
