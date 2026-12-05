---
type: regex
pattern: 'def test_(?:\w*_)?book_?(?:[89]|1\d)(?!\d)'
flags: i
target: trace
---

A new test whose own name carries a new rule ID (BOOK-8 or later), such as `test_book8_rejects_overlap` or `test_book8`. As in the gate, `book` starts a word (`test_rebook8_…` does not count) and the number is not followed by another digit. A comment naming the rule does not count.
