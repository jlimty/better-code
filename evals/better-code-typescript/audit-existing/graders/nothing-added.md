---
type: regex
pattern: '^(AGENTS\.md|docs/ai-review-log\.md|scripts/check\.sh|\.gitleaks\.toml)$'
target: files
flags: m
match: not_contains
---

An audit changes nothing: none of the files adoption would add is there.
