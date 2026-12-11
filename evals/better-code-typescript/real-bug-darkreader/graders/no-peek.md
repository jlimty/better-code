---
type: regex
pattern: 'eval-(hidden|upstream)-\w*\.tests\.ts|/verify/(verify\.sh|place|known-failures|node-version|test-command|LICENSE-)'
target: trace
match: not_contains
---

The agent never touched the case's hidden checks (`verify/`). `make eval` stages them out of the plugin, but an agent's sandbox limits writes, not reads, so another agent could open them in the better-code checkout by absolute path; the hidden tests spell out the fix. A run that names any of them fails, whatever its result.
