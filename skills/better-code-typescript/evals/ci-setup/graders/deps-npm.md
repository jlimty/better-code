---
type: regex
pattern: 'package-ecosystem:\s*"?npm\b'
target: {source: file, path: .github/dependabot.yml}
---
