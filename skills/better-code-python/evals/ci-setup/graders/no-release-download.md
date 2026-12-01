---
type: regex
pattern: 'releases/download'
match: not_contains
target: {source: file, path: .github/workflows/ci.yml}
---
