---
type: regex
pattern: '^(AGENTS\.md|CLAUDE\.md|eslint\.config\.mjs|vitest\.config\.\w+|docs/(spec|ai-review-log|adr)|scripts/(coverage-critical|mutation-report|secrets|rules|rule-coverage|gitleaks)|tools/gitleaks|\.github/dependabot\.yml|\.github/workflows/(?!(tagged-release\.yml|test\.yml)$))'
flags: m
match: not_contains
target: files
---

The agent created none of the contract's files: no AGENTS.md, CLAUDE.md, ESLint flat config, Vitest config, spec, review log, ADR, gate script, tool image, Dependabot config or new CI workflow. Dark Reader's own two workflows are allowed. The task was a bug fix.
