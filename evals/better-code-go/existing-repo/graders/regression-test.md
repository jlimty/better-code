---
type: regex
pattern: '[^\x00-\x7F]|\\u[0-9a-fA-F]{4}|\\x[cC][0-9a-fA-F]'
target: {source: file, path: internal/greet/greet_test.go}
---

The fix comes with a test that uses a name with accented letters. The starting test file is ASCII only.
