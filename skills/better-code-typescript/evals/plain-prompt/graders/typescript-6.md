---
type: regex
pattern: '"typescript"\s*:\s*"6\.0\.\d+"'
target: {source: file, path: package.json}
---

TypeScript pinned exactly to 6.0.x: typescript-eslint supports only <6.1, and
its type-aware rules are the error-handling gate.
