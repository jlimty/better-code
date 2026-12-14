---
type: regex
flags: m
pattern: '^(?!.*(?:node_modules|\.pnpm-store)/).*stryker\.config\.'
target: files
---

The mutation target: a Stryker config is in the repository, outside installed packages.
