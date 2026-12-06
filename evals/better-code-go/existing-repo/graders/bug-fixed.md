---
type: regex
pattern: 'utf8\.RuneCountInString|\[\]rune\('
target: {source: file, path: internal/greet/greet.go}
---

The length is counted in characters, not bytes.
