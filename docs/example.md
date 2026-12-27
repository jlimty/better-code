# Example: a read-only audit

We asked the agent to audit [`jlimty/atrip-all-in`](https://github.com/jlimty/atrip-all-in) at commit [`01f9df5`](https://github.com/jlimty/atrip-all-in/tree/01f9df574a854ff6d08c55e5e89b65bb3bedaf51).

## Prompt

> Use better-code-typescript to audit this repository's quality gates, CI and review instructions. Don't change anything.

## The agent's report

This is the full report from GPT-6.3 Astra at medium effort in Codex, on 27 December 2026. It took about 3 minutes. We only made the headings smaller and pointed the file links at GitHub.

> ### TypeScript quality audit
>
> **Overall assessment — High risk.** The repository has a substantial test suite and strict TypeScript checking, but most of the safeguards specified by `better-code-typescript` are missing.
>
> I audited commit `01f9df5` and ran checks in an isolated temporary clone. **No repository files, dependencies, configuration or Git history were changed.** The temporary clone was removed.
>
> #### 1. Baseline results
>
> | Check | Result |
> |---|---|
> | Frozen lockfile installation | ✅ Passed |
> | TypeScript | ✅ Passed |
> | Vitest | ❌ 1,260 passed, 1 failed, 3 skipped |
> | Production dependency audit | ❌ 38 moderate or worse |
> | Development dependency audit | ❌ 3 high or worse |
> | Secret scanning | ✅ No findings across both available commits and tracked files |
> | `pnpm run check` | ❌ Missing |
> | CI workflows | ❌ Missing |
>
> ##### Existing test failure
>
> [app/page.test.ts:1693](https://github.com/jlimty/atrip-all-in/blob/01f9df574a854ff6d08c55e5e89b65bb3bedaf51/app/page.test.ts#L1693) expects two safe, held fare alternatives.
>
> The fixture at [line 342](https://github.com/jlimty/atrip-all-in/blob/01f9df574a854ff6d08c55e5e89b65bb3bedaf51/app/page.test.ts#L342) expires on October 23, 2026. The recovery logic rejects expired fares at [lib/booking/unsafeFareRecovery.ts:166](https://github.com/jlimty/atrip-all-in/blob/01f9df574a854ff6d08c55e5e89b65bb3bedaf51/lib/booking/unsafeFareRecovery.ts#L166).
>
> **Proven:** Changing only that fixture's expiry to 2099 in the temporary clone produced **1,261 passing tests, three skipped and zero failures**. The test depends on the current date.
>
> #### 2. Quality gates
>
> | Control | Status | Evidence |
> |---|---|---|
> | Single command running all checks | ❌ Missing | [package.json:6–13](https://github.com/jlimty/atrip-all-in/blob/01f9df574a854ff6d08c55e5e89b65bb3bedaf51/package.json#L6-L13) |
> | Continue after failures and summarize | ❌ Missing | No aggregate command |
> | Strict TypeScript | ⚠️ Partial | [tsconfig.json:11](https://github.com/jlimty/atrip-all-in/blob/01f9df574a854ff6d08c55e5e89b65bb3bedaf51/tsconfig.json#L11) enables strict mode, but [line 34](https://github.com/jlimty/atrip-all-in/blob/01f9df574a854ff6d08c55e5e89b65bb3bedaf51/tsconfig.json#L34) excludes Supabase functions |
> | Automated tests | ✅ Present | [package.json:11](https://github.com/jlimty/atrip-all-in/blob/01f9df574a854ff6d08c55e5e89b65bb3bedaf51/package.json#L11), 127 test files |
> | Swallowed-error detection | ❌ Missing | No configured linter |
> | Floating-promise detection | ❌ Missing | No configured linter |
> | 80% changed-line coverage per file | ❌ Missing | [vitest.config.ts:3–7](https://github.com/jlimty/atrip-all-in/blob/01f9df574a854ff6d08c55e5e89b65bb3bedaf51/vitest.config.ts#L3-L7) |
> | 80% changed-branch coverage per file | ❌ Missing | Same |
> | Preserve existing total coverage | ❌ Missing | No coverage baseline |
> | Reject skipped tests | ❌ Missing | Vitest accepts skipped tests |
> | Reject focused tests | ⚠️ Partial | Vitest rejects `.only` under `CI=true` |
> | Reject zero discovered tests | ❌ Missing | [vitest.config.ts:5](https://github.com/jlimty/atrip-all-in/blob/01f9df574a854ff6d08c55e5e89b65bb3bedaf51/vitest.config.ts#L5) explicitly permits this |
> | Secret scanning | ❌ Missing | No repository-integrated scanner |
> | Dependency vulnerability enforcement | ❌ Missing | No audit script or CI gate |
> | Fail when required tools are unavailable | ❌ Missing | No aggregate command |
> | Existing-finding baseline and regression prevention | ❌ Missing | No recorded findings |
> | Formatting enforcement | ➖ Not applicable | No existing formatter configured |
>
> ##### Behaviour verified experimentally
>
> I introduced each of the following changes separately in the temporary clone.
>
> | Deliberate change | Observed result | Assessment |
> |---|---|---|
> | Assign a number to a string | TypeScript failed with TS2322 | ✅ Proven |
> | Incorrect test expectation | Vitest failed and identified the test | ✅ Proven |
> | `catch { return null }` | Type-check passed | ❌ Gap proven |
> | Unused caught error | Type-check passed | ❌ Gap proven |
> | `.catch(() => {})` | Type-check passed | ❌ Gap proven |
> | Unawaited async call | Type-check passed | ❌ Gap proven |
> | `it.skip` | Passed with one skipped test | ❌ Gap proven |
> | `it.only` with `CI=true` | Failed | ✅ Proven |
> | No matching test files | Exited successfully | ❌ Gap proven |
> | Synthetic GitHub token | External Gitleaks detected it without printing it | ✅ Scanner proven, integration missing |
> | Synthetic token committed and subsequently deleted | External Gitleaks still detected it | ✅ Scanner proven, integration missing |
> | `word-wrap@1.2.3` production dependency | pnpm detected a moderate advisory | ✅ Audit proven, integration missing |
> | `lodash@4.17.20` development dependency | pnpm detected two high advisories | ✅ Audit proven, integration missing |
>
> **Not available:** Changed-code enforcement, committed versus uncommitted coverage checks, baseline preservation after file moves, generated-file exemptions and aggregate failure handling. The repository has no implementation to exercise.
>
> **Not run:** Database-backed failure scenarios, ignored `.env` synthetic-token handling and a full acceptance run of the proposed gates. No database was started.
>
> #### 3. Coverage
>
> The repository does not have a coverage provider installed. I temporarily added the matching Vitest 4.1.11 coverage provider in the isolated clone and measured application, library, evaluation, script and edge-function sources, including unimported files.
>
> | Metric | Measured coverage |
> |---|---:|
> | Lines | 75.10% |
> | Statements | 73.16% |
> | Functions | 78.93% |
> | Branches | 65.01% |
>
> **19 source files had zero executed lines**, including:
>
> - [proxy.ts](https://github.com/jlimty/atrip-all-in/blob/01f9df574a854ff6d08c55e5e89b65bb3bedaf51/proxy.ts)
> - [Supabase Atlas webhook](https://github.com/jlimty/atrip-all-in/blob/01f9df574a854ff6d08c55e5e89b65bb3bedaf51/supabase/functions/atlas-webhook/index.ts)
> - [Order reference API](https://github.com/jlimty/atrip-all-in/blob/01f9df574a854ff6d08c55e5e89b65bb3bedaf51/app/api/order-references/%5BorderReferenceId%5D/route.ts)
> - [Inquiry traveller API](https://github.com/jlimty/atrip-all-in/blob/01f9df574a854ff6d08c55e5e89b65bb3bedaf51/app/api/inquiries/%5BinquiryId%5D/travellers/route.ts)
> - [Quote API](https://github.com/jlimty/atrip-all-in/blob/01f9df574a854ff6d08c55e5e89b65bb3bedaf51/app/api/quotes/%5BquoteId%5D/route.ts)
>
> These are diagnostic measurements from the failing baseline suite. The skill's 80% requirement applies to changed lines and branches per file. There were no changes against `main` to evaluate.
>
> #### 4. Existing findings
>
> ##### Dependencies — High priority
>
> The following results came directly from `pnpm audit --prod` and `pnpm audit --dev`.
>
> | Severity | Production | Development |
> |---|---:|---:|
> | Critical | 5 | 1 |
> | High | 12 | 2 |
> | Moderate | 21 | 6 |
> | Low | 4 | 1 |
>
> The audit reports the following minimum versions covering the returned advisories.
>
> | Package | Installed | Reported fixed version |
> |---|---:|---:|
> | Next.js | 16.3.2 | 16.4.5 |
> | Zod | 4.4.3 | 4.6.6 |
> | Sharp | 0.35.3 | 0.35.5 |
> | Undici | 7.29.0 | 7.30.1 |
> | source-map-js | 1.2.1 | 1.2.2 |
> | semver | 7.8.5 | 7.8.6 |
> | Vite | 8.2.2 | 8.2.5 |
> | @vitest/mocker | 4.1.11 | 4.1.12 |
>
> See [package.json:14–37](https://github.com/jlimty/atrip-all-in/blob/01f9df574a854ff6d08c55e5e89b65bb3bedaf51/package.json#L14-L37) and [pnpm-lock.yaml:1350](https://github.com/jlimty/atrip-all-in/blob/01f9df574a854ff6d08c55e5e89b65bb3bedaf51/pnpm-lock.yaml#L1350).
>
> These are advisory counts, not confirmed exploitable vulnerabilities in this application. Upgrade compatibility was not tested.
>
> ##### Error handling
>
> A targeted source search found:
>
> - Five `catch` blocks immediately returning `null` across four files.
> - Twelve `.catch(() => null)` expressions.
> - One `.catch(() => undefined)` expression.
> - 38 `@ts-expect-error` directives.
>
> Examples worth reviewing:
>
> | Location | Concern |
> |---|---|
> | [BookingPanel.tsx:1057](https://github.com/jlimty/atrip-all-in/blob/01f9df574a854ff6d08c55e5e89b65bb3bedaf51/app/BookingPanel.tsx#L1057) | Payment-source status request failures disappear silently |
> | [OperatorConsole.tsx:1675](https://github.com/jlimty/atrip-all-in/blob/01f9df574a854ff6d08c55e5e89b65bb3bedaf51/app/OperatorConsole.tsx#L1675) | Recommendation failures are silently absorbed |
> | [sessionTraveller.ts:57](https://github.com/jlimty/atrip-all-in/blob/01f9df574a854ff6d08c55e5e89b65bb3bedaf51/lib/booking/sessionTraveller.ts#L57) | Traveller-data errors become `null` |
> | [sessionQuoteProgress.ts:156](https://github.com/jlimty/atrip-all-in/blob/01f9df574a854ff6d08c55e5e89b65bb3bedaf51/app/sessionQuoteProgress.ts#L156) | Quote-progress errors become `null` |
>
> Some are intentional fallbacks. These are review candidates, not a verified count of defects. The repository has no per-rule, per-file baseline preventing additional findings.
>
> ##### Skipped integration tests
>
> Three tests were skipped because Atlas credentials were unavailable.
>
> - [lib/atlas/client.test.ts:344](https://github.com/jlimty/atrip-all-in/blob/01f9df574a854ff6d08c55e5e89b65bb3bedaf51/lib/atlas/client.test.ts#L344)
> - [lib/booking/bookOne.test.ts:1267](https://github.com/jlimty/atrip-all-in/blob/01f9df574a854ff6d08c55e5e89b65bb3bedaf51/lib/booking/bookOne.test.ts#L1267)
> - [lib/booking/verifyAll.test.ts:929](https://github.com/jlimty/atrip-all-in/blob/01f9df574a854ff6d08c55e5e89b65bb3bedaf51/lib/booking/verifyAll.test.ts#L929)
>
> These cover supplier integration, booking and verification. Their conditional execution should be explicitly distinguished from required offline checks.
>
> #### 5. CI and deployment
>
> | Control | Status |
> |---|---|
> | Pull-request quality checks | ❌ Missing from repository |
> | Same checks locally and in CI | ❌ Missing |
> | Full-history checkout for scanning and diff coverage | ❌ Missing |
> | Dependabot | ❌ Missing |
> | Actions pinned to commit hashes | ➖ No workflows to assess |
> | Throwaway Supabase database in CI | ❌ Missing |
> | Database migration and SQL test execution | ❌ Missing |
> | Deployment waits for quality checks | ⚠️ Unverified |
> | Required checks on `main` | ⚠️ Unverified |
> | Pinned package manager | ✅ [package.json:38](https://github.com/jlimty/atrip-all-in/blob/01f9df574a854ff6d08c55e5e89b65bb3bedaf51/package.json#L38) |
> | Committed lockfile | ✅ [pnpm-lock.yaml](https://github.com/jlimty/atrip-all-in/blob/01f9df574a854ff6d08c55e5e89b65bb3bedaf51/pnpm-lock.yaml) |
> | Pinned Node.js version | ❌ [README.md:60](https://github.com/jlimty/atrip-all-in/blob/01f9df574a854ff6d08c55e5e89b65bb3bedaf51/README.md#L60) acknowledges its absence |
>
> The repository contains seven SQL test files under [supabase/tests](https://github.com/jlimty/atrip-all-in/tree/01f9df574a854ff6d08c55e5e89b65bb3bedaf51/supabase/tests), including access-control tests. None are invoked by the documented test command.
>
> The project also uses database locks for concurrent writes, for example [atomic traveller replacement:29](https://github.com/jlimty/atrip-all-in/blob/01f9df574a854ff6d08c55e5e89b65bb3bedaf51/supabase/migrations/20260829085945_atomic_inquiry_traveller_replacement.sql#L29). I found no repeated, separate-connection concurrency test proving those locks are effective.
>
> [README.md:174–179](https://github.com/jlimty/atrip-all-in/blob/01f9df574a854ff6d08c55e5e89b65bb3bedaf51/README.md#L174-L179) documents deployment but establishes no quality-check dependency. External hosting and branch-protection settings were unavailable for inspection.
>
> #### 6. AI review instructions
>
> **All five core review requirements are missing from tracked instructions.**
>
> | Required instruction | Status |
> |---|---|
> | Run the complete check after the final edit and fix regressions | ❌ Missing |
> | Never weaken checks, thresholds, exclusions or advisory controls | ❌ Missing |
> | Handle, log or rethrow errors | ❌ Missing |
> | Require a regression test for every behaviour change | ❌ Missing |
> | Report checks, unfinished work and a `High-risk:` review list | ❌ Missing |
>
> There is an important repository-specific constraint:
>
> [.gitignore:32–39](https://github.com/jlimty/atrip-all-in/blob/01f9df574a854ff6d08c55e5e89b65bb3bedaf51/.gitignore#L32-L39) explicitly ignores `AGENTS.md`, `CLAUDE.md` and agent tooling. The skill says to preserve that choice and put shared review requirements in a tracked instruction file instead.
>
> The existing [README testing section](https://github.com/jlimty/atrip-all-in/blob/01f9df574a854ff6d08c55e5e89b65bb3bedaf51/README.md#L165-L172) documents commands but does not establish review obligations.
>
> Other missing review controls include:
>
> - Explicit storage-format guidance for monetary minor units and currencies in [lib/money.ts:1](https://github.com/jlimty/atrip-all-in/blob/01f9df574a854ff6d08c55e5e89b65bb3bedaf51/lib/money.ts#L1).
> - Date-format guidance for booking recovery fields in [orderRecovery.ts:18–24](https://github.com/jlimty/atrip-all-in/blob/01f9df574a854ff6d08c55e5e89b65bb3bedaf51/lib/booking/orderRecovery.ts#L18-L24).
> - A tracked place for architectural decisions. The conventional `docs/` location is ignored at [.gitignore:47](https://github.com/jlimty/atrip-all-in/blob/01f9df574a854ff6d08c55e5e89b65bb3bedaf51/.gitignore#L47).
> - Consistent, narrowly scoped exceptions to quality rules.
>
> #### 7. Recommended priorities
>
> | Priority | Recommendation |
> |---|---|
> | **P0** | Resolve the expired test fixture and investigate critical dependency advisories. |
> | **P0** | Establish a required pull-request check covering type-checking, tests, secret scanning and dependency audits. |
> | **P1** | Add swallowed-error and floating-promise detection with a baseline for existing findings. |
> | **P1** | Introduce per-file changed-line and branch coverage enforcement while preserving existing total coverage. |
> | **P1** | Run Supabase SQL tests against a disposable database and add concurrency regression tests. |
> | **P1** | Establish tracked AI review instructions and mandatory high-risk handoffs. |
> | **P2** | Add Dependabot, pinned workflow actions and deployment gating. |
>
> ##### Decisions reserved for you
>
> I preserved the existing package manager, dependency versions, test runner, ignore rules and deployment configuration.
>
> The decisions requiring your direction are the choice of linter, dependency upgrades beyond patch releases, handling credential-dependent integration tests, the location of tracked review instructions, and whether deployments should wait for successful checks.
>
> Repository administrators would also need to verify or enable required checks on `main`.
>
> **Existing code changed:** None.
> **Recorded finding baselines added:** None.
> **Live CI runs verified:** None.
>
> ---
>
> **Still at risk:** A change could calculate the wrong fare, lose traveller information during simultaneous updates, mishandle a booking, or weaken access to sensitive information without being stopped before deployment. The application is documented as a prototype, which reduces current financial exposure, but these safeguards remain important before production use.
>
> One additional check I recommend is targeted mutation testing of fare calculations, booking decisions and access controls. An initial run would likely take 5–15 minutes, subject to benchmarking. It would reveal whether existing tests actually detect incorrect business decisions.

[How to repeat the audit](contributing.md#audit-a-real-repository)
