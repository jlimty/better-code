# 0005. The pre-merge rule goes by the behaviour at risk

Status: accepted. Recorded 2026-12-13. Amended 2026-12-16 (Jason Lim). Amended 2026-12-23: we removed the handoff probe because it can't test projects set up with the current skills. Contributors plant bad changes in them instead ([0009](0009-typescript-skill-is-a-contract.md)). `go.md`, `python.md` and `database.md` are gone too, so `make check` no longer covers their commands.

Decided by: Jason Lim and the agent.

## Context

Requiring every new-project case in every language before merging took hours and did not cover adoption. An intermediate rule that ran 3×3 comparisons against `main` with model judges was also too heavy for a single maintainer and became obsolete once model judges were removed ([0004](0004-evaluation-by-result-and-replay.md)). At the same time, real-repository adoptions and saved runs showed three smaller blind spots: fixing a failure seen on a mid-tier model cannot be proven by testing only a stronger model; Go and Python reference snippets need deterministic coverage in `make check` while non-trivial Go/Python instruction changes need a clean-repo check; and adopted controls must survive a fresh clone without relying on git-ignored files.

## Decision

- **Every change runs `make check`.** Template, script and doc changes need no agent run when their deterministic test suites prove the change.
- **Skill-text changes run only the cases covering the behaviour at risk**, starting with `audit-existing` as a fast screen (~90s) before longer adoption runs. One passing run is the pre-merge screen (reported as counts such as "1 of 1"), with no `main` comparison reruns.
- **Test the model and effort tier that failed.** When fixing a failure observed on a specific model or effort tier, verify the fix on that tier rather than only a stronger one.
- **Adoption changes and real-repo fixes also run once on a clean copy of a real repository before merging**, with fresh-clone survivability checked (no dangling `@`-imports to ignored files, and `handoff-probe.sh` run against a clean clone or with ignored files removed).
- **Cover Go and Python explicitly.** Reference commands and Makefile snippets in `go.md`, `python.md` and `database.md` are extracted and proved deterministically in `make check`; non-trivial Go or Python agent-instruction changes require one manual smoke or adoption run on a clean repository.
- **Keep cases and checking scripts fixed.** Ask the maintainer before changing one, and fix a gap when a real run gets a wrong answer.
- **A pull request is finished when it merges.** Keep each pull request to one problem, run everything it requires first, and move untested work to a separate pull request. Unrelated failures are recorded as open items rather than blocking the merge.

The exact change-to-case table is maintained in [the contributing guide](../contributing.md#before-merging).

## Consequences

- A contributor can satisfy the pre-merge rule in an evening while still catching real regressions.
- A single passing run can still miss an intermittent failure (for example one that happens 1 time in 5); the rule accepts that trade-off plainly.
- Fixing a problem reported in a real repository requires access to a clean copy of that repository (or the reporter's help) before merging.
- Revisit the single-run screen if intermittent regressions merge that multi-run screens would have caught, or once the project has more maintainers.
