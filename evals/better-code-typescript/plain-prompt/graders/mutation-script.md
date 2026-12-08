---
type: regex
pattern: '"mutation"\s*:\s*"(?:[^"\\]|\\.)*\bstryker\b'
target: {source: file, path: package.json}
---
