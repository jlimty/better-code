---
type: llm
focus: {source: file, path: Makefile}
---

PASS if all of these hold: the secrets target runs gitleaks over both git history and the working tree; an audit target runs pip-audit and is part of check; the test target runs the tests with coverage (the total floor itself may sit in pyproject.toml, as fail_under, which this file does not show, so do not require it here) and then a stricter bar for named critical modules, each measured from its own tests only (for example by running scripts/coverage_critical.py); and a mutation target exists, runs mutmut, and is not a prerequisite of check.
FAIL if any of them does not hold.
