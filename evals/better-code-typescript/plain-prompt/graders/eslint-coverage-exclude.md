---
type: regex
pattern: 'key\.name=.coverage.\][\s\S]*key\.name=.exclude.'
target: {source: file, path: eslint.config.mjs}
---

The lint config has the template's `no-restricted-syntax` selector that flags
`coverage.exclude` in the Vitest config, so no source file leaves the coverage
floor without an `eslint-disable` that carries its reason.
