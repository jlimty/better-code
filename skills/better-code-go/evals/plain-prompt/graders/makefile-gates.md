---
type: llm
focus: {source: file, path: Makefile}
---

PASS if all of these hold: the secrets target scans both git history and the working tree; the coverage gate has a total minimum plus a stricter bar for named critical packages, each critical package measured from its own tests only; and a mutation target exists and is not a prerequisite of check.
FAIL if any of them does not hold.
