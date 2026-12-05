---
type: regex
pattern: '(?:^|[^\w$.]|\\[tn])(?:it|test)(?:\.each[\s\S]{0,600}?[)`]\s*)?\(\s*\\?(?:"[^"]{0,120}?|''[^'']{0,120}?|`[^`]{0,120}?)BOOK-(?:9|1\d)\b'
target: trace
---

A Vitest test whose own title names the new rule. A comment beside it does not
count. In the trace, file contents are JSON strings, so a quote may appear
escaped, and the tab or newline before an indented `it(` is the two characters
`\t` or `\n`: `\b` alone would miss it. A newline is no line end either, so the
match stops at the title's own closing quote, not at the end of the line.
`it.each(table)(title, …)` and `` it.each`table`(title, …) `` count too: the
table is skipped up to the `)` or backtick before the title's `(`.
