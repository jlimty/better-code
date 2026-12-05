---
type: regex
pattern: '\b(?:it|test)\(\s*\\?["''`][^\n]{0,120}?BOOK-(?:9|1\d)\b'
target: trace
---

A Vitest test whose own title names the new rule. A comment beside it does not
count. In the trace, file contents are JSON strings, so a quote may appear
escaped.
