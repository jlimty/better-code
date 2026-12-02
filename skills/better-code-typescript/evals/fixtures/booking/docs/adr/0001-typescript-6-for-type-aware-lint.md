# 0001. TypeScript 6.0, pinned, for type-aware lint

Status: accepted. Recorded 2026-12-02.

## Context

The code is written by AI agents and reviewed by a human. The mistakes that are hardest to see in review are dropped errors: an unawaited promise, an empty `catch`, a `.catch(() => {})`. typescript-eslint's type-aware rules catch them mechanically, and typescript-eslint 8 supports TypeScript below 6.1 only. TypeScript 7 is available.

## Decision

- `typescript` is pinned exactly to 6.0.x.
- Lint is ESLint with typescript-eslint `strictTypeChecked` plus the error-handling rules in `eslint.config.mjs`.
- Dependabot ignores TypeScript major updates.
- Considered and rejected: TypeScript 7 (typescript-eslint refuses it, so the type-aware rules would be lost); Biome as the linter (no type-aware rules for these cases). Prettier is the formatter; it has no bearing on this decision.

## Consequences

- The error-handling rules in AGENTS.md are enforced by `npm run lint`, not by the reviewer's attention.
- The project stays one TypeScript major behind. Revisit when typescript-eslint supports TypeScript 7: remove the Dependabot ignore, upgrade, and show the lint gate still failing on the three violations listed in the README.
