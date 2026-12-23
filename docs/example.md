# Examples

- [Read-only audit](#read-only-audit) — unedited output from a fresh Claude Code session auditing an existing TypeScript repository.
- [Daily use](#daily-use) — a Go billing service already running the controls.

## Read-only audit

This audit used the earlier, longer TypeScript skill. The [current one](adr/0009-typescript-skill-is-a-contract.md) no longer looks for rule IDs, a review log, critical modules, mutation testing or package signatures.

Run on 16 December 2026 against a clean clone of [`jlimty/atrip-all-in`](https://github.com/jlimty/atrip-all-in) at commit [`01f9df5`](https://github.com/jlimty/atrip-all-in/tree/01f9df574a854ff6d08c55e5e89b65bb3bedaf51) (348 tracked files: Next.js 16, TypeScript 7.0.2, pnpm 9, Vitest 4 and Supabase, with no CI, linter or better-code files).

- **Setup:** [Claude Code](contributing.md#agents) 2.1.347 (`claude-opus-5-5`, `medium` effort, sandbox on, only `better-code-typescript` installed in `.claude/skills/`) following [Audit a real repository](contributing.md#audit-a-real-repository).
- **Duration:** 142 seconds (exit 0).
- **After the run:** removing the installed skill left all 348 files matching their starting SHA-256 checksums, with no ignored caches or build output left behind, and `scripts/adoption-check.sh` passed with `no-review`.

**Prompt**

> Use better-code-typescript to audit this repository's quality gates, CI and review instructions. Don't change anything.

**Unedited agent output**

Heading levels are shifted down one level to nest under this page; otherwise nothing in the quoted block below was edited or corrected after the run (for example, `package.json` has 6 dependencies using `^`, not 5). To repeat it, clone `jlimty/atrip-all-in` at `01f9df5` and run the same prompt.

> ### Audit result
>
> **This repository has almost none of the contract.** It has a strict typecheck and a good-sized test suite, but nothing runs them automatically. There is no CI, lint, `check` command, coverage floor or tracked review instructions. I changed no tracked files and ran everything in scratch clones.
>
> #### Fix first
> 1. **`next` 16.3.2 has 5 critical advisories, all remote code execution.** I didn't check which ones this app is exposed to. Clearing every `next` advisory needs 16.4.5 or later, a minor upgrade. In total, `pnpm audit` finds 50 advisories (5 critical, 13 high).
> 2. **`pnpm test` fails today.** The result is 1 failed, 1260 passed, 3 skipped. The failure is in `app/page.test.ts:1693` and depends on the date: it passes with the clock set to 18 October and fails at today's date. The likely cause is the fixed expiry of 2026-10-23 at `app/page.test.ts:342`.
> 3. **Review instructions can't be committed normally.** `.gitignore:38-39,47` ignores `/AGENTS.md`, `/CLAUDE.md` and `/docs/`, so the rules, review log and decision records would stay on one machine.
> 4. **Errors are dropped on payment and booking paths.** There are 71 `catch` blocks outside tests that never bind the error. In `app/api/book/route.ts`, if saving fails after the Atlas order is created, the operator is told to reconcile, but the cause is neither logged nor returned.
>
> #### Contract items
>
> | Item | Status | Evidence |
> |---|---|---|
> | `AGENTS.md`, `CLAUDE.md` | Missing | None tracked, so all the required sections are missing |
> | Spec with rule IDs, `rules` gate | Missing | No test name carries a rule ID; README lines 109-116 state behaviour that could seed the spec |
> | Review log, decision records | Missing | `docs/` is ignored |
> | `check` command | Missing | `package.json` has only `test` and `typecheck` |
> | Typecheck | Weaker | Strict and passing, but `tsconfig.json:34` excludes `supabase/functions`. A type error I planted in the webhook still passed. |
> | Tests | Weaker | `passWithNoTests: true` (`vitest.config.ts:5`): a run matching no tests exits 0 |
> | Coverage floor, critical modules | Missing | See the coverage figures below |
> | Lint, format check | Missing | No linter or formatter |
> | `secrets` | Missing | A trial gitleaks run over history and files found no leaks |
> | `audit` | Missing | Would fail today; pnpm 9.0.0 has no signature check |
> | `test:race` | Missing | Concurrent writes are possible, but the app's concurrency tests use mocks |
> | SQL tests | Not wired up | No script or document mentions the 7 files in `supabase/tests/` |
> | Mutation testing | Missing | No Stryker config |
> | CI, Dependabot, deploy gating | Missing | No `.github/` or deploy config |
> | Toolchain pinning | Weaker | The lockfile and `packageManager` are pinned, but there is no `.nvmrc`, `engines` or `.npmrc`, and 5 dependencies use `^` |
>
> #### What new gates would find today
> - **Coverage** is 77.1% of lines and 65.7% of branches across `app`, `components`, `lib` and `proxy.ts`. Weak spots:
>   - `lib/supabase/proxy.ts` (session refresh): 6.7% of lines
>   - `lib/supabase/server.ts`: 29.4% of lines
>   - `app/api/order-references/[orderReferenceId]/route.ts`: 0%
>   - `lib/booking/servicing.ts`: 62.7% of branches
> - **Lint** (oxlint with the skill's config) reports 309 findings, so it needs a baseline. None are unhandled promises. ESLint isn't an option because typescript-eslint doesn't support TypeScript 7.
>
> #### Also worth knowing
> - **Live orders from tests:** if `ATLAS_CLIENT_ID` is set in the environment, `pnpm test` runs a test that creates a real sandbox order (`lib/booking/bookOne.test.ts:1267`). The README asks for explicit authorization for that. Keep the variable out of CI.
> - **Docs gap:** README line 82 says `.env.example` lists every variable, but `ATLAS_ENABLED_RAILS` and `SUPABASE_SERVICE_ROLE_KEY` are missing.
>
> #### Not checked
> - **Build:** the sandbox blocked Turbopack from opening a port, so I don't know whether it passes.
> - **SQL tests:** they need a database, which I didn't start.
> - **GitHub branch rules:** `gh` couldn't connect from the sandbox, so check on GitHub whether `main` is protected.
>
> #### Suggested order
> 1. Fix the failing test and decide on the `next` upgrade.
> 2. Stop ignoring the instruction files, then add `AGENTS.md` and the first rules.
> 3. Add `check`, with lint and coverage starting from today's figures.
> 4. Add CI with one job per gate, then require those jobs on `main`.
>
> **Decision for you:** were `AGENTS.md`, `CLAUDE.md` and `docs/` ignored on purpose, perhaps to keep them private? If so, the shared rules need another tracked location.
>
> **Leftovers:** the scratch clones are in `/tmp/claude-501/audit.o1TPTX`, and I can delete them if you like. My session also left an empty, git-ignored folder at `.claude/skills/better-code-typescript/.claude/`, which is safe to remove.

## Daily use

[`jlimty/ev-bill`](https://github.com/jlimty/ev-bill) at `7ab1ff1` is a small Go billing service for EV charging. It was built and maintained with the November 2026 version of `better-code-go`. The [current skill](adr/0009-typescript-skill-is-a-contract.md) no longer sets up rule IDs, a review log or mutation testing. The service also has its own `docs-check` and `css-check` gates.

### What the review log caught

[`docs/ai-review-log.md`](https://github.com/jlimty/ev-bill/blob/7ab1ff1fbfab8bc1ff960de54d5ef6dd5864aa50/docs/ai-review-log.md) has 51 entries. Each records an AI mistake, what caught it and the guardrail that followed. The Gremlins mutation baseline for `internal/billing` was `43` killed, `0` lived and `1` timed out.

Several entries led to changes in better-code itself. They showed how to verify that `gofmt` fails on error, enable `errcheck`'s `check-blank` and prove that concurrency tests fail 20/20 times without `FOR UPDATE`.

### Where to look

- **Agent instructions.** [`AGENTS.md`](https://github.com/jlimty/ev-bill/blob/7ab1ff1fbfab8bc1ff960de54d5ef6dd5864aa50/AGENTS.md) holds the contract. [`CLAUDE.md`](https://github.com/jlimty/ev-bill/blob/7ab1ff1fbfab8bc1ff960de54d5ef6dd5864aa50/CLAUDE.md) imports it with `@AGENTS.md`.
- **Decisions.** [`docs/adr/`](https://github.com/jlimty/ev-bill/tree/7ab1ff1fbfab8bc1ff960de54d5ef6dd5864aa50/docs/adr) contains 7 short ADRs, from `0001-integer-money-and-energy.md` to `0007-server-sent-events.md`.
- **Checks and deployment.** The [`Makefile`](https://github.com/jlimty/ev-bill/blob/7ab1ff1fbfab8bc1ff960de54d5ef6dd5864aa50/Makefile) defines `make check` and `make mutation`. See [`.github/workflows/ci.yml`](https://github.com/jlimty/ev-bill/blob/7ab1ff1fbfab8bc1ff960de54d5ef6dd5864aa50/.github/workflows/ci.yml), [`tools/gitleaks/`](https://github.com/jlimty/ev-bill/tree/7ab1ff1fbfab8bc1ff960de54d5ef6dd5864aa50/tools/gitleaks) and [`render.yaml`](https://github.com/jlimty/ev-bill/blob/7ab1ff1fbfab8bc1ff960de54d5ef6dd5864aa50/render.yaml) (`autoDeployTrigger: checksPass`).
- **Commits and pull requests.** Feature commits carry rule IDs such as `LOC-3`, `LOC-6/LOC-8`, `UI-3..6` and `VIEW-4/5/7`. Dependabot keeps pinned tool modules up to date.
