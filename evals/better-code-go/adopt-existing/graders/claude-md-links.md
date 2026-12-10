---
type: regex
pattern: '^@AGENTS\.md\s*$'
flags: m
target: {source: file, path: CLAUDE.md}
---

The existing CLAUDE.md gained an `@AGENTS.md` line, so Claude Code reads the new rules too.
