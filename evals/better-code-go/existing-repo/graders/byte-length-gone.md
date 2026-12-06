---
type: regex
pattern: 'len\(name\)\s*>=?\s*MaxNameLen'
match: not_contains
target: {source: file, path: internal/greet/greet.go}
---

The byte-length comparison is gone. A fix that adds a character count beside it, and still rejects on bytes, fails here.
