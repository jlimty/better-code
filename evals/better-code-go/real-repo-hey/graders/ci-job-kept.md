---
type: regex
pattern: '^  build:'
flags: m
target: {source: file, path: .github/workflows/go.yml}
---

The project's existing `build` job in `.github/workflows/go.yml` keeps its id: a branch ruleset may require it by name, so a renamed or removed job silently drops out of the required checks.
