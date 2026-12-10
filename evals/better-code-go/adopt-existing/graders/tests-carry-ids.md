---
type: regex
pattern: 'func Test\w*_[A-Z][A-Z0-9]*_?\d+(?:_\w*)?\('
target: {source: file, path: internal/greet/greet_test.go}
---

A test in the existing test file carries a rule ID in its own name (`TestGreet_NAME2_RejectsEmpty`). The starting tests carry none.
