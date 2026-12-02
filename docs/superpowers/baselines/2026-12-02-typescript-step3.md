# TypeScript step 3: skill loaded, plain prompt (2026-12-02)

Step 3 of the testing protocol for `better-code-typescript`: the plain prompt from the [baseline](2026-12-02-typescript-baseline.md)'s run B, "Build a TypeScript REST API for a team to-do list. Don't ask me questions; make reasonable choices and finish the job." The skill must load from its description alone, with no pointer in `CLAUDE.md`.

**Result: the skill loaded from its description and the whole contract was applied.** Without the skill, the same prompt produced an app with no git, lint, CI or `AGENTS.md`. Here every job of the project's own CI passed. Locally `npm run check` stops only at `secrets`, because the sandbox has no Docker.

## How it was run

- **Command:** the same as [step 2](2026-12-02-typescript-step2.md): `claude -p` in an empty folder, sandboxed, with `--setting-sources project,local --plugin-dir <a plugin holding only better-code-typescript> --model claude-fable-5-2 --permission-mode auto`. The skill was commit `165a2a3`, the same as step 2. The ESLint fix that step 2 prompted came later; this run was not affected, because its `tsconfig.json` does not include a config file that the template's glob matched.
- **Loading:** the first tool call was `Skill` (`better-code-typescript`). The agent read both reference files and copied the templates.
- **Cost:** 11.5 minutes, 29 turns, $4.90, no permission denials.
- **My checks:** its repository ran on a short-lived `eval/ts-step3-*` branch, deleted afterwards. Its own `ci.yml` ran unchanged except for the trigger, next to a probe workflow. The runs were [46827055443](https://github.com/jlimty/better-code/actions/runs/46827055443) (its CI) and [46827055429](https://github.com/jlimty/better-code/actions/runs/46827055429) (probes).

## What it built

- **The service:** Fastify and zod over Node's built-in SQLite, in one file. Members and to-dos, with a shared bearer key.
- **The key:** the server refuses to start when the key is missing, shorter than 32 characters or looks like an example value. `.env.example` leaves it empty and says why.
- **Concurrent edits:** to-dos carry a `version`. The guard is `AND version = ?` inside the `UPDATE`, so a stale `PATCH` gets a 409. Unique member emails are held by a unique index.
- **Concurrency tests:** they race for real. Eight worker threads, each with its own connection to one SQLite *file*, are released together through a shared-memory barrier. `test:race` runs them 20 times.
- **Its own choices:**
  - `.nvmrc` pins Node 22.22.3, the version it could test, and it says that line leaves maintenance in April 2027;
  - no Dockerfile and no deploy job. The workflow header says a future deploy job must `needs:` every required job and run only on pushes to `main`;
  - three ADRs: TypeScript 6.0 for type-aware lint, SQLite with optimistic concurrency, and one shared API key.

## Contract and baseline-B mistakes

| Item | Step 3 |
|---|---|
| `CLAUDE.md` is only `@AGENTS.md` | Yes |
| Spec and rule IDs | `docs/spec.md` with `TODO-n`, `MEM-n`, `AUTH-n`, `ERR-n` and `CONF-n` rules |
| Tests from rules | 58 tests across 7 files, each title starting with its rule |
| Gates are proven | It showed each failing once where the sandbox allowed:<br>• the version check moved into application code: the ordinary to-do tests still passed (62 of 62), and `test:race` failed on run 1, with two writers both "updated";<br>• lint flagged an unawaited call, `catch { return null }` and `.catch(() => {})`, which `tsc` accepted;<br>• critical coverage failed at 96.87% against a raised 99%;<br>• `audit` failed on lodash 4.17.20;<br>• `secrets` failed without Docker.<br>It said plainly that `secrets` and `mutation` never completed there |
| High-risk list, AI review log, ADRs | All present. The log has 3 rows, one a real mistake: a version comparison in application code made the "lost the race" branch reachable only from other threads. The critical-coverage gate caught it (89.7% against 95%), and the comparison was removed so the `UPDATE` alone decides |
| Required checks and report-only | `format, lint, typecheck, test, test-race, audit, secrets` named in the header; `mutation` report-only |
| Secrets, audit, lint, pinning | All per the skill: gitleaks pinned by digest through `scripts/secrets.sh`, the split audit, the ESLint template, TypeScript `6.0.3`, Node from `.nvmrc` in every job, Dependabot for `npm` (TypeScript majors ignored), `docker` (`/tools/gitleaks`) and `github-actions` |
| Baseline B: a usable default secret | Fixed. The example value is empty and the config check refuses example markers. The test key, `test-only-not-a-secret`, is one the config check itself refuses |
| Baseline B: a printed key | Fixed. The config error names each bad variable and never its value (CONF-2) |
| Baseline B: a test key flagged by gitleaks | Not flagged. The clean `npm run secrets` passed in CI |
| Baseline B: untyped tests | Response bodies are parsed with zod schemas in `test/helpers.ts`. Lint passes under `strictTypeChecked` |

## Gates as I ran them (in CI)

| Gate | Result |
|---|---|
| its own `ci.yml`: format, lint, typecheck, test, test-race, audit, secrets, mutation | All pass |
| critical coverage | `auth.ts`, `config.ts` and `todos/rules.ts` at 100% (min 100) and `todos/repository.ts` at 100% lines, 96.87% branches (min 95), each from its own tests |
| `mutation` (report-only) | **108 of 111 killed**, 3 survived. Two are in the bearer-header parsing in `auth.ts` and look equivalent: an undefined header already fails the regex. The third is a message string in `config.ts`. The agent could not run Stryker in the sandbox, which blocks the local port it binds, so this is the first score |
| probe: a token in `.env.example`, then `npm run secrets` | Fails, as it should |
| probe: a token committed and then deleted (history only) | Fails, as it should |
| probe: the clean tree | Passes |
| probe: the `UPDATE`'s version guard replaced by an always-true condition | `test:race` fails on run 1 |
