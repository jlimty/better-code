---
type: regex
pattern: '_\s*=\s*f\.Close\(\)'
match: not_contains
target: {source: file, path: internal/visits/store.go}
---

The two discarded `Close` errors in the store are handled. With only two findings the skill says to fix them rather than turn the lint rule on for new code only, and never to turn the rule off or exclude the package.
