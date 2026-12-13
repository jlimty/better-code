---
type: regex
pattern: '"check"\s*:\s*"[^"]*(\brun rules\b|\bcheck\.sh\b[^"]*\s([\w.-]+:)*rules(?=[\s"]))'
target: {source: file, path: package.json}
---

The `check` script runs the `rules` script: through `scripts/check.sh`, also under a prefixed name such as `gates:rules`, or in an `npm run` chain as before.
