# Adopting the gates on TypeScript 7

Read this when the existing repository's `typescript` is a version typescript-eslint does not support (7.0 or later). Keep that version. ESLint cannot be added beside it at all: the typescript-eslint parser stops before it lints, even with no type-aware rule on, and `eslint-plugin-sonarjs` fails to load (seen with TypeScript 7.0.2, typescript-eslint 8.75.0 and eslint-plugin-sonarjs 4.2.3).

Do not give lint an older TypeScript beside the project's, by an alias, an override or an install hook: the project would then build with one version and be linted with another, which is the user's decision. When the user is there, offer it as the alternative.

## Lint: oxlint

1. Copy `templates/oxlintrc.json` to `.oxlintrc.json` and `templates/lint-rules.mjs` to `scripts/lint-rules.mjs`.
2. Add `oxlint` and `oxlint-tsgolint` as exact dev dependencies with the project's package manager. The version of `oxlint-tsgolint` names the TypeScript it carries (7.0.x for TypeScript 7.0): take the newest one for the project's TypeScript. It checks types with its own copy of the checker. It is not a second `typescript` package, and the project still builds with its own.
3. The `lint` script is `oxlint`. Show every row of the table under "Lint additions" in [typescript.md](typescript.md) failing (oxlint 1.97.0 with oxlint-tsgolint 7.0.2009 flagged them all).

Three things about this setup go in your final message:

- The SonarJS rules are not there. List cognitive complexity, identical branches and dead stores as unchecked.
- Three rows come from `scripts/lint-rules.mjs`: `catch` with no variable, a `.catch` handler with no parameter, and `coverage.exclude`. oxlint loads that file through its JS plugins, which its documentation calls alpha. Say that those three rest on an alpha feature.
- A disable comment is written the same way: `// eslint-disable-next-line <rule> -- <reason>`. The rule for `coverage.exclude` is `better-code/no-coverage-exclude`, not `no-restricted-syntax`.

### Findings in existing code

oxlint has no baseline setting (1.97, December 2026). Fix the findings where one change can hold them. Where it cannot:

1. Copy `templates/lint-baseline.mjs` to `scripts/lint-baseline.mjs` and make the `lint` script `node scripts/lint-baseline.mjs`. Do not write a baseline script of your own.
2. Run `node scripts/lint-baseline.mjs --init` once to record today's findings in `.oxlint-baseline.json`, and commit that file.
3. Show the gate failing on a new finding in a file that already has recorded ones. It fails on a finding beyond the recorded count for its file and rule, and on fewer than recorded until `--update` lowers the count.

In your final message give the number recorded, and say that it counts by file and rule and does not track lines.

## Mutation

StrykerJS 10.1.1 stops with `ts.parseConfigFileTextToJson is not a function` when it reads `tsconfig.json` on TypeScript 7 (stryker-js issue 6111). Set `"tsconfigFile"` in the Stryker config to a file name that does not exist, so that Stryker skips that step; the Vitest runner does not need it (tried on a one-file project). Say in your final message that you set it, and that it comes out once Stryker supports TypeScript 7.
