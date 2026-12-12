---
type: regex
pattern: '^(?:check:|CHECK_GATES[ \t]*[:?]?=)[^\n]*\brules\b'
flags: m
target: {source: file, path: Makefile}
---

The `check` target runs `rules`: as a prerequisite, or in the `CHECK_GATES` list its recipe loops over.
