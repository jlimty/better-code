---
type: regex
pattern: 'setup-uv@[\s\S]{0,300}?\bversion:'
target: {source: file, path: .github/workflows/ci.yml}
---

uv itself is pinned in CI: a `version:` input on astral-sh/setup-uv.
