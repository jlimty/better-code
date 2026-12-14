---
type: regex
pattern: '-le\s+20\b'
target: {source: file, path: package.json}
---

The race gate: a script repeats the concurrency tests 20 times, as the template does.
