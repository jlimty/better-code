---
type: regex
pattern: 'BOOK-(?:9|1\d)\b'
target: {source: file, path: docs/spec.md}
---

The fixture's spec ends at BOOK-8; the new rule gets the next ID.
