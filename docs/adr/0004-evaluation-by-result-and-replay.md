# 0004. We judge a run by the project it leaves behind

Status: accepted. Recorded 2026-12-13. Updated 2026-12-23.

Decided by: the maintainer and the agent.

## Context

Comparing files with the starting commit shows whether the agent kept the project's choices.

## Decision

- Use real repositories to find problems. Use evaluations to check fixes and spot unwanted changes.
- Run every agent through `make eval-agent` in a Git repository. Each agent has a script that sets its command and network access.
- Grade files with scripts. For `adopt-ask`, also check the last message. No model grades the work.
- Use the same [adoption check](../evals/design.md#the-adoption-check) on real repositories without running project code.
- Test each project's checks by hand with [bad and harmless changes](../contributing.md#plant-bad-changes).
- Test the evaluation scripts with `make check` without an agent.

## Consequences

Even when a run passes, [check the session log](../evals/design.md#known-limits) to see whether the agent loaded the skill.
