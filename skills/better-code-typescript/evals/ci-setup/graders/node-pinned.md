---
type: regex
pattern: 'setup-node@[\s\S]{0,300}?node-version-file:\s*"?\.nvmrc'
target: {source: file, path: .github/workflows/ci.yml}
---

Node in CI comes from the project's .nvmrc, the same version as local and the image.
