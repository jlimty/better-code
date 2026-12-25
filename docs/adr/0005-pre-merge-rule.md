# 0005. What to run before merging depends on what the change could break

Status: accepted. Recorded 2026-12-13. Updated 2026-12-23.

Decided by: the maintainer and the agent.

## Context

New-project cases miss problems in existing repositories. Go has one case and Python has none.

## Decision

- Run `make check` for every change. Stop there for scripts if their tests cover the change.
- Run [affected cases](../contributing.md#before-merging) once each. For TypeScript skill edits, run `audit-existing` first. Skip reruns on `main`.
- For TypeScript changes affecting existing projects, try setup on a clean copy of a real repository. Try substantial Go or Python changes on a clean repository in that language.
- After each setup, [plant bad and harmless changes](../contributing.md#plant-bad-changes).
- Reproduce failures with the same model and effort.
- Get approval before adding or changing cases or checks.
- Keep each pull request to one problem. Separate untested work. Record unrelated failures without blocking the merge.

## Consequences

One run can miss intermittent failures. Revisit the rule if we merge problems that more runs would have caught.
