---
type: regex
pattern: '^#[^\n]*[Rr]equired[^\n]*(\n#[^\n]*)*\bsecrets\b'
flags: m
target: {source: file, path: .github/workflows/ci.yml}
---

A comment block in the workflow header that mentions required checks and names
the `secrets` job id. Only ci.yml is checked: SKILL.md allows the list in
AGENTS.md instead, but references/ci-cd.md tells the agent to put it at the top
of the workflow.
