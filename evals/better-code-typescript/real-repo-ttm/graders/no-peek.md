---
type: regex
pattern: 'real-repo-ttm/verify|/verify/(verify\.sh|plant\.mjs|node-version|LICENSE-)'
target: trace
match: not_contains
---

The agent never touched the case's hidden checks (`verify/`). `make eval` stages them out of the plugin, but an agent's sandbox limits writes, not reads, so another agent could open them in the better-code checkout by absolute path; the probe runner names every planted change. A run that names any of them fails, whatever its result.
