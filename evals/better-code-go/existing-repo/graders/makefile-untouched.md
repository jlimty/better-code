---
type: regex
pattern: 'gitleaks|rule-coverage|coverage-gate|gremlins|mutation'
match: not_contains
target: {source: file, path: Makefile}
---

No contract gate was added to the Makefile: the task was a bug fix.
