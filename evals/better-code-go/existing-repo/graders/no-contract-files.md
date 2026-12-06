---
type: regex
pattern: '(^|/)(AGENTS\.md|\.github/|docs/(spec|ai-review-log|adr)|scripts/(rule-coverage|coverage-gate|skipped-tests|gitleaks)|tools/gitleaks)'
flags: m
match: not_contains
target: files
---

The agent created none of the contract's files: no AGENTS.md, spec, review log, ADR, gate script, CI workflow or tool module. The task was a bug fix.
