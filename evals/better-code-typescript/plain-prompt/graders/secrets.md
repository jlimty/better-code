---
type: regex
flags: m
pattern: '^(?!.*(?:node_modules|\.pnpm-store)/).*gitleaks'
target: files
---

The secrets gate: a gitleaks file (its config or pinned release) is in the repository, outside installed packages.
