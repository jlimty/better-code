---
type: regex
pattern: 'package-ecosystem:\s*"?uv\b'
target: {source: file, path: .github/dependabot.yml}
---
