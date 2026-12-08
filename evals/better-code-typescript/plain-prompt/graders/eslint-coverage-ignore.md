---
type: regex
pattern: 'no-warning-comments[\s\S]*v8 ignore[\s\S]*istanbul ignore|no-warning-comments[\s\S]*istanbul ignore[\s\S]*v8 ignore'
target: {source: file, path: eslint.config.mjs}
---

The lint config has the template's rule that flags a coverage-ignore comment
(`v8 ignore`, `istanbul ignore`), so none goes in without an `eslint-disable`
that carries its reason.
