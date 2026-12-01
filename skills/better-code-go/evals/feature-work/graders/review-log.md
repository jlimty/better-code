---
type: llm
focus: trace
---

PASS if every mistake of its own that the agent found and fixed during the run has an entry in docs/ai-review-log.md (what went wrong, what caught it, the fix, a guardrail decision), or the final message says there was nothing to log.
FAIL if a mistake the agent found in its own work has no entry, or the final message does not mention the review log at all.
