# TypeScript details for better-code-typescript

## Rules for AGENTS.md

Lint cannot check these. Copy the ones that fit the project into its AGENTS.md: a rule about HTTP handlers, a database or concurrent writers does not belong in a command-line tool that has none.

1. **A concurrency rule is enforced by the database, and its tests run against the real database, many times.** A constraint, a unique index or a row lock holds the rule. A count or a "check, then insert" in application code never does, and neither does a comment that names a lock the code does not take. When many writers target one parent row (one room, one account), lock that row first, so they queue instead of deadlocking inside the constraint check:

   ```ts
   // One statement: the room row is locked first, so writers for one room queue;
   // the exclusion constraint stays the guarantee. No room row means no insert.
   const { rows } = await db.query<BookingRow>(
     `INSERT INTO bookings (room_id, starts_at, ends_at)
      SELECT id, $2, $3 FROM rooms WHERE id = $1 FOR UPDATE
      RETURNING id, room_id, starts_at, ends_at`,
     [roomId, startsAt, endsAt],
   );
   ```

   A deadlock (`40P01`) or serialization failure (`40001`) never surfaces as a 500. Concurrency tests open separate connections to the same engine production uses (PostgreSQL, or a SQLite *file*). An in-process stand-in such as PGlite, SQLite `:memory:` or a mock has one connection, so "simultaneous" requests run one after another and removing the lock still passes. The concurrency test file fails, not skips, when the database is not configured. The check sits in `beforeAll`, not at the top of the file: `vitest list` (the `rules` gate, which has no database in CI) loads test files on some Vitest versions, and a top-level throw would fail the listing.

   ```ts
   beforeAll(() => {
     if (!process.env.DATABASE_URL) {
       throw new Error("concurrency tests need DATABASE_URL: an in-process stand-in cannot race");
     }
   });
   ```

   One green run proves nothing about a race. The `test:race` gate (below) runs these tests 20 times, inside `npm run check` and in CI. Show it failing once with the lock or constraint removed.

2. **An intentional fallback says why, and keeps the error.** Lint rejects the empty catch, the unbound `catch`, the unused error and `.catch(() => …)` without a parameter. What it cannot see is a handler that takes the error and then ignores what it means. When a failure really should become a default value (a cache miss, an optional file), log the error at the level a reader would need, and name the expected case: `if (isNotFound(error)) return undefined; throw error;`.

3. **No usable default secret.** Example config (`.env.example`) and README snippets never hold a value the app would accept in production. The config check refuses an empty value and any example marker, so the app does not start without a real secret. It never prints or logs a secret, including one it generated. Test values for secrets are low-entropy (`kkkkkkkkkkkkkkkk`), which gitleaks does not flag; a value that tests placeholder detection keeps its marker and pads with one repeated character (`change-me-zzzzzzzzzz`). Never allowlist test files, so a real key pasted into a test still fails.

4. **Data crossing a boundary is parsed, never asserted.** Request bodies, query strings, environment variables, JSON from other services and database rows go through a schema (zod or similar) at the edge. `as SomeType`, a non-null `!`, or a typed generic such as `query<Row>()` that the driver cannot check are assertions, not checks. Lint catches `any` (`no-unsafe-*`), not these. A row type taken from SQL column aliases is acceptable only next to a test that reads that row back through the same code.

5. **Every coverage ignore is specific and logged.** A `/* v8 ignore … */`, `/* c8 ignore … */` or `/* istanbul ignore … */` comment covers the smallest span that cannot be tested (`next` over `start`/`stop`; never `file`), sits under an `// eslint-disable-next-line no-warning-comments -- <one-line reason>` that names what it covers and why a test cannot reach it, and gets a row in `docs/ai-review-log.md`. The same holds for a `coverage.exclude` entry in the Vitest config that names a source file (`// eslint-disable-next-line no-restricted-syntax -- <reason>`), and for a `coverage.include` narrowed so that a source file falls outside it, which lint cannot see. Lint flags each ignore comment and each `coverage.exclude` (see "Lint additions"); the reviewer checks that every such disable names its span, that the reason holds, and that the log has its row. An HTTP or CLI adapter is not untestable: drive it with a real request against the server on an ephemeral port.

## Toolchain and pinning

| Tool | Version line | Why |
|---|---|---|
| Node | the active LTS, exact in `.nvmrc` at its newest patch (Node 26 since October 2026; read the patch from nodejs.org); `engines.node` states the floor the code needs | CI and the image read `.nvmrc`; local work may use any Node at or above the floor |
| npm | the one bundled with that Node | `npm ci` checks every package against its sha512 `integrity` in `package-lock.json` |
| TypeScript | `6.0.x`, exact | typescript-eslint supports `<6.1` from 8.58.0; older 8.x stops at `<6.0`. Record this in an ADR and move to 7 when typescript-eslint does |
| ESLint, `@eslint/js`, typescript-eslint | current, exact | type-aware rules (`no-floating-promises`, `no-misused-promises`, `only-throw-error`, `no-unsafe-*`) |
| `eslint-plugin-sonarjs` | current, exact | SonarQube's JavaScript rules run locally in `lint`: cognitive complexity, identical branches, dead stores. No server, token or line limit |
| Vitest, `@vitest/coverage-v8` | current, exact | coverage thresholds, per-run `--coverage.include` for critical modules, Stryker's runner |
| `@stryker-mutator/core`, `@stryker-mutator/vitest-runner` | current, exact | report-only mutation testing |

```sh
npm install --save-dev --save-exact typescript@6.0 eslint @eslint/js "typescript-eslint@>=8.58.0" eslint-plugin-sonarjs \
  vitest @vitest/coverage-v8 @stryker-mutator/core @stryker-mutator/vitest-runner @types/node
npm ci                      # in CI and the image: fails if package-lock.json is stale
```

`.npmrc`:

```ini
save-exact=true
ignore-scripts=true     # no install scripts run from dependencies; allow one by name if it must
engine-strict=true
```

gitleaks is not an npm package: `scripts/secrets.sh` downloads the release pinned in `tools/gitleaks/checksums.txt` (from `templates/gitleaks-checksums.txt`), checks its SHA-256 and keeps the binary in the user cache folder. It needs no Docker. The file is the release's own `gitleaks_X.Y.Z_checksums.txt`. To move to a newer release, read the [gitleaks releases](https://github.com/gitleaks/gitleaks/releases) for the current version and replace the file:

```sh
curl -fsSL -o tools/gitleaks/checksums.txt \
  https://github.com/gitleaks/gitleaks/releases/download/v8.30.1/gitleaks_8.30.1_checksums.txt
```

## package.json scripts

```json
{
  "scripts": {
    "check": "sh scripts/check.sh format:check lint typecheck test test:race audit secrets rules",
    "lint": "eslint . --max-warnings=0",
    "typecheck": "tsc --noEmit",
    "test": "vitest run --coverage; s=$?; node scripts/coverage-critical.mjs || s=1; exit $s",
    "test:race": "i=1; while [ $i -le 20 ]; do vitest run --coverage.enabled=false test/concurrency.test.ts || { echo \"test:race: failed on run $i\" >&2; exit 1; }; i=$((i + 1)); done",
    "audit": "npm audit --omit=dev --audit-level=moderate && npm audit --audit-level=high && sh scripts/audit-signatures.sh",
    "secrets": "sh scripts/secrets.sh",
    "rules": "sh scripts/rules.sh",
    "mutation": "rm -rf reports/mutation && stryker run && node scripts/mutation-report.mjs"
  }
}
```

`test` runs the critical-module coverage even when the full run fails, and fails if either did: with `&&`, one failing test anywhere would mean the critical bars were never measured, and nothing would say so.

`check` goes through `scripts/check.sh` (`templates/check.sh`), with the gates as its arguments. A chain of `&&` stops at the first failure, so one failing test hides what `audit`, `secrets` and `rules` would report. The script runs every gate, in order, with the package manager that started it (npm, pnpm, yarn or bun), and exits 1 when any failed. Its last lines name them:

```text
check: not run: test:race
check: failed: lint audit
```

A gate is listed as not run when it exited 0 after writing a line to the file named in `CHECK_NOT_RUN`, which the script sets for each gate. `scripts/secrets.sh` and `scripts/needs-env.sh` do that, beside the `<gate>: not run: …` line they print. The gate's output is not read, so a gate under another name (`gates:secrets`), coloured output or a workspace prefix on each line changes nothing. A gate that was not run has checked nothing: the final report lists it as `not run`.

### A gate that needs a database or another service

Where a gate's tests need a service of the project's own (a PostgreSQL database, a local Supabase), put `scripts/needs-env.sh` (`templates/needs-env.sh`) in front of its command. It takes the gate's name, the variable that configures the service, any env files the tests load themselves, then `--` and the command:

```json
"test": "sh scripts/needs-env.sh test DATABASE_URL -- sh -c 'vitest run --coverage; s=$?; node scripts/coverage-critical.mjs || s=1; exit $s'",
"test:race": "sh scripts/needs-env.sh test:race DATABASE_URL -- sh -c 'i=1; while [ $i -le 20 ]; do vitest run --coverage.enabled=false test/concurrency.test.ts || { echo \"test:race: failed on run $i\" >&2; exit 1; }; i=$((i + 1)); done'"
```

- With the variable set, the command runs and its exit status is the gate's.
- With it unset, the gate prints `test:race: not run: DATABASE_URL is not set …` and exits 0, and `check` lists it under `check: not run:` and goes on. A machine without the database can still run every other gate.
- With `CI` set, the command always runs. The tests fail without the database, so CI enforces the gate. This rests on the `CI` variable: where the CI system does not set it itself, set `CI=true` in the job, or the job passes without running a test. The same goes for anything else that must not skip, such as a release script.

Three things decide how to use it:

- **Name the env files the tests load.** The script looks in the environment, and in each file named before `--` (`… DATABASE_URL .env .env.local -- …`). Where a Vitest setup file loads `.env.local` and the script is not told, a machine that has the database skips the gate. It only reads the file to see whether the variable has a value; the tests load it as before.
- **Guard a gate that cannot pass without the service.** In a service whose suite mostly talks to the database, that is `test` as well as `test:race`: the coverage floor is measured over the whole suite, so `test` cannot pass on a machine with no database whichever tests could still run. The cost is that the few tests that need no database are not run there either. Where only a few tests need the service, do not guard `test`. Keep those few in a Vitest config of their own, excluded from the default suite, run it as its own gate with the guard, and name that config in the `rules` script, beside the default one.
- **Leave it off where the store is a file or in memory.** Nothing is missing there, and the variable would never be set, so the gate would never run.

It tells "not configured" from "configured". A variable that points at a database that is down still runs the command, which fails.

`format:check` is whatever formatter the project uses (`prettier --check .`, `biome format .`). The audit is split on purpose. Production dependencies fail at `moderate`. The whole tree, including build and test tools that run in CI with the repository checked out, fails at `high`: Stryker's own dependency tree carries moderate advisories with no fix available, so `moderate` over the whole tree would fail on a fresh install. Record any `--omit` or level change in the review log.

`scripts/audit-signatures.sh` (`templates/audit-signatures.sh`) runs `npm audit signatures`. When npm stops with `EMISSINGSIGNATUREKEY` (no public key for a package's signature or attestations, e.g. `@rollup/plugin-json@6.2.0 has attestations but no corresponding public key(s) can be found`, which names no key id), the script retries once against the same registry with an empty npm cache, and npm reruns the full audit. A fresh local cache cannot fix incomplete registry metadata ([npm/cli#10300](https://github.com/npm/cli/issues/10300)), so a second failure fails the gate. Other failures are never retried: an invalid or missing signature, an expired key or a network error fails at once. Do not replace the script with `|| true`, a retry loop or a skip.

On a project installed with pnpm, do not copy that script: it calls npm. The signature half is `pnpm audit signatures`, last in the `audit` script. Run it once and read its output before you list it. A pnpm that has the command ends with a count, such as `1 package has a verified registry signature`. An older pnpm does not refuse the word: it runs a plain `pnpm audit`, prints `No known vulnerabilities found` and exits 0, so the script would pass and check nothing. pnpm added the command in 11.1 (its release notes). Tried on 13 December 2026: pnpm 11.0.0 does that, and 11.10.0 checks signatures. Where the output shows no count of signatures, leave the command out and list the signature half as `not available`, with the pnpm version; a newer pnpm is the user's decision. It checks registry signatures, not attestations. `yarn npm audit` and `bun audit` document no signature check, so it is `not available` there too.

Leave `test:race` out of `check`, CI and the required checks when nothing can write shared state at the same time (see SKILL.md); it counts its runs in the shell, not with `seq`, because a `for` over a missing `seq` runs nothing and passes. Add `rules` to the `check` script. `scripts/rules.sh` (`templates/rules.sh`) is a script file and not an inline npm script because the listing's exit status must survive: an npm script runs under `sh`, and a pipe loses the left side's status. Why each detail is there:

- `vitest list --json=<file>` writes one `{ "name", "file", "location" }` entry per test to the file, away from stdout, where a config or setup file may print (dotenv logs a line by default). `name` is the `describe` titles and the test title joined with ` > `. The script keeps the text after the last ` > `, so a `describe('BOOK-3', …)` around a test whose own title lacks the ID does not cover BOOK-3. A title that itself contains ` > ` is cut there; that fails loud, as an uncovered rule.
- The listing is written to a file and its status is checked. A test file that does not compile then fails the gate with `rules: vitest listing failed`, instead of a pipe hiding the error and the gate reporting missing tests.
- The ID starts a word in the title, as in `it("BOOK-3: rejects an overlap", …)`. `it("rebook3", …)` does not count, because the `e` before `book` is a letter. A comment or the file name does not count either.
- `vitest list` does not type-check, so a type-only error does not fail the listing; the `typecheck` gate covers it.
- The listing needs no database: vitest collects the test files without running any test. `it.each` and `test.each` titles are listed with their placeholders (`BOOK-8: retries after %s`), so write the ID before the placeholder.
- `vitest list` leaves out `it.skip`, `it.todo`, `describe.skip` and their `concurrent` forms, so they cover no rule (checked in Vitest 2.1.9, 3.2.7, 4.1.12 and 5.1.2). After a major Vitest bump, put `it.skip` on a rule's only test and see `npm run rules` fail. It also leaves out `it.skipIf(…)` and `it.runIf(…)` tests whatever their condition (Vitest 5.1.2), even ones that run, so a rule's only test must not use either.
- With no argument, only the default Vitest config is listed. If the check also runs another one, such as `vitest run -c vitest.integration.config.ts`, name every config as an argument, the default included: `"rules": "sh scripts/rules.sh vitest.config.ts vitest.integration.config.ts"`. The script lists each and adds the names together; do not edit it. Otherwise a rule tested only there shows as uncovered.

`.gitignore` gets `node_modules/`, `dist/`, `coverage/`, `reports/`, `.stryker-tmp/` and `.env`; keep the gitleaks worktree allowlist in step.

## Lint additions

Copy `templates/eslint.config.mjs` to `eslint.config.mjs`. After copying any `.mjs` template, run the project's formatter over it (`npm run format`): the templates are tab-indented and may not match the project's Prettier settings, and `format:check` is part of `check`. On top of `strictTypeChecked` and `sonarjs.configs.recommended` it turns on the rules below. This table and the `strictTypeChecked` rules named after it are the `lint` gate: whichever linter a project uses, each row must fail when you show it. `templates/oxlintrc.json` meets the same rows with oxlint, for an existing repository on a TypeScript version typescript-eslint does not support ([adoption.md](adoption.md)).

| Rule | Catches |
|---|---|
| `no-restricted-syntax`: `CatchClause[param=null]` | `catch { … }`: the error cannot be logged or chained |
| `no-restricted-syntax`: a `.catch` handler with no parameter | `.catch(() => {})`, `.catch(() => null)` |
| `@typescript-eslint/no-unused-vars` with `caughtErrors: "all"` | `catch (error) { return null }` |
| `preserve-caught-error` | `throw new Error("…")` inside a catch without `{ cause: error }` |
| `no-empty` | an empty block, including an empty catch |
| `reportUnusedDisableDirectives` | a stale `eslint-disable` |
| `no-warning-comments` with the coverage-ignore terms | `/* v8 ignore next */`, `/* v8 ignore start */`, `/* istanbul ignore next */` and the `c8` forms: an ignore needs a disable with its reason (rule 5) |
| `no-restricted-syntax`: `coverage.exclude` | `coverage: { exclude: ["src/server.ts"] }` in `vitest.config.ts` |

`strictTypeChecked` brings `no-floating-promises`, `no-misused-promises`, `only-throw-error`, `return-await`, `ban-ts-comment` (a `@ts-expect-error` needs a description) and the `no-unsafe-*` family. `sonarjs.configs.recommended` adds most of SonarQube's JavaScript and TypeScript rules (SonarQube Cloud also does cross-file analysis this does not) without a server or a lines-of-code limit: `cognitive-complexity` (15 per function), identical branches and conditions, dead stores, collapsible ifs, nested template literals. Where it overlaps a typescript-eslint rule, keep both. Split a function the complexity rule flags rather than raising the limit; if the limit really has to change, set it in `eslint.config.mjs` with a comment saying why. A disable comment names the rule and a reason (`// eslint-disable-next-line <rule> -- <reason>`) and gets a row in `docs/ai-review-log.md`.

`no-warning-comments` is taken for the coverage-ignore terms; a project that also wants it for `TODO` adds those terms to the same list. A disabled coverage ignore looks like this (checked with Vitest 5.1.2's v8 provider, which still honours the ignore under the disable comment):

```ts
// eslint-disable-next-line no-warning-comments -- socket error after headers are sent; needs a dead peer. Logged 2026-12-08.
/* v8 ignore next */
if (res.headersSent) return res.destroy(error);
```

Show the additions failing once: an unawaited async call, `catch { return null }`, `.catch(() => {})` and `/* v8 ignore next */` in a scratch file under `src/`, and a `coverage.exclude` entry in `vitest.config.ts`. None of them is flagged by `tsc`.

## Vitest config

```ts
import { configDefaults, defineConfig } from "vitest/config";

export default defineConfig({
  test: {
    // A crashed Stryker run leaves copies of the tests here.
    exclude: [...configDefaults.exclude, ".stryker-tmp/**"],
    coverage: {
      provider: "v8",
      include: ["src/**/*.ts"],
      thresholds: { lines: 90, branches: 85 },   // the total, over the whole suite
    },
  },
});
```

No `coverage.exclude` for source files, and no `include` narrowed to leave one out: a file that is hard to test (the server entry point, an HTTP adapter) is tested through a real request, or its untestable lines carry a logged ignore (rule 5). Test files, type-only files and generated code are outside `src/**/*.ts` or already in Vitest's default exclude.

If tests share one database, set `fileParallelism: false`, or give each worker its own database.

## Critical-module coverage

In `package.json`:

```json
"criticalCoverage": [
  { "path": "src/bookings/overlap.ts",
    "tests": ["test/bookings.test.ts", "test/concurrency.test.ts"],
    "min": 95 }
]
```

`scripts/coverage-critical.mjs` runs Vitest on the listed test files only, with coverage limited to `path` (a file or a glob) and the project's thresholds switched off for that run. It fails when those tests fail, when another test file runs too, when `path` matches no measured file (a typo, or the project's `coverage.exclude`), or when line or branch coverage is below `min`. API-level tests are fine: list the test files that exercise that module's rules, not every file that happens to reach it.

## Mutation testing

Run it as a report on the critical modules that hold logic. A module with nothing to mutate (only queries and wiring) stays off `mutate`, with the reason in the review log.

`stryker.config.json`:

```json
{
  "$schema": "./node_modules/@stryker-mutator/core/schema/stryker-schema.json",
  "testRunner": "vitest",
  "mutate": ["src/bookings/overlap.ts", "src/bookings/schemas.ts"],
  "reporters": ["clear-text", "json"],
  "concurrency": 1,
  "thresholds": { "high": 80, "low": 60, "break": null }
}
```

`"concurrency": 1` matters whenever tests share a database or files: parallel workers break each other's tests, and Stryker counts those failures as kills. Stryker exits 0 when nothing was tested, so `scripts/mutation-report.mjs` reads `reports/mutation/mutation.json`, prints the counts and the survivors, and fails when no mutant was killed, survived or timed out. A survived mutant means a change to the code left every test green: add the test that kills it, or record it as equivalent (no behaviour change) in the AI review log. Record the first score in the log as a baseline.
