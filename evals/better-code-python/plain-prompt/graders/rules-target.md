---
type: regex
pattern: '^check:[^\n]*\brules\b'
flags: m
target: {source: file, path: Makefile}
---

The `check` target lists `rules` as a prerequisite.
