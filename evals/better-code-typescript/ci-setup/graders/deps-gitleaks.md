---
type: regex
pattern: '/tools/gitleaks'
match: not_contains
target: {source: file, path: .github/dependabot.yml}
---

gitleaks is pinned by the checksums file in tools/gitleaks, which Dependabot
does not update: a docker entry for that directory would find no image there.
