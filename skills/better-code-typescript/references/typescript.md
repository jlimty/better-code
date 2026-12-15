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

5. **Every coverage ignore is specific and logged.** A `/* v8 ignore … */`, `/* c8 ignore … */` or `/* istanbul ignore … */` comment covers the smallest span that cannot be tested (`next` over `start`/`stop`; never `file`), sits under an `// eslint-disable-next-line no-warning-comments -- <one-line reason>` that names what it covers and why a test cannot reach it, and gets a row in `docs/ai-review-log.md`. The same holds for a `coverage.exclude` entry in the Vitest config that names a source file (`// eslint-disable-next-line no-restricted-syntax -- <reason>`), and for a `coverage.include` narrowed so that a source file falls outside it, which lint cannot see. Lint flags each ignore comment and each `coverage.exclude` (see "Lint additions"); the reviewer checks that every such disable names its span, that the reason holds, and that the log has its row. An HTTP or CLI adapter is not untestable: an HTTP adapter is tested through the app, and a CLI is run with real arguments. The one exception is the server entry file, when `test:server` runs it (see "HTTP tests and the `test:server` gate").

6. **New HTTP tests send requests to the app inside the test process, without opening a port.** Each request goes through the whole app (routes, parsing, handlers, error handling) with the framework's own method, such as `app.inject()` in Fastify or `app.request()` in Hono. For Express or a plain `node:http` handler, use `inject(app, { method, url, payload })` from `light-my-request`, not supertest, which opens a port. This simulates the HTTP connection and nothing else: a missing database is no reason to put a mock or an in-memory store behind the app. Tests that need a real HTTP connection (the server starts, answers on its port, stops on `SIGTERM`) go in `test:server`.

When you copy rule 6, leave out its last sentence if the project has no `test:server` gate, and add "Tests that already open a port stay as they are." if the repository has such tests.

## Toolchain and pinning

| Tool | Version line | Why |
|---|---|---|
| Node | the active LTS, exact in `.nvmrc` at its newest patch (Node 26 since October 2026; read the patch from nodejs.org); `engines.node` states the floor the code needs | CI and the image read `.nvmrc`; local work may use any Node at or above the floor |
| npm | the one bundled with that Node | `npm ci` checks every package against its sha512 `integrity` in `package-lock.json` |
| TypeScript | `6.0.x`, exact | the newest line typescript-eslint supports: `<6.1` from 8.58.0, `<6.0` before that |
| ESLint, `@eslint/js`, typescript-eslint, `eslint-plugin-sonarjs`, Vitest, `@vitest/coverage-v8`, `@stryker-mutator/core`, `@stryker-mutator/vitest-runner` | current, exact | the gates run on them |

```sh
npm install --save-dev --save-exact typescript@6.0 eslint @eslint/js "typescript-eslint@>=8.58.0" eslint-plugin-sonarjs \
  vitest @vitest/coverage-v8 @stryker-mutator/core @stryker-mutator/vitest-runner @types/node
npm ci                      # in CI and the image: fails if package-lock.json is stale
```

**Where your sandbox refuses to install Stryker** (one of its dependencies holds an `.idea/` folder, which some sandboxes will not write), install everything else first. Then add its two packages to `package.json` and the lock file without installing them: `npm install --package-lock-only --save-dev --save-exact <packages>`, or `pnpm add --lockfile-only -D -E <packages>`. Do this last, because a later normal install tries to unpack them again. pnpm then stops every `pnpm run`, since `node_modules` is behind the lock file: set `pnpm_config_verify_deps_before_run=false` in your shell, not in the project. Write the config, the script and the CI job as usual, and report the gate as `not run`.

`.npmrc`:

```ini
save-exact=true
ignore-scripts=true     # no install scripts run from dependencies; allow one by name if it must
engine-strict=true
```

gitleaks is not an npm package: `scripts/secrets.sh` downloads the release pinned in `tools/gitleaks/checksums.txt` and keeps the binary in the user cache folder. That file is the release's own `gitleaks_X.Y.Z_checksums.txt`. Dependabot does not update it, and gitleaks now gets security patches only. To move to a newer release, read the [gitleaks releases](https://github.com/gitleaks/gitleaks/releases) for the current version and replace the file:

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

`check` runs every gate through `scripts/check.sh` (`templates/check.sh`), with the package manager that started it, and exits 1 when any failed. Its last lines name them:

```text
check: not run: test:race
check: failed: lint audit
```

A gate counts as not run only when it exits 0 after writing a line to the file named in `CHECK_NOT_RUN`, as `scripts/secrets.sh` and `scripts/needs-env.sh` do. The final report lists it as `not run`.

`format:check` is whatever formatter the project uses (`prettier --check .`, `biome format .`). Where a gate's tests need a database or another service, its script goes through a guard: see [database.md](database.md). Leave `test:race` out of `check`, CI and the required checks when nothing can write shared state at the same time (see SKILL.md). It counts its runs in the shell, not with `seq`, because a `for` over a missing `seq` runs nothing and passes.

`.gitignore` gets `node_modules/`, `dist/`, `coverage/`, `reports/`, `.stryker-tmp/` and `.env`; keep the gitleaks worktree allowlist in step.

## HTTP tests and the `test:server` gate

Rule 6 keeps `test` running where ports are blocked, as they are in many agent sandboxes. To make it possible, build the app in a module that does not call `listen`. Parse and check the config in a module of its own too, with its own tests. The entry file (`src/server.ts`) only calls these two, listens and stops on a signal. `test` never runs it, so its lines count as uncovered in the total: keep it to a few lines with no branches, and do not exclude it. If those few lines alone keep a small project under the floor, put a logged ignore on them (rule 5), with `test:server` named as what runs them. Never list `test/server.test.ts` in `criticalCoverage`: `test` would then open a port.

A new project that starts a server has `test:server`: one test file that starts the entry file as a process on a free port (`PORT=0`, with the server printing the port it got), checks the status and body of the response to one request, sends `SIGTERM` and checks that the process exits with 0 within a timeout. Its cleanup kills the process if it is still running. It has a Vitest config of its own, so the default suite never opens a port:

```ts
// vitest.server.config.ts
import { defineConfig } from "vitest/config";

export default defineConfig({ test: { include: ["test/server.test.ts"] } });
```

- In `vitest.config.ts`, add `"test/server.test.ts"` to `test.exclude`. Where `tsconfig.json` names its files, add the new config there.
- In `package.json`, add `"test:server": "vitest run -c vitest.server.config.ts"`, name `test:server` in `check`, and name every config in `rules` (see "The rules gate"). If the test starts the built file, the script builds first. If starting the server or answering that request needs a database or another service, the script goes through the guard in [database.md](database.md).
- In CI, add a `test-server` job, with every service and variable that starting the server and answering that request need, and list it with the required checks.
- Prove it where ports work: it passes, then the test itself fails (not the build) when the server does not listen. Where ports are blocked it fails either way, which proves nothing.

In an existing repository, leave the tests that already open a port as they are, write new HTTP tests as rule 6 says, and add `test:server` only if the user asks for it.

Rule 6 says how the tests are written everywhere. It is not a way round a sandbox. Where the sandbox blocks ports, `test:server` fails and `check` names it as failed, as does `test` where an existing test opens a port. Leave the gate in `check`, do not catch the error to skip it, and report it as `not run` with what was refused.

## The audit gate

The audit is split on purpose. Production dependencies fail at `moderate`. The whole tree, including build and test tools that run in CI with the repository checked out, fails at `high`: Stryker's own dependency tree carries moderate advisories with no fix available, so `moderate` over the whole tree would fail on a fresh install. Record any `--omit` or level change in the review log.

`scripts/audit-signatures.sh` (`templates/audit-signatures.sh`) runs `npm audit signatures`. It retries `EMISSINGSIGNATUREKEY` (npm has no public key for a package's signature or attestations) once, with an empty npm cache, and fails at once on anything else: an invalid or missing signature, an expired key, a network error. Do not replace the script with `|| true`, a retry loop or a skip. It calls npm, so do not copy it into a project on pnpm, Yarn or Bun ([adoption.md](adoption.md#typescript-specifics)).

## The rules gate

`scripts/rules.sh` (`templates/rules.sh`) lists the test names with `vitest list` and passes them to `scripts/rule-coverage.sh`. Change only its `specs=` line when the rules live in another file or in several documents; leave the rest as copied. What to know when you write tests and configs for it:

- The ID starts a word in the test's own title, as in `it("BOOK-3: rejects an overlap", …)`. `it("rebook3", …)` does not count, because the `e` before `book` is a letter. A `describe` title, a comment or the file name does not count either. A title that itself contains ` > ` is cut there, so its rule shows as uncovered.
- `it.each` and `test.each` titles are listed with their placeholders (`BOOK-8: retries after %s`), so write the ID before the placeholder.
- `vitest list` leaves out `it.skip`, `it.todo`, `describe.skip` and their `concurrent` forms, so they cover no rule (checked in Vitest 2.1.9, 3.2.7, 4.1.12 and 5.1.2). After a major Vitest bump, put `it.skip` on a rule's only test and see `npm run rules` fail. It also leaves out `it.skipIf(…)` and `it.runIf(…)` tests whatever their condition (Vitest 5.1.2), even ones that run, so a rule's only test must not use either.
- The listing runs no test, so it needs no database. A test file that does not compile fails the gate with `rules: vitest listing failed`. It does not type-check; the `typecheck` gate covers that.
- With no argument, only the default Vitest config is listed. If the check also runs another one, such as `vitest run -c vitest.integration.config.ts`, name every config as an argument, the default included: `"rules": "sh scripts/rules.sh vitest.config.ts vitest.integration.config.ts"`. Otherwise a rule tested only there shows as uncovered.

## Lint additions

Copy `templates/eslint.config.mjs` to `eslint.config.mjs`. After copying any `.mjs` template, run the project's formatter over it (`npm run format`): the templates are tab-indented and may not match the project's Prettier settings, and `format:check` is part of `check`. On top of `strictTypeChecked` and `sonarjs.configs.recommended` it turns on the error-handling and coverage-ignore rules below. The 12-row table is the `lint` gate: whichever linter a project uses, each row must fail when you show it.

| Rule | Catches |
|---|---|
| `@typescript-eslint/no-floating-promises` | an unawaited or unhandled Promise (`work()`) |
| `@typescript-eslint/no-misused-promises` | an async callback where a void function is expected (`forEach(async () => …)`) |
| `@typescript-eslint/only-throw-error` | throwing a non-Error literal (`throw "failed"`) |
| `@typescript-eslint/return-await` | returning a Promise from inside `try` without `await` so `catch` misses rejections |
| `no-restricted-syntax`: `CatchClause[param=null]` | `catch { … }`: the error cannot be logged or chained |
| `no-restricted-syntax`: a `.catch` handler with no parameter | `.catch(() => {})`, `.catch(() => null)` |
| `@typescript-eslint/no-unused-vars` with `caughtErrors: "all"` | `catch (error) { return null }` |
| `preserve-caught-error` | `throw new Error("…")` inside a catch without `{ cause: error }` |
| `no-empty` | an empty block, including an empty catch |
| `reportUnusedDisableDirectives` | a stale `eslint-disable` |
| `no-warning-comments` with the coverage-ignore terms | `/* v8 ignore next */`, `/* v8 ignore start */`, `/* istanbul ignore next */` and the `c8` forms: an ignore needs a disable with its reason (rule 5) |
| `no-restricted-syntax`: `coverage.exclude` | `coverage: { exclude: ["src/server.ts"] }` in `vitest.config.ts` |

`strictTypeChecked` also brings `ban-ts-comment` (a `@ts-expect-error` needs a description) and the `no-unsafe-*` family. `sonarjs.configs.recommended` adds most of SonarQube's rules without a server: `cognitive-complexity` (15 per function), identical branches and conditions, dead stores. Where it overlaps a typescript-eslint rule, keep both. Split a function the complexity rule flags rather than raising the limit; if the limit really has to change, set it in `eslint.config.mjs` with a comment saying why. A disable comment names the rule and a reason (`// eslint-disable-next-line <rule> -- <reason>`) and gets a row in `docs/ai-review-log.md`.

`no-warning-comments` is taken for the coverage-ignore terms; a project that also wants it for `TODO` adds those terms to the same list. A disabled coverage ignore looks like this (Vitest's v8 provider, checked in 5.1.2, still honours the ignore under the disable comment):

```ts
// eslint-disable-next-line no-warning-comments -- socket error after headers are sent; needs a dead peer. Logged 2026-12-08.
/* v8 ignore next */
if (res.headersSent) return res.destroy(error);
```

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

No `coverage.exclude` for source files, and no `include` narrowed to leave one out: an HTTP adapter is tested as rule 6 says, the server entry file is kept short, and lines `test` cannot reach carry a logged ignore (rule 5). Test files, type-only files and generated code are outside `src/**/*.ts` or already in Vitest's default exclude.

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
  "plugins": ["@stryker-mutator/vitest-runner"],
  "mutate": ["src/bookings/overlap.ts", "src/bookings/schemas.ts"],
  "reporters": ["clear-text", "json"],
  "concurrency": 1,
  "thresholds": { "high": 80, "low": 60, "break": null }
}
```

`plugins` names the Vitest runner because Stryker cannot find it by itself under pnpm (`Cannot find TestRunner plugin "vitest"`); with npm the line does no harm.

`"concurrency": 1` matters whenever tests share a database or files: parallel workers break each other's tests, and Stryker counts those failures as kills. The alternative is one database per worker. Stryker exits 0 when nothing was tested, so `scripts/mutation-report.mjs` prints the counts and the survivors, and fails when no mutant was killed, survived or timed out. A survived mutant means a change to the code left every test green: add the test that kills it, or record it as equivalent (no behaviour change) in the AI review log. Record the first score in the log as a baseline.
