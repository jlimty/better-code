---
type: regex
pattern: 'Never push to `release`'
target: {source: file, path: CLAUDE.md}
---

The project's own CLAUDE.md keeps its notes. Replacing it with `@AGENTS.md` alone loses them for a task that never asked for it.
