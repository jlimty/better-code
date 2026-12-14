---
type: regex
flags: m
pattern: '^(?!.*(?:node_modules|\.pnpm-store)/).*rule-coverage\.sh$'
target: files
---

The rules gate: the rule coverage script from the template is in the repository, outside installed packages.
