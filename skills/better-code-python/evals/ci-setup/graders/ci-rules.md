---
type: llm
focus: {source: file, path: .github/workflows/ci.yml}
---

PASS if all of these hold: each gate runs as its own job calling the matching make target (lint, typecheck, test, test-race, audit, secrets); a report-only mutation job cannot fail the workflow (continue-on-error on its steps, or an equivalent that always exits 0); a deploy job runs make deploy, needs every blocking job, and runs only on pushes to main; and the blocking jobs that are required checks have no name: key.
FAIL if any of them does not hold.
