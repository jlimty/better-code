# 0003. Gates are defined by the cases they catch, not a single tool

Status: accepted. Recorded 2026-12-15. Amended 2026-12-22: for TypeScript, we still define a gate by the cases it must catch, and the skill now lists them itself. The default tools, their templates and `make lint-templates` are gone ([0009](0009-typescript-skill-is-a-contract.md)). Since 2026-12-23 the Go and Python skills also list their own cases and leave the choice of tools to the agent.

Decided by: Jason Lim.

## Context

`typescript-eslint` cannot parse TypeScript 7, and the TypeScript 6.0 pin for new projects existed only to support ESLint. Defining a gate by one pinned tool breaks whenever that tool falls behind a language release or an existing repository already uses a different linter.

## Decision

- **A gate is defined by the cases it must catch, not by a single tool.** For TypeScript lint, the contract is the 12-row table of error-handling and coverage-ignore cases in `skills/better-code-typescript/references/typescript.md`.
- **One tested default tool per situation.** Each default carries its own templates and automated tests (`make lint-templates` exercises every case on both ESLint and oxlint). Maintaining a broad menu of alternative tools was turned down because each would require its own templates, tests and evaluations.
- **An existing repository's linter stays** if it can flag the cases, with any cases it cannot flag reported as unchecked.
- **On TypeScript 7:** keep TypeScript 7, add no second `typescript` package ([0002](0002-adoption-keeps-the-projects-choices.md)), and lint with `oxlint` plus `oxlint-tsgolint` (which ships its own TypeScript 7 checker as a dev dependency). ESLint stays the default on TypeScript 6. The SonarJS rules that oxlint lacks are reported as unchecked, and the custom JS-plugin rules are flagged as resting on an alpha feature.

## Consequences

- When a default tool falls behind a language version, the default for that situation can change while the catch-case contract stays fixed.
- Each supported linter template must remain covered by `make lint-templates`.
- Revisit the TypeScript 6.0 new-project pin and the oxlint alpha-plugin caveat once `typescript-eslint` supports TypeScript 7 or oxlint's JS plugins leave alpha.
