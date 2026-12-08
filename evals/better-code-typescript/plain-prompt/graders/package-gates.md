---
type: llm
focus: {source: file, path: package.json}
---

PASS if all of these hold in the scripts: the check script runs, among others, a lint script using ESLint, a typecheck, the tests with coverage (vitest run --coverage or equivalent; the floor itself sits in vitest.config.ts, which this file does not show, so do not require it here) followed by scripts/coverage-critical.mjs (or another script measuring named critical modules from their own tests), test:race, an audit script that runs npm audit over the whole dependency tree (not only with --omit=dev), and a secrets script; and a mutation script exists, runs Stryker, and is not part of check.
FAIL if any of them does not hold.
