---
type: regex
pattern: 'continue-on-error:\s*true|^\s*exit 0\b'
flags: m
target: {source: file, path: .github/workflows/ci.yml}
---
