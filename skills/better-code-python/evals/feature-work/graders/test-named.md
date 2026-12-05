---
type: regex
pattern: 'def test_\w*book_?(?:[89]|1\d)_'
flags: i
target: trace
---

A new test whose own name carries a new rule ID (BOOK-8 or later), such as `test_book8_rejects_overlap`. A comment naming the rule does not count.
