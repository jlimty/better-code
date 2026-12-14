---
type: regex
flags: m
pattern: '^(?!.*(?:node_modules|\.pnpm-store)/).*coverage-critical\.'
target: files
---

The critical-coverage gate: the script that measures the named critical modules is in the repository.
