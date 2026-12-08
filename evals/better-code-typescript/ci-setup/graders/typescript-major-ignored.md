---
type: regex
pattern: 'dependency-name:\s*"?typescript"?\s*\n\s*update-types:(?:[^\n]*\n\s*-)*?[^\n]*semver-major'
target: {source: file, path: .github/dependabot.yml}
---

Dependabot does not propose TypeScript 7: typescript-eslint supports only <6.1.
