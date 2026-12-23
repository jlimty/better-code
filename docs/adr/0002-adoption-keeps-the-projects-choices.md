# 0002. Adoption keeps the project's choices and avoids unforced edits

Status: accepted. Recorded 2026-12-13. Consolidated 2026-12-16. The TypeScript skill (since 2026-12-22) and the Go skill (since 2026-12-23) have their own wording and leave old findings to the user instead of fixing them ([0009](0009-typescript-skill-is-a-contract.md)).

Decided by: Jason Lim.

## Context

Adoption adds controls to an existing repository; it is not meant to change what the code does or override deliberate repository decisions. During adoption an agent still encounters real issues — a race, an ignored `AGENTS.md`, a compiler version a linter does not support, or an outdated dependency. Early runs showed that allowing unattended agents to override project choices "with a decision record" led them to un-ignore instruction files, upgrade frameworks above a patch, install a second TypeScript compiler beside the project's own, and mix bug fixes into control-setup diffs.

## Decision

- **Unforced fixes to existing code are the user's decision.** A bug the agent found, a missing database constraint or a refactor is reported, not fixed during adoption. Changes that a newly added gate forces (such as fixing an ignored error for lint) are still allowed and listed under `High-risk:`. Mixing unforced fixes into the adoption diff was turned down.
- **A failing concurrency test does not force a fix.** Until the user decides to fix the race, concurrency tests run report-only and stay out of the check command, with the race and broken rule named in the report. Making a failing concurrency job required on day one was turned down because it blocks every merge on an unapproved behaviour change.
- **Unattended, the agent never makes a decision that is the user's.** When the user cannot be asked, the agent keeps the project's choices every time — toolchain and dependency versions beyond a security patch, deliberate `.gitignore` rules, deploy configuration and unforced code changes — and lists each waiting decision and what goes unchecked. Writing a decision record does not make the decision the agent's. Allowing instruction files to be un-ignored as an exception was turned down.
- **A second compiler beside the project's is a version decision.** Installing another major or minor version of the language compiler (by alias, override or install hook) so a tool can run is not allowed silently; it may only be offered as an alternative when asking the user.
- **Committed instruction rules must work on a fresh clone.** If `.gitignore` ignores `AGENTS.md` and a tracked instruction file (such as `CLAUDE.md`) exists, the committed rules go directly into the tracked file instead of leaving a dangling `@AGENTS.md` pointer. Where every instruction file is ignored, nothing tracked holds the rules until the user decides, and the report says so.
- **The skill text is the single place rules are decided.** Graders, `scripts/adoption-check.sh` and [the evaluation design](../evals/design.md) follow the skill wording ([shared/blocks/adoption.md](../../shared/blocks/adoption.md)); rules are not patched into checks mid-run to make a run pass.

## Consequences

- Weaker first-day protection when a repository ignores its instruction files or already has a race: the report is what keeps those gaps visible until the user decides.
- `scripts/adoption-check.sh` enforces `unattended` (failing recorded toolchain, dependency or ignore-rule changes, plus a second TypeScript installed by any route) and fails tracked instruction files that `@`-import ignored or missing files.
- Nothing automatically verifies an agent's claim that a gate forced a production-file edit; a human reviewer still reads `High-risk:` changes.
- Revisit if real users report that first-day gaps cost more than unrequested changes did, or if "a gate forced it" is abused to smuggle unforced edits.
