---
type: regex
pattern: 'CatchClause\[param=null\]'
target: {source: file, path: eslint.config.mjs}
---

The error-handling gate: the lint config has the template's rule against a catch that cannot use its error.
