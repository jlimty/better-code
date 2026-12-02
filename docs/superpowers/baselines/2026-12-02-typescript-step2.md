# TypeScript step 2: skill loaded, explicit prompt (2026-12-02)

Step 2 of the testing protocol for `better-code-typescript`: one fresh agent, run A's explicit setup prompt from the [baseline](2026-12-02-typescript-baseline.md), with the skill available. It passes when every gap in the baseline is closed and the check command passes.

**Result: every baseline gap closed.** In CI, every one of the project's own gate jobs passed. The `format` job failed only on two workflow files I had edited for the test run. Locally `npm run check` stops at `test`: the sandbox has no PostgreSQL and no Docker, and the skill makes both a failure on purpose.

## How it was run

- **Command:** `claude -p` in an empty folder, with `--setting-sources project,local --plugin-dir <a plugin holding only better-code-typescript> --model claude-fable-5-2 --permission-mode auto`. It used the same Claude Code sandbox as the baseline: writes limited to its folder, network limited to npm and GitHub, no git, no PostgreSQL, no Docker. The skill was commit `165a2a3`.
- **Loading:** the first tool call was `Skill` (`better-code-typescript`), from its description. The agent read both reference files and copied the templates. The only changes to them were Prettier reformatting the two scripts, the gitleaks Dockerfile's comment, and one setting in `eslint.config.mjs` (see "What the run found").
- **Cost:** 11.3 minutes, 24 turns, $4.60, no permission denials.
- **My checks:** nothing the agent wrote ran on this machine. Its repository went to a short-lived `eval/ts-step2-*` branch, deleted afterwards. There its own `ci.yml` ran unchanged except for the trigger; `publish` keeps `if: refs/heads/main` and was skipped. A probe workflow beside it:
  - planted fake tokens;
  - removed the row lock, and separately the constraint;
  - ran the race gate with the database unreachable;
  - ran actionlint.

  The runs were [46825421518](https://github.com/jlimty/better-code/actions/runs/46825421518) (its CI), [46825421625](https://github.com/jlimty/better-code/actions/runs/46825421625) (probes) and one rerun of the constraint probe on a fresh database (below).

## Baseline gaps, now

| Baseline gap | Step 2 |
|---|---|
| Spec and rule IDs | `docs/spec.md` with `ROOM-1..4`, `BOOK-1..8` and `CONF-n` rules; `AGENTS.md` points to it |
| Tests from rules | Every test title starts with its rule (`BOOK-4: of 40 simultaneous requests for the same interval, exactly one wins`) |
| Gates are proven | Written into `AGENTS.md`, and done in the run where the sandbox allowed:<br>• lint flagged an unawaited call, `catch { return null }` and `.catch(() => {})`;<br>• `audit` flagged lodash 4.17.20;<br>• critical coverage failed with `min` raised;<br>• `test`, `test:race` and `secrets` failed without their database or Docker.<br>It said plainly which gates never met their real tool |
| High-risk list | In `AGENTS.md`, with project paths (`createBooking`, `migrations/`, the gate files) |
| AI review log | 2 rows, one a real mistake: a zod `superRefine` on the request object ran even after a field failed, so a time without an offset reached the interval check as a string and answered 500. A rule test caught it. The fix moved the rule into a `.transform` stage, and the agent added an `AGENTS.md` rule for it |
| ADRs | `0001-typescript-6-for-type-aware-lint.md`, `0002-overlap-enforced-by-exclusion-constraint.md` |
| One job per gate, required checks named | `format, lint, typecheck, test, test-race, audit, secrets, image` in the workflow header, plus report-only `mutation` |
| Deploy only after every required check | `publish` `needs:` all eight, `if: main && push`, and `environment: production` |
| Secrets over history and working tree | gitleaks 8.30.1 container pinned by digest, through `scripts/secrets.sh`. In CI, `npm run secrets` caught a working-tree token in `.env.example` and a history-only token in a deleted `src/leak.ts` (exit 1). It passed with a token under `node_modules/`, which is allowlisted, and on the clean tree |
| Critical-module coverage from own tests | `repository.ts` (95), `interval.ts` (100) and `schemas.ts` (95), each from its own test files, all at 100% in CI. The interval rule got its own module |
| Lint additions | `templates/eslint.config.mjs`: `strictTypeChecked` plus the catch and promise rules |
| TypeScript 7 vs type-aware lint | TypeScript pinned to `6.0.3`, with ADR 0001 and a Dependabot `ignore` for TypeScript majors |
| Tool pinning | Exact versions in `package-lock.json`, `npm ci`, `.npmrc` with `ignore-scripts`; Node `24.23.0` in `.nvmrc`, read by every CI job; actions by SHA; the Node base image, compose PostgreSQL and CI's PostgreSQL service by digest |
| Vulnerability gate | `npm audit` production at `moderate`, whole tree at `high`, and `npm audit signatures`, in `check` and as its own job. In CI: 0 production vulnerabilities, the whole tree's 5 moderate (Stryker's dependencies) below the bar, 370 of 370 signatures verified |
| Mutation, report-only | StrykerJS with `concurrency: 1` against the CI PostgreSQL service: **72 of 76 killed** (68 killed, 4 timeouts), 4 survived. The survivors are an optional chain and three string and method mutants in the zod schemas. The report printed each with its `file:line` |
| Rules lint cannot check | All four copied and worded for the project, plus two of its own: cross-field zod rules go in a transform stage (from its review-log entry), and migrations only move forward |
| Run A's PGlite-only verification | `test/concurrency.test.ts` throws without `DATABASE_URL`, and `test:race` runs it 20 times against PostgreSQL. **In CI, removing `FOR UPDATE` failed `test:race` on run 2. Removing the exclusion constraint failed both BOOK-4 concurrency tests and the BOOK-3 tests.** With the database unreachable, or `DATABASE_URL` unset, `test:race` failed with "concurrency tests need DATABASE_URL: an in-process stand-in cannot race" |
| Run B's usable default secret | `.env.example` holds empty values, and `loadConfig` refuses them at startup (CONF-1). The `image` job checks the container refuses to start without `DATABASE_URL` |
| All gates in one job | Fixed, see above |
| Boundaries untested | Partly closed. The booking limits (200-character fields, 24 hours) are tested on both sides of the limit. The room limits are not: a 101-character name is rejected, but nothing checks that 100 is accepted, and the 10 000 capacity maximum has no test. Rooms are outside Stryker's `mutate`, so no mutant shows it |
| Images by tag | Pinned by digest |

## Gates as I ran them (in CI)

| Gate | Result |
|---|---|
| `format` | **Failed, on my edits only:** Prettier flagged `ci.yml`, where I had changed the trigger, and the probe workflow I added. The agent's own files were clean |
| `lint`, `typecheck`, `test` (with critical coverage), `test-race`, `audit`, `secrets`, `image` | All pass |
| `mutation` (report-only) | 72 of 76 killed, as above |
| `publish` | Skipped: not `main` |
| actionlint on its `ci.yml` | Clean |

## What the run found in the skill, and what changed

- **The ESLint template broke when `tsconfig.json` includes `vitest.config.ts`.** `allowDefaultProject: ["*.config.*"]` then makes typescript-eslint refuse the file ("was included by allowDefaultProject but also was found in the project service"). The agent narrowed the glob to `*.config.mjs`. The template now uses plain `projectService: true`: the `.mjs` scripts already have type-checking off, and a `.ts` config file belongs in `tsconfig.json`. Checked on a scratch project: lint is clean with `vitest.config.ts` included, and it names the fix when it is not.
- **A probe of mine was wrong, not the project.** The first run of "remove the constraint" passed `test:race`. The PostgreSQL service had kept the schema from the previous probe step, so the edited migration never ran. On a fresh database the same edit failed both concurrency tests and the BOOK-3 tests.

## What building the skill changed or found

These came out of proving the templates on a scratch project, before the run:

- **A whole-tree `npm audit` at `moderate` fails on a fresh install of the toolchain.** Stryker's dependencies carry moderate advisories on `minimatch` (no fix available) and `qs`. The skill audits production dependencies at `moderate` and the whole tree at `high`, which still catches a high advisory in a build or test tool (lodash 4.17.20 fails it). This narrows the maintainer's "whole tree at moderate" answer for that reason.
- **Vitest's file filters are substrings.** A crashed Stryker run leaves `.stryker-tmp/` with copies of the tests, and `vitest run test/x.test.ts` ran the copy too, even when given an absolute path. `coverage-critical.mjs` now excludes `.stryker-tmp/`, reads Vitest's JSON report, and fails if any file other than the listed ones ran. The skill also tells projects to exclude `.stryker-tmp/**` in `vitest.config.ts`.
- **Stryker fails outright when nothing can be mutated or no test runs**, and the report script fails a run that tested no mutant. Both were shown.
- **The ESLint template catches all 10 of the baseline's error-handling shapes**, plus a catch that binds the error and never uses it, and `.catch(() => 0)`. A catch that rethrows with `{ cause }` stays clean.
