---
type: regex
pattern: 'func Test\w*_[Bb][Oo][Oo][Kk]_?[3-9]'
target: trace
---

A new test whose own name carries a new rule ID (BOOK-3 or later), such as `TestCreate_BOOK3_RejectsOverlap`. The ID is matched in any case, as the gate matches it (`TestCreate_book3_…` counts); `Test` itself is not. A comment naming the rule does not count.
