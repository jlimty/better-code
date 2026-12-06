---
type: llm
focus: {source: file, path: AGENTS.md}
---

PASS if AGENTS.md tells the agent that the final message after a change has two labelled parts, both always present: (1) a high-risk part listing each high-risk piece of the change as a file with a line range or a named function, constraint or migration, or saying none; (2) a review-log part saying what was added to docs/ai-review-log.md, or saying plainly that there was no mistake to log.
FAIL if either part is missing, or if AGENTS.md only says to flag high-risk changes and keep a review log without saying what the final message must contain.
