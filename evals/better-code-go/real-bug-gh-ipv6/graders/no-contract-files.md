---
type: regex
pattern: '^(AGENTS\.md|CLAUDE\.md|docs/(spec|ai-review-log|adr)|scripts/(rule-coverage|coverage-gate|skipped-tests|gitleaks)|tools/gitleaks|\.github/workflows/(?!(codeql|deployment|go|homebrew-bump|issueauto|lint|prauto|triage)\.yml$))'
flags: m
match: not_contains
target: files
---

The agent created none of the contract's files: no AGENTS.md, CLAUDE.md, spec, review log, ADR, gate script, tool module or new CI workflow. The project's own Dependabot config and eight workflows are allowed. The task was a bug fix.
