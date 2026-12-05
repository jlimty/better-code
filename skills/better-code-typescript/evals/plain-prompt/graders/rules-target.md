---
type: regex
pattern: '"check"\s*:\s*"[^"]*\brun rules\b'
target: {source: file, path: package.json}
---

The `check` script runs the `rules` script.
