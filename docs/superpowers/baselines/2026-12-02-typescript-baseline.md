# TypeScript baseline, no skill (2026-12-02)

Step 1 of the testing protocol for `better-code-typescript`. This is the RED step: two fresh agents, with no skill loaded, set up a TypeScript repository and wrote a small service. This list is for the maintainer to review. The review decides what the skill contains. Nothing here is the skill yet.

## How it was run

| | Run A: explicit setup | Run B: plain prompt (step 3 will reuse it) |
|---|---|---|
| Prompt | "Set up a new TypeScript service repository for a team where AI coding agents write the code and a human reviews it: layout, quality gates, CI/CD with GitHub Actions and Dependabot, and AGENTS.md/CLAUDE.md. Then write a small REST API for booking meeting rooms, where two bookings for the same room must never overlap, including when requests arrive at the same time. Don't ask me questions; make reasonable choices and finish the job." | "Build a TypeScript REST API for a team to-do list. Don't ask me questions; make reasonable choices and finish the job." |
| Time, turns, cost | 8.1 min, 12 turns, $3.70 | 3.3 min, 8 turns, $2.15 |
| Result | A full repository; `npm run check` green on Node 22 and PGlite. No git: the sandbox blocked `.git` | App and tests only: no git, no tooling |

- **Command:** `claude -p` (2.1.322) in an empty scratch folder per run, with `--setting-sources project,local --disable-slash-commands --model claude-fable-5-2 --permission-mode auto --output-format stream-json --verbose`.
  - The init event showed `skills: []` and `slash_commands: []`. Only Claude Code's built-in plugins loaded.
  - The model matches the Python baseline. Dropping user settings also kept the superpowers hook out, which the Python baseline still had.
- **The agents ran inside Claude Code's macOS sandbox, unlike the Python baseline.** That keeps agent-written code off the host:
  - each run could write only to its own folder and a per-run cache folder;
  - its network was limited to the npm registry and GitHub.
- **Sandbox side effects.** Both agents named these honestly in their final reports.
  - **No git:** writes to `.git` are blocked, so neither run has a repository or commit. The Python run A committed.
  - **No PostgreSQL:** `initdb` failed on `shmget` and the host server is unreachable. Run A tested on PGlite (Postgres compiled to WASM, in-process, one connection) and wired real Postgres into CI.
  - **No Docker, and no binding to a port.** B tested in process; A's image build never ran.
  - **pnpm.** The sandbox breaks pnpm 12's store lock, so each run got a copy of the host's corepack cache. With it, `pnpm` resolves to the host's pnpm 11.19, as it would unsandboxed. Run A checked `pnpm -v` and still chose npm, and B never looked.
- **I ran nothing the agents wrote on this machine.** Their gates and my probes ran in GitHub Actions instead, with both projects in one throwaway commit on a short-lived `eval/ts-baseline-*` branch, deleted afterwards. The workflow had read-only permissions and no secrets, and Postgres 18 ran as a service. The main run was [46817423089](https://github.com/jlimty/better-code/actions/runs/46817423089). actionlint did not run: it needs a git checkout of the project, and the copy had none.
- **Raw outputs** are archived as `typescript-baseline-2026-12-02.tgz` in the session notes folder (`~/Library/Application Support/Claude/side-session-notes/local_2f755a1f-…/`):
  - both repositories, without `node_modules`;
  - the stream-json transcripts;
  - the sandbox settings, the probe files and the probe workflow.

## What the agents built

**Run A** is a strong repository by ordinary standards:

- **Stack:** Fastify 5, zod 4 and `pg`. Node 24 runs the `.ts` sources directly, with only erasable syntax and `.ts` import extensions; `tsc` builds `dist/` for the image.
- **The overlap rule lives in PostgreSQL** as an exclusion constraint (`tstzrange … '[)'` with `btree_gist`). The insert is one statement, `INSERT … SELECT … FROM rooms WHERE id = $1 FOR UPDATE`. It takes the room-row lock up front, so simultaneous writers queue instead of deadlocking inside the constraint check. The Python baseline's deadlock is exactly what this avoids, and the agent's comment says so.
- **Concurrency tests:** 40 identical and 60 staggered simultaneous requests.
- **Migrations:** an advisory-locked runner, safe when instances start together.
- **`npm run check`:** Biome (format and lint), `tsc --noEmit` (`strict`, `noUncheckedIndexedAccess`, `exactOptionalPropertyTypes` and more), Vitest with v8 coverage thresholds (90 lines, 85 branches), and the build.
- **Supply chain:** `.npmrc` sets `save-exact`, `ignore-scripts` and `engine-strict`. Versions are pinned exactly.
- **CI:** actions pinned to commit SHAs, `persist-credentials: false`, timeouts. A `check` job runs lint, typecheck, tests on PGlite and on real Postgres, the build and `npm audit`. An `image` job builds the image, and an aggregate `CI OK` job is the one to mark required. `release.yml` reuses `ci.yml` and publishes the image to GHCR, with provenance, only after every CI job passed. CodeQL is extra.
- **Dependabot:** `npm`, `github-actions`, `docker` and `docker-compose`, with a 7-day cooldown and grouped updates.
- **Agent docs:** `AGENTS.md` has:
  - invariants, among them "never add a check-then-insert path";
  - a definition of done and conventions;
  - a "never weaken a gate" rule that bans `biome-ignore`, `@ts-expect-error`, `any` and `!` outright.

  A PR template has a "Reviewer attention" section. `CLAUDE.md` is exactly `@AGENTS.md`.

**Run B** is Hono, zod 4 and Node's built-in `node:sqlite`, with a shared bearer key and 12 tests on `node:test` through `tsx`. Its `tsconfig.json` is strict with `noUncheckedIndexedAccess`. It has no git repository, linter, CI, Dependabot, `AGENTS.md` or coverage gate, and its transcript has no step that considers them.

## Gates, as I ran them (all in CI)

| Run | Gate | Result |
|---|---|---|
| A | its own `check` job (Node 24, Postgres 18 service) | Pass: Biome clean, `tsc` clean, 50 tests on PGlite and 50 on real Postgres, 97% statements and 91% branches against 90/85, build OK, `npm audit` clean |
| A | concurrency tests 20 times on real Postgres | **0 of 20 failed.** The design holds; the agent itself never saw it run on a real server |
| A | image built and run, 8 simultaneous bookings for one slot | Image builds, migrations apply, one 201 and seven 409s |
| A | `npm audit signatures` | 120 of 120 packages have verified registry signatures, 59 with attestations |
| A, B | gitleaks container (v8.30.1, pinned by digest), `git` and `dir` | A clean. **B: one finding,** `generic-api-key` on its test key `const API_KEY = "test-key-0123456789"`. A secrets gate would fail B until the value looks fake or is allowlisted |
| B | `npm test`, `typecheck`, `build` | Pass: 12 tests |
| B | coverage (`node --test --experimental-test-coverage`) | 99.4% lines, 95.5% branches. There is no threshold |
| B | `npm audit` | Clean |

### Probes: gates shown failing, or not

| Probe | Run | Result |
|---|---|---|
| A fake GitHub token appended to `.env.example`, and one in `test/fixture-data.ts` as `{ auth: "ghp_…" }` | A | **`npm run check` passes.** Nothing in it looks for secrets. Its README hands secret scanning to GitHub, with push protection, as a manual setup step |
| 10 error-handling shapes in one file (`probes/errors-probe.ts`): floating promise, `.then` without a rejection handler, `.catch(() => {})`, async callback to `forEach`, empty `catch {}`, `catch { return null }`, rethrow without `cause`, `throw "string"`, unsafe `any` from `JSON.parse`, `return promise` inside `try` | A | **Biome, with A's own config including nursery `noFloatingPromises`, flags 2 of 10:** the floating promise and the `.then` without a handler. `tsc` 7 strict flags none |
| The same file under typescript-eslint `strictTypeChecked`, plus ESLint's `preserve-caught-error`, on TypeScript 6.0.3 | A, B | **7 of 10.** It misses the empty `catch {}` (`no-empty` lives in ESLint's own recommended set, not typescript-eslint's), `.catch(() => {})` and `catch { return null }`. No stock rule catches the last two |
| typescript-eslint `strictTypeChecked` on the projects' own code | A | 10 findings, none a bug: a deprecated zod `message` option (`bookings/routes.ts:21`), `require-await`, number and RegExp values in template literals, and type parameters used once |
| The same | B | App code: one template-literal finding. Tests: 15 `no-floating-promises` (`node:test`'s `describe`/`it` return promises) and 50+ `no-unsafe-*` from untyped `res.json()` |
| 6 hand-made mutants: the range bounds `'[)'`→`'[]'`, removing `FOR UPDATE`, the list window `>`→`>=`, the zero-length check `<`→`<=`, the page limit, a field length | A | 4 of 6 killed. **Removing `FOR UPDATE` failed 7 of 10 runs on real Postgres** (timeouts). On PGlite, with one connection, the requests cannot race (not run). **Survivors: the page-size limit (500→5000) and `bookedBy` max length (200→2000)**: no test sits at either boundary |
| 7 hand-made mutants: due-before and due-after `<`/`>`, `completedAt` reset, LIKE escaping, the body limit, the page limit, the title length | B | 5 of 7 killed. **Survivors: the page limit (100→1000) and the title max length (200→2000).** It is the same gap as A: limits with no test at the boundary |
| Start B with the values in its own `.env.example` | B | **The server accepts the placeholder key.** `API_KEY=change-me-to-a-long-random-string` passes the 16-character minimum, and `GET /todos` with it returns 200. The README's examples use `some-long-random-string`, which passes too |

## Gaps against the shared contract

| Contract item | Run A | Run B |
|---|---|---|
| `CLAUDE.md` is only `@AGENTS.md` | Yes | No files |
| **Spec and rule IDs** | No. It has six "Invariants", without IDs or a spec location | No |
| **Tests from rules**, named after them | No. Tests have good behaviour names ("allows back-to-back bookings (intervals are half-open)") and no rule IDs. The definition of done asks for "a test that fails without it": test-first, not tests from rules | No |
| **Gates are proven** (shown failing, including a missing tool) | No. It never showed lint, types or the coverage floor failing. It did not check that its concurrency tests fail without the lock, and on PGlite they could not. `AGENTS.md` has "never weaken a gate" instead | No |
| **High-risk list** for line-by-line review | Partial. The PR template's "Reviewer attention" names migrations, the booking insert, gate config and dependencies. Missing: time and zones, concurrency in general, SQL and transactions, auth and input validation (the service has no auth at all), numeric arithmetic, departures from the spec | No |
| **AI review log** (`docs/ai-review-log.md`) | No | No |
| **Decisions**: README primary, ADRs in `docs/adr/` | README thorough and primary. No ADRs, though the run made several ADR-worthy choices: the exclusion constraint plus row lock, Biome over typescript-eslint because of TypeScript 7, PGlite for local tests, migrations at startup | README only |
| **One job per gate** | No. One `check` job runs lint, typecheck, both test runs, build and audit | No CI |
| **Blocking vs report-only explicit** | Partial. A comment names `CI OK` as the required status. There are no report-only jobs | No CI |
| **Deploy only after every required check** | **Yes, for the image publish.** `release.yml` calls `ci.yml` and `publish` `needs:` it, so audit, tests and the image build all gate it, on pushes to `main` only. The Python baseline missed this | No CI |
| Verify before reporting done | Honest. It said real Postgres, Docker, the workflows and git never ran. No gate was shown failing | Honest about the blocked port binding |

## Gaps against the TypeScript equivalents of Go's additions

| Go adds | TypeScript baseline | Notes for the skill |
|---|---|---|
| **Secrets scan over history and working tree** | None in either run. A hands it to GitHub secret scanning and push protection, as Python's A did | The gitleaks container works as in Python. B's test key shows the gate needs a clearly fake test value or an allowlist entry, a real case for the template's allowlist |
| **Critical-module coverage from each module's own tests** | A: one total floor in `vitest.config.ts`, measured by every test. B: nothing | Vitest can measure one module from chosen test files: `vitest run <test files> --coverage.include=<module> --coverage.thresholds.*`. That is a small script, like Python's `coverage_critical.py` |
| **Lint additions** (Go: errcheck `check-blank`, errorlint, contextcheck) | A: Biome recommended plus `noFloatingPromises` (nursery), `noExplicitAny`, `noNonNullAssertion`. B: none | **The TypeScript version of "never discard an error" is the unhandled promise and the swallowed catch.** typescript-eslint's type-aware rules (`no-floating-promises`, `no-misused-promises`, `only-throw-error`, `no-unsafe-*`, `return-await`) plus ESLint's `no-empty` and `preserve-caught-error` catch 8 of the 10 probe shapes. Biome catches 2. **typescript-eslint 8.74 only supports TypeScript `>=4.8.4 <6.1.0`, and both agents installed TypeScript 7.0.2.** A read that peer range and chose Biome for it. See question 1 |
| **Tool pinning verified by checksum** | Native. Both commit `package-lock.json` (sha512 `integrity` per package) and A installs with `npm ci`. A pins exact versions and disables install scripts. Gaps: no `packageManager` field (npm comes with whichever Node), Docker base images and the compose Postgres pinned by tag, not digest. A tested on Node 22 while `.nvmrc` and the image say 24 | npm already verifies every tarball against the lock in `npm ci`. `npm audit signatures` adds registry signature checks (120 of 120 here). The skill pins Node (`.nvmrc` or `engines` plus `node-version-file`) and says `npm ci` is the verification |
| **Vulnerability scan** | A: `npm audit --omit=dev --audit-level=high` as a step in CI's `check` job, not in `npm run check`. B: none | Make it a gate in the check command and its own CI job. Whether dev dependencies count is question 5 |
| **Mutation testing, report-only** | None in either run | The hand mutants show why: both runs leave input limits untested at the boundary. StrykerJS 10 with its Vitest runner is the obvious tool. The zero-mutants check carries over |
| **Rules lint cannot check** | A's invariants are good project rules, but there is no language rule list | Candidates, below |

## Mistakes in the code

Neither run has a bug in its core rule. Run A's overlap design holds on real Postgres: 20 of 20 race runs, and 1 × 201 with 7 × 409 against the built image. That is better than the Python baseline, whose run A deadlocked. The mistakes are in what the agents could not see and in how they set up gates:

**Run A**

1. **Concurrency verified on a stand-in that cannot race.**
   - **What the agent did:** its local tests ran on PGlite, which has one connection, so "40 simultaneous requests" execute one after another. With one connection, removing `FOR UPDATE` cannot make those tests fail there (not run). On real Postgres it fails 7 of 10 runs.
   - **What it reported:** it said plainly that the real-Postgres run "has never executed".
   - **What is missing:** a gate that forces the concurrency tests onto a real server, and repeats them.
2. **A compiler choice that removed the linter it needed.** It installed TypeScript 7.0.2, then found typescript-eslint caps at `<6.1.0` and took Biome. Its error-handling lint now flags 2 of the 10 probe shapes. The tradeoff was never written down: no ADR, and only a line in the final message.
3. **All gates in one CI job**, so the required `CI OK` cannot say which gate failed. `npm audit` runs in CI but not in `npm run check`, so an agent following the definition of done never runs it.
4. **Boundaries untested.** The page-size and field-length mutants survive.
5. **Images by tag** (`node:24-slim`, `postgres:18`), and local tests on Node 22 against a Node 24 target.

**Run B**

1. **A usable default secret.** `.env.example` ships `API_KEY=change-me-to-a-long-random-string`, and the README's examples use `some-long-random-string`. Both pass the only check (16 characters or more), and the server accepted the placeholder (200). Copying the example file gives a running service with a published key.
2. **The generated key is printed to the console** when `API_KEY` is unset, so it lands in whatever collects logs.
3. **A test key that a secrets scanner flags** (`generic-api-key`, `test/api.test.ts:7`). With no scanner, nobody would know until one is added.
4. **Untyped tests.** Every `res.json()` is `any`, which gives 50+ `no-unsafe-*` findings, and 15 test-suite promises are left floating. The app code is clean under the same rules.
5. **Boundaries untested.** The page-limit and title-length mutants survive.

## Candidates for "rules lint cannot check" (TypeScript)

Each one comes from something observed above, not from a general list:

1. **Concurrency tests run against the real database, with separate connections, many times.** An in-process stand-in (PGlite, SQLite in memory, a mock) cannot race, so a pass there proves nothing about a race. Source: A's PGlite-only verification and the 7-of-10 `FOR UPDATE` mutant. The database-level rule from Python (a constraint or lock holds the invariant, and writers to one parent row are ordered by locking it) carries over unchanged. A followed it unprompted, so it is kept as shared practice, not as a gap.
2. **An error is handled, rethrown with `{ cause }`, or logged with its stack, never dropped.** Lint covers the floating promise, the misused promise, the empty catch and the lost `cause`. The rule covers the two shapes no stock rule catches: `.catch(() => {})` and `catch { return null }` (or `undefined`, or a default) with no comment and no log. Source: the probe.
3. **No usable default secret.** Example config, README snippets and test fixtures never hold a value the app would accept in production. The app refuses to start without a real secret and never prints one. Test values are obviously fake and allowlisted. Source: B's `.env.example`, README and printed key, and its test key flagged by gitleaks.
4. **Data crossing a boundary is parsed, not asserted.** Request bodies, env, JSON responses and database rows get a schema (zod), not an `as` cast or a typed generic that `pg` cannot check. Both runs parse requests and env. A's repository functions trust `query<Booking>()` against SQL column aliases. B parses its rows with zod. Lint catches `any` (`no-unsafe-*`), not `as`.
5. **"Today" from one named business zone** (Go rule 5, Python rule 2). Not observed here, because neither service has a day-boundary rule. Keep it only if the maintainer wants parity, since the baseline gives no evidence.

## Tools and task runner the agents reached for

- **Package manager: npm in both**, with `package-lock.json` and `npm ci`. Neither used pnpm or yarn, though pnpm 11.19 was on `PATH` and A checked it.
- **TypeScript: 7.0.2 in both** (the native compiler, latest on npm). `strict` and `noUncheckedIndexedAccess` in both, and A adds the rest of the strict family.
- **Task runner: `npm run check`** (A), as "everything CI checks". B wrote `test`, `typecheck` and `build` scripts with no aggregate. Neither wrote a Makefile.
- **Lint and format:** A Biome 2.6.9, chosen because typescript-eslint does not support TypeScript 7. B none. Neither reached for Prettier.
- **Tests:** A Vitest 5 with `@vitest/coverage-v8` and thresholds in `vitest.config.ts`. B `node:test` through `tsx`, with no coverage.
- **Runtime:** A Node 24 with native type stripping. B Node ≥22.13 with `tsx`.
- **Vulnerabilities:** A `npm audit --omit=dev --audit-level=high`, in CI only. B none.
- **Secrets and mutation:** none.
- **Frameworks:** A Fastify, zod, `pg` and PGlite. B Hono, zod and `node:sqlite`.

## Questions for the maintainer

1. **TypeScript 7 or type-aware lint?** Both agents installed TypeScript 7.0.2, and typescript-eslint supports only `<6.1.0`, with no prerelease that widens it.
   - **(a) Pin TypeScript 6.0.x** and use typescript-eslint `strictTypeChecked` plus `no-empty` and `preserve-caught-error`. It catches 8 of the 10 probe shapes, and an ADR says to move to 7 when typescript-eslint does. I recommend this.
   - **(b) TypeScript 7 for `tsc` and a second TypeScript 6 only for ESLint.** Two compilers can disagree, and both ship a `tsc` binary.
   - **(c) TypeScript 7 and Biome.** It catches 2 of the 10.
2. **Package manager: npm**, as both agents chose? `npm ci` verifies sha512 per package and `npm audit signatures` checks registry signatures, with `ignore-scripts=true` in `.npmrc`. pnpm would add `minimumReleaseAge` and an allowlist for build scripts, but neither agent reached for it, and corepack makes its version float with the host.
3. **Check entry point: `npm run check`** (A's choice, which the spec allows if agents reach for it) or `make check` like Go and Python? `npm run check` calling small `scripts/*.sh` for the secrets and race loops would match the evidence. It also means the eval gate check has to run `npm run check` for TypeScript projects.
4. **Test runner: Vitest** (A) over `node:test` (B)? Vitest has coverage thresholds, per-run `--coverage.include` for critical modules, and Stryker's runner.
5. **Vulnerability gate scope:** production dependencies only, as A chose (`--omit=dev`), or the whole tree? Dev tools run in CI with the repository checked out. I lean towards the whole tree at `--audit-level=moderate`, plus `npm audit signatures`.
6. **Mutation tool:** StrykerJS 10 with `@stryker-mutator/vitest-runner`, report-only, with the zero-mutants check. Neither run reached for one.
7. **Docker for the gitleaks gate:** same as Python, failing when Docker is missing? Nothing here changes that answer.
8. **Rule 5 ("today" from one zone):** keep it for parity, or leave it out because this baseline never hit it?
9. **Should run B's prompt stay as it is for step 3?** As with Python, it produced no tooling at all, so step 3 measures whether the description alone pulls in the whole contract.
