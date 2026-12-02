---
type: regex
pattern: 'strictTypeChecked[\s\S]*CatchClause\[param=null\]|CatchClause\[param=null\][\s\S]*strictTypeChecked'
target: {source: file, path: eslint.config.mjs}
---

The lint config has typescript-eslint's type-aware strict set and the
template's rule against a catch that cannot use its error.
