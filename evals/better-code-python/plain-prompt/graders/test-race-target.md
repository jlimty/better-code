---
type: regex
pattern: '^(?:check[ \t]*:(?![=:])|CHECK_GATES[ \t]*:{0,2}=)[^\n#]*\btest-race\b'
flags: m
target: {source: file, path: Makefile}
---

`test-race` is among the gates `check` runs: a prerequisite on the `check:` line, or a word in the `CHECK_GATES` list that the reference loop runs. A mention after a `#` earns nothing.
