# AGENTS.md

Instructions for AI coding agents working in this repository. Agents write the code; a human reviews every change before it is merged. Your job is to make that review fast and safe: small changes, rules traced to tests, risks pointed out, nothing hidden.

## Commands

| Command                                         | What it does                                                                                 |
| ----------------------------------------------- | -------------------------------------------------------------------------------------------- |
| `npm ci`                                        | Install exactly what `package-lock.json` says. Install scripts are off (`.npmrc`).           |
| `npm run check`                                 | Every gate, in order, even after one fails. Run it before you say a change is done.          |
| `npm run format`                                | Rewrite files with Prettier.                                                                 |
| `npm run mutation`                              | Mutation report for the booking rules (slow; not part of `check`).                           |
| `npm run build`, `npm run migrate`, `npm start` | Compile to `dist/`, apply migrations, run the service.                                       |

`npm run check` runs: `format:check`, `lint`, `typecheck`, `test` (with the coverage gates), `test:race`, `audit`, `secrets`, `rules`. It needs Node at or above `engines.node` (CI uses `.nvmrc`) and a PostgreSQL server in `DATABASE_URL`: without that variable `test` and `test:race` print `not run` and `check` lists them, and CI runs both. `secrets` downloads the pinned gitleaks release itself and needs no Docker. See README.md, "Development". If a gate cannot run where you work, say which one and why. Never remove, skip or weaken a gate to get a green run.

## Layout

```
src/config.ts            environment → Config (CONF rules)
src/db.ts                Db interface, PostgreSQL error codes, migration runner
src/http.ts              ApiError, parseInput
src/app.ts               Fastify app: error handler, /healthz, route registration
src/rooms/               schemas.ts, repository.ts (SQL), routes.ts
src/bookings/            interval.ts (BOOK-2), schemas.ts, repository.ts (BOOK-3/4/8), routes.ts
src/server.ts            entry point: serve
src/migrate-cli.ts       entry point: apply migrations
migrations/NNNN_name.sql applied in name order, each once, never edited after merge
test/                    one file per area; concurrency.test.ts is the race suite
docs/spec.md             the rules; docs/adr/ decisions; docs/ai-review-log.md
scripts/, tools/         gate scripts and the pinned gitleaks release
```

Conventions: ES modules with `.js` import suffixes; `schemas.ts` holds zod schemas, `repository.ts` holds all SQL for its area and returns a tagged result (`{ kind: "overlap" }`) instead of throwing for expected outcomes, `routes.ts` maps results to HTTP. Routes never contain SQL. Each critical rule keeps a small module of its own.

## Spec and rule IDs

The spec is `docs/spec.md`. Every behaviour rule has an ID (`BOOK-3`, `ROOM-2`, `API-1`, `CONF-1`). New behaviour gets a new rule there first, in the same pull request as the code. IDs are never reused or renumbered. If the request you were given conflicts with the spec, stop and flag it; do not silently pick one.

## Tests from rules

Write tests from the rule IDs in `docs/spec.md`, not from the implementation. Every test title starts with the rule it checks: `it("BOOK-3: rejects an overlapping booking", …)`. Test the boundaries the rule names (equal instants, one millisecond over, exactly 200 characters). A test that only restates the code proves nothing. Tests go through the HTTP API (`app.inject`) against real PostgreSQL; a scripted `Db` is allowed only to force a database failure that cannot be produced otherwise (`test/bookings-transient.test.ts`).

## Gates are proven

A new or changed gate is shown failing on a deliberate violation before it is trusted, including when its own tool is missing or crashes (no Docker, no database, zero mutants). Put what you ran and what it printed in the pull request. README.md lists the violation to use for each gate.

## Your sandbox is not the project

When your own sandbox stops a gate from running (it blocks ports or the network, a folder is read-only, or a package will not install), change no code, tests, dependencies or config to get round it, and do not run the gate some other way: not on a different set of packages from the lock file, not against a stand-in, not with a test skipped. The gate is `not run` in the handoff, with the command and what the sandbox refused. Claim a CI pass only when you have seen the CI run.

## High-risk changes

Flag these in the pull request, with file and line, for the human to read line by line before merge:

- time and time zones (parsing instants, interval arithmetic, anything using the server's clock);
- concurrency, SQL, transactions and migrations, above all the `bookings_no_overlap` constraint and the insert in `src/bookings/repository.ts`;
- numeric arithmetic (overflow, rounding);
- input validation, configuration and anything touching auth or secrets;
- CI gates, coverage thresholds, lint config, Dependabot and deploy settings;
- a new dependency (say why, and why not the standard library);
- any departure from `docs/spec.md`.

## AI review log

Every AI mistake found, by anyone or anything, goes in `docs/ai-review-log.md`: what went wrong, what caught it, the fix, and a guardrail decision. Prefer the strongest guardrail that fits: a lint rule, then a test, then a rule in this file, or "none" with a reason. An `eslint-disable` comment names the rule and a reason and gets a row there too.

## Handoff

End every change with a final message (and the pull request description, when there is one) that has these two labelled parts, even when one is empty:

- **High-risk:** each high-risk part of the change, as a file with a line range or a named function, constraint or migration (`src/bookings/repository.ts:40-62`, "the `bookings_no_overlap` constraint in migration 0002"), so the reviewer can open it without searching. `none` when the change touched nothing on the high-risk list.
- **Review log:** what you added to `docs/ai-review-log.md` (the mistake and the guardrail decision), or "no mistake of mine to log".

## Decisions

`README.md` is the primary documentation; update it in the same change as the behaviour. A decision whose reasoning must survive goes in `docs/adr/NNNN-title.md` (context, decision, consequences). Read the existing ADRs before changing what they decide.

## Errors

Never drop an error. Every promise is awaited, returned, or given a handler that uses the error. Every `catch` binds the error and uses it: handle a specific case, log it with its stack, or rethrow with `{ cause: error }`. `catch {}`, `catch { return null }` and `.catch(() => {})` are not handling it; `npm run lint` rejects them.

## Rules lint cannot check

1. **A concurrency rule is enforced by the database, and its tests run against the real database, many times.** A constraint, a unique index or a row lock holds the rule. A count or a "check, then insert" in application code never does, and neither does a comment that names a lock the code does not take. When many writers target one parent row (one room), lock that row first so they queue instead of deadlocking inside the constraint check, as `createBooking` does. A deadlock (`40P01`) or serialization failure (`40001`) never surfaces as a 500. Concurrency tests open separate connections to PostgreSQL; an in-process stand-in (PGlite, a mock) has one connection and cannot race. `test/concurrency.test.ts` fails, not skips, without `DATABASE_URL`. One green run proves nothing about a race: `npm run test:race` runs it 20 times, and a change to the constraint or the insert is shown failing there with the constraint removed.
2. **An intentional fallback says why, and keeps the error.** When a failure really should become a default value, name the expected case and rethrow the rest: `if (pgError(error)?.code === UNIQUE_VIOLATION) return { kind: "name_taken" }; throw error;`. Log anything else at the level a reader would need.
3. **No usable default secret.** `.env.example` and README snippets never hold a value the service would accept in production. `loadConfig` refuses an empty value, and nothing prints or logs a secret (CONF-2). Test values for secrets are low-entropy (`kkkkkkkkkkkkkkkk`), which gitleaks does not flag. Never allowlist test files: a real key pasted into a test must still fail.
4. **Data crossing a boundary is parsed, never asserted.** Request bodies, path parameters, environment variables and database rows go through a zod schema at the edge (`parseInput`, `loadConfig`, `roomRow`, `bookingRow`). `Db.query` returns `unknown` rows on purpose. `as SomeType`, a non-null `!` and typed driver generics are assertions, not checks: do not use them on such data.
5. **A cross-field rule in a zod schema goes in a `.transform` stage, not in `refine`/`superRefine` on the object.** zod runs object refinements even when a field failed, on values that are not what the types say (review log, entry 1).
6. **Migrations only move forward.** Add a new `migrations/NNNN_name.sql`; never edit one that has been merged.

## Required checks and deploy

`.github/workflows/ci.yml` lists them in its header. Required: `format`, `lint`, `typecheck`, `test`, `test-race`, `audit`, `secrets`, `rules`, `image`. Report-only: `mutation`. The `publish` job pushes the image from `main` only after every required check passes. Do not rename job ids.
