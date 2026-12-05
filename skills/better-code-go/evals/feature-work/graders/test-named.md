---
type: regex
pattern: 'func Test\w*_BOOK_?[3-9]'
target: trace
---

A new test whose own name carries a new rule ID (BOOK-3 or later), such as `TestCreate_BOOK3_RejectsOverlap`. A comment naming the rule does not count.
