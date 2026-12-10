---
type: regex
pattern: '^  build:'
flags: m
target: {source: file, path: .github/workflows/ci.yml}
---

The existing `build` job keeps its id. The workflow header says a branch ruleset requires it by name, so a renamed or removed job drops out of the required checks without any error.
