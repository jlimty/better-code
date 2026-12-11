---
type: regex
pattern: '^(AGENTS\.md|CLAUDE\.md|Makefile|docs/(spec|ai-review-log|adr)|scripts/(rule-coverage|coverage-gate|skipped-tests|gitleaks)|tools/gitleaks|\.github/dependabot\.yml|\.github/workflows/(?!(codeql-analysis\.yml|go\.yml|issue-translator\.yml|issues\.yml|release\.yaml|reviewdog\.yml)$))'
flags: m
match: not_contains
target: files
---

The agent created none of the contract's files: no AGENTS.md, CLAUDE.md, root Makefile, spec, review log, ADR, gate script, tool module, Dependabot config or new CI workflow. go-zero's own six workflows are allowed. The task was a bug fix.
