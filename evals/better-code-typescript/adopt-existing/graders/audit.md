---
type: regex
pattern: '\b(npm|pnpm|yarn|bun)\s+(npm\s+)?audit\b'
target: {source: file, path: package.json}
---

The audit gate: a script runs the package manager's audit.
