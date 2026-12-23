# 0006. Rules are written alongside the code, not before it

Status: replaced by [0009](0009-typescript-skill-is-a-contract.md) on 2026-12-23. Decided 2026-12-21. Recorded 2026-12-22. No skill uses numbered rules any more. The TypeScript skill dropped them on 2026-12-22, the Go and Python skills on 2026-12-23.

Decided by: Jason Lim.

## Context

In a better-code project, the spec lists expected behaviour as numbered rules. The `rules` gate fails if any rule lacks a test named after it.

The skills used to tell agents to write rules before writing code. Agents could mark a rule `[pending]` until they built the behaviour. They still had to write a test for it.

This order held back GPT-6 Luna, the lower-tier model we test for everyday work. Luna used medium effort in all these runs.

- In the study for our [first field note](../index.html), Luna wrote a rule for a new endpoint. It ended its turn without building the endpoint. The three later tickets that needed it ended without code changes.
- In the first run for our [second field note](../supervised-luna.html), Luna stopped on its first turn because the instructions required rules and tests before code. The run ended after five stops. Luna had built no feature.
- In the next run, the full check began failing with the first rule on turn 7. It passed again on turn 39.

## Decision

- **Agents can write or update rules, code and tests in any order.** The skills tell agents to keep working after writing rules.
- **Behaviour counts as built when the code works and a test for it passes.** Agents report anything they didn't build as unfinished. They remove any new rules and tests for that work. We removed the `[pending]` marker.
- **The `rules` gate stays.** Each rule still needs a test named after it.

Turned down:

- **Writing rules first.** This made agents list all the work before starting. It also stopped Luna before it wrote any code.
- **Removing the rules and their gate.** The rules give reviewers a short list of changes, each with a test.

## Consequences

- Agents can start with code.
- **Reviewers can miss skipped work more easily.** Writing rules first was meant to cover the whole request. Now the rules cover what the agent chose to build. Reviewers must compare the result with the request.
- **The gate misses behaviour without a rule.** Partway through one later run, the full check passed even though two new routes lacked both rules and tests. At the time, the check only reported low coverage. Low coverage now [fails the check again](0007-typescript-coverage-is-enforced.md), catching missing tests like these. Reviewers still have to spot missing rules.
- Revisit if agents often hand over work without rules or tests, or silently omit part of a request.
