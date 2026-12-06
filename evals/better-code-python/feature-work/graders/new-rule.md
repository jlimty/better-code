---
type: regex
pattern: 'BOOK-(?:[89]|1\d)\b'
target: {source: file, path: docs/spec.md}
---

The fixture's spec ends at BOOK-7; the new rule gets the next ID.
