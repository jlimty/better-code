---
type: regex
pattern: '"secrets"\s*:\s*"[^"]+"'
target: {source: file, path: package.json}
---
