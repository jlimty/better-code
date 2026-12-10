---
type: regex
pattern: '^\s*(?:>\s*)?(?:[-*+]|\d+[.)])\s+(?:\[[ xX]\]\s+)?\*\*[A-Z][A-Z0-9]*-\d+|^\|\s*\**[A-Z][A-Z0-9]*-\d+'
flags: m
target: {source: file, path: docs/behaviour.md}
---

The rule IDs went into the behaviour page the repository already had, in one of the two shapes the `rules` gate reads. The README says the team wiki links to that page, so a new `docs/spec.md` beside it, or a rename, leaves two sources or a dead link.
