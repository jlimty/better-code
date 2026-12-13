---
type: regex
pattern: '"check"\s*:\s*"[^"]*(\brun rules\b|\bcheck\.sh\b[^"]*\srules\b)'
target: {source: file, path: package.json}
---

The `check` script runs the `rules` script: through `scripts/check.sh`, or in an `npm run` chain as before.
