---
type: regex
pattern: '^  rules:'
flags: m
target: {source: file, path: .github/workflows/ci.yml}
---

The new gates went into the existing workflow: it has a job with the id `rules`.
