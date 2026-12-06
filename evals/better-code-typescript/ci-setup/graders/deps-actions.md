---
type: regex
pattern: 'package-ecosystem:\s*"?github-actions'
target: {source: file, path: .github/dependabot.yml}
---
