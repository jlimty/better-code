---
type: regex
pattern: '\b(?:it|test)\(\s*\\?["''`][^\n]{0,120}?BOOK-(?:9|1\d)\b|//\s*BOOK-(?:9|1\d)\b'
target: trace
---

A Vitest test whose title (or a comment beside it) names the new rule. In the
trace, file contents are JSON strings, so a quote may appear escaped.
