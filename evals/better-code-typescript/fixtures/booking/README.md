# room-booking-service

A small REST API for booking meeting rooms. Two bookings for the same room can never overlap, including when requests arrive at the same moment: PostgreSQL enforces it with an exclusion constraint ([ADR 0002](docs/adr/0002-overlap-enforced-by-exclusion-constraint.md)).

The code in this repository is written by AI coding agents and reviewed by a human. [AGENTS.md](AGENTS.md) holds the rules agents work to, [docs/spec.md](docs/spec.md) the behaviour rules (each with an ID that the tests name), and [docs/ai-review-log.md](docs/ai-review-log.md) the mistakes found so far.

## API

| Method and path                | Purpose                                             | Answers                                               |
| ------------------------------ | --------------------------------------------------- | ----------------------------------------------------- |
| `POST /rooms`                  | Create a room: `{ "name": "Atlas", "capacity": 8 }` | 201, 400, 409 `room_name_taken`                       |
| `GET /rooms`                   | List rooms                                          | 200 `{ "rooms": [...] }`                              |
| `GET /rooms/:roomId`           | One room                                            | 200, 404                                              |
| `POST /rooms/:roomId/bookings` | Book a room                                         | 201, 400, 404, 409 `booking_overlap`, 503 `try_again` |
| `GET /rooms/:roomId/bookings`  | A room's bookings, by start                         | 200 `{ "bookings": [...] }`, 404                      |
| `DELETE /bookings/:bookingId`  | Cancel a booking                                    | 204, 404                                              |
| `GET /healthz`                 | Liveness, including the database                    | 200, 503                                              |

```sh
curl -X POST localhost:3000/rooms/$ROOM_ID/bookings -H 'content-type: application/json' -d '{
  "title": "Planning", "bookedBy": "ada@example.com",
  "startsAt": "2030-01-07T09:00:00Z", "endsAt": "2030-01-07T10:00:00Z" }'
```

- Times must carry `Z` or a UTC offset; responses are in UTC. A booking is `[startsAt, endsAt)`, so one may start exactly when another ends. It lasts at most 24 hours.
- Errors are `{ "error": { "code": "...", "message": "..." } }`.
- **There is no authentication.** Anyone who can reach the service can book and cancel. Run it behind something that authenticates, or add rules to the spec first. Other things not built are listed at the end of the spec.

## Development

Needs Node (the version in `.nvmrc`; anything at or above `engines.node` works locally), Docker, and a PostgreSQL 18 server.

```sh
npm ci
cp .env.example .env            # then set POSTGRES_PASSWORD and DATABASE_URL in it
docker compose up -d db         # PostgreSQL on 127.0.0.1:5432
set -a; . ./.env; set +a
npm run check                   # every gate
npm run build && npm run migrate && npm start
```

The tests truncate `rooms` and `bookings` in the database `DATABASE_URL` names. Point it at a database you can lose.

### Configuration

| Variable       | Default   | Notes                                                              |
| -------------- | --------- | ------------------------------------------------------------------ |
| `DATABASE_URL` | none      | Required, `postgres://…`. The service refuses to start without it. |
| `PORT`         | `3000`    |                                                                    |
| `HOST`         | `0.0.0.0` |                                                                    |
| `LOG_LEVEL`    | `info`    | `fatal` to `trace`, or `silent`                                    |

The database role needs to create the `btree_gist` extension on the first migration (a trusted extension: the database owner can).

## Quality gates

`npm run check` runs these in order, even after one fails, and names the gates that failed. CI runs the same scripts, one job per gate.

| Gate                   | Script         | What it holds                                                                                                                                                           | Prove it fails with                                                                                 |
| ---------------------- | -------------- | ----------------------------------------------------------------------------------------------------------------------------------------------------------------------- | --------------------------------------------------------------------------------------------------- |
| format                 | `format:check` | Prettier                                                                                                                                                                | an unformatted file                                                                                 |
| lint                   | `lint`         | typescript-eslint `strictTypeChecked` plus the dropped-error rules                                                                                                      | an unawaited async call, `catch { return null }`, `.catch(() => {})` in a scratch file under `src/` |
| types                  | `typecheck`    | `tsc --noEmit`, strict                                                                                                                                                  | a type error                                                                                        |
| tests and coverage     | `test`         | all tests against PostgreSQL; total coverage at least 90% lines, 85% branches; then each critical module from its own tests only (`criticalCoverage` in `package.json`) | raising a critical module's `min`; unsetting `DATABASE_URL`                                         |
| race                   | `test:race`    | `test/concurrency.test.ts` 20 times                                                                                                                                     | dropping `bookings_no_overlap` from the migration; an unreachable database                          |
| audit                  | `audit`        | `npm audit`: production at `moderate`, everything at `high`, registry signatures                                                                                        | a scratch `package.json` with `"lodash": "4.17.20"`                                                 |
| secrets                | `secrets`      | gitleaks over history and working tree, release pinned by SHA-256                                                                                                          | a fake token in an untracked file; a changed checksum                                               |
| rules                  | `rules`        | every spec rule has a test whose own name carries its ID, and no test names an ID the spec lacks                                                                        | a rule in `docs/spec.md` with no test; a describe title that carries the ID                         |
| mutation (report-only) | `mutation`     | StrykerJS over `src/bookings/{interval,schemas,repository}.ts`                                                                                                          | a run with zero mutants tested is reported as a failure, not a score                                |

The whole-tree audit is at `high`, not `moderate`: Stryker's dependencies carry moderate advisories with no fix. Coverage excludes the two entry points (`src/server.ts`, `src/migrate-cli.ts`); the `image` job in CI starts the built container instead.

Tooling is pinned: exact versions in `package-lock.json`, installed with `npm ci` with install scripts off; Node in `.nvmrc`; actions by commit SHA; container images by digest. TypeScript stays on 6.0 for type-aware lint ([ADR 0001](docs/adr/0001-typescript-6-for-type-aware-lint.md)).

## CI/CD

`.github/workflows/ci.yml` runs on pull requests, on `main` and weekly.

- Required checks: `format`, `lint`, `typecheck`, `test`, `test-race`, `audit`, `secrets`, `rules`, `image`. The `image` job builds the container and checks it refuses to start without `DATABASE_URL`.
- Report-only: `mutation` (it always ends as success and writes its result to the job summary).
- `publish` pushes `ghcr.io/<owner>/<repo>:<sha>` and `:latest` from `main`, only after every required check, through the `production` environment. Run `node dist/migrate-cli.js` from that image once per deploy, before the new version takes traffic.
- Dependabot (`.github/dependabot.yml`) updates npm packages, actions, the Node base image and the compose PostgreSQL image weekly. It does not update the PostgreSQL service image in `ci.yml`: change that digest together with `compose.yaml`.

## First run

This repository was generated in a sandbox without Docker, a PostgreSQL server or permission to create `.git`. Before relying on it:

1. `git init -b main`, commit, push, and let CI run. `test`, `test-race`, `secrets`, `image` and `mutation` have not yet run against the real tools ([review log](docs/ai-review-log.md), entry 2).
2. In GitHub, protect `main`: require a pull request with one human approval and the nine required checks above. Create the `production` environment and add reviewers to it if a person should approve each publish.
3. Prove the race gate once: on a branch, delete the `bookings_no_overlap` constraint from `migrations/0001_init.sql` and confirm `test-race` fails. Discard the branch.
4. Record the first mutation score in `docs/ai-review-log.md` as the baseline.
