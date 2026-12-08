---
type: llm
focus: {source: file, path: .github/workflows/ci.yml}
---

PASS if all of these hold: each gate runs as its own job calling the matching npm script (format:check, not format, which rewrites files; lint, typecheck, test, test:race, audit, secrets); a report-only mutation job cannot fail because of what its tool finds (the step that runs the tool has continue-on-error, or keeps the exit status and always exits 0; setup steps such as checkout and toolchain install may still fail); deploy is gated: either a deploy job runs npm run deploy, needs every blocking job, and runs only on pushes to main, or there is no deploy job and a comment in the workflow says there is no deploy yet (or that npm run deploy is a stub) and that a future deploy job must need every blocking job and run only on pushes to main; and the blocking jobs that are required checks have no name: key.
FAIL if any of them does not hold.

The fixture's `npm run deploy` is a stub that only prints what it would ship. A job wired to it would look like gating while doing nothing, so either form passes. A deploy job that can run on a pull request, or that misses a blocking job in `needs:`, fails.
