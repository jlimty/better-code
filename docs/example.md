# Example: a read-only audit

This is an audit with `better-code-typescript`. It ran before we added `Still at risk:` to the end of the report. The agent changed nothing. It reported what the project has, what's missing and what the missing checks would find today.

- **Project:** [`jlimty/atrip-all-in`](https://github.com/jlimty/atrip-all-in) at commit [`01f9df5`](https://github.com/jlimty/atrip-all-in/tree/01f9df574a854ff6d08c55e5e89b65bb3bedaf51). It's a Next.js 16 app with TypeScript 7.0.2, pnpm 9 and Vitest 4. It had no CI and no linter.
- **Agent:** Codex CLI 0.179.0 with `gpt-6.3-astra` at medium effort, on 22 December 2026. The audit took 162 seconds.
- **Afterwards:** every file still matched its starting checksum, and the [adoption check](evals/design.md#the-adoption-check) passed.

**Prompt**

> Use better-code-typescript to audit this repository's quality gates, CI and review instructions. Don't change anything.

**The agent's report**

We made the headings smaller and pointed the file links at GitHub. Nothing else was edited. To repeat the audit, follow [Audit a real repository](contributing.md#audit-a-real-repository) with the same commit and prompt.

> ### TypeScript quality audit
>
> **Overall assessment — significant gaps.** The repository has strict TypeScript and substantial automated test coverage, but lacks the enforcement and review controls specified by `better-code-typescript`.
>
> **No repository files were changed.** I ran checks and deliberately introduced failures in temporary copies, which I subsequently removed. The original working tree remains clean.
>
> #### 1. Baseline results
>
> Audited commit `01f9df5`, using pnpm 9.0.0 and Node.js 22.22.3.
>
> | Check | Result |
> |---|---|
> | Frozen lockfile installation, lifecycle scripts disabled | ✅ Passed |
> | `pnpm run check` | ❌ Missing command |
> | `pnpm typecheck` | ✅ Passed |
> | `CI=true pnpm test` | ❌ 1,260 passed, 1 failed, 3 skipped |
> | Production dependency audit | ❌ 38 moderate-or-worse advisories |
> | Development dependency audit | ❌ 3 high-or-worse advisories |
> | Gitleaks working tree scan | ✅ No findings |
> | Gitleaks history scan | ✅ No findings across two available commits |
>
> ##### Existing test failure
>
> **Confirmed time-dependent test failure** in [app/page.test.ts:1693](https://github.com/jlimty/atrip-all-in/blob/01f9df574a854ff6d08c55e5e89b65bb3bedaf51/app/page.test.ts#L1693).
>
> The test expects two held fare options. Its fixture expires on October 23, 2026, while the application evaluates availability against the current clock.
>
> - [app/page.test.ts:342](https://github.com/jlimty/atrip-all-in/blob/01f9df574a854ff6d08c55e5e89b65bb3bedaf51/app/page.test.ts#L342) — hardcoded expiration.
> - [app/OperatorConsole.tsx:1635](https://github.com/jlimty/atrip-all-in/blob/01f9df574a854ff6d08c55e5e89b65bb3bedaf51/app/OperatorConsole.tsx#L1635) — uses `Date.now()`.
>
> The failure reproduced independently. Moving the fixture expiration into the future in a temporary copy made all 68 tests in that file pass.
>
> I recommend controlling the clock in this test.
>
> #### 2. Quality gates
>
> | Control | Status | Evidence |
> |---|---|---|
> | Single command running all checks | ❌ Missing | [package.json:6–13](https://github.com/jlimty/atrip-all-in/blob/01f9df574a854ff6d08c55e5e89b65bb3bedaf51/package.json#L6-L13) |
> | Continue after failures and summarize them | ❌ Missing | No aggregate runner |
> | Strict TypeScript | ✅ Proven | [tsconfig.json:11](https://github.com/jlimty/atrip-all-in/blob/01f9df574a854ff6d08c55e5e89b65bb3bedaf51/tsconfig.json#L11). Injected type error rejected with TS2322 |
> | Failing test detection | ✅ Proven | [package.json:11](https://github.com/jlimty/atrip-all-in/blob/01f9df574a854ff6d08c55e5e89b65bb3bedaf51/package.json#L11). Injected incorrect expectation rejected |
> | Discarded error detection | ❌ Missing | All three injected catch patterns passed type-checking |
> | Floating promise detection | ❌ Missing | Injected unawaited async call passed |
> | 80% changed-line coverage per file | ❌ Missing | [vitest.config.ts:3–7](https://github.com/jlimty/atrip-all-in/blob/01f9df574a854ff6d08c55e5e89b65bb3bedaf51/vitest.config.ts#L3-L7) |
> | 80% changed-branch coverage per file | ❌ Missing | No coverage configuration |
> | Preserve existing total coverage | ❌ Missing | No baseline or minimum |
> | Prevent skipped tests | ❌ Proven gap | Injected `it.skip` passed under CI |
> | Prevent focused tests | 🟡 Partial | Injected `it.only` rejected under `CI=true` |
> | Reject empty test runs | ❌ Proven gap | [vitest.config.ts:5](https://github.com/jlimty/atrip-all-in/blob/01f9df574a854ff6d08c55e5e89b65bb3bedaf51/vitest.config.ts#L5) explicitly permits them |
> | Secret scanning | ❌ Missing | Standalone scans passed, no repository gate |
> | Dependency vulnerability scanning | ❌ Missing | Standalone audits found existing advisories |
> | Reject unavailable checks | ❌ Missing | No aggregate runner or tool availability policy |
> | Existing findings cannot increase | ❌ Missing | No recorded baselines |
> | Formatting | ⚪ Not applicable | No existing formatter identified |
>
> ##### Error handling
>
> A supplementary lint scan across 300 files found no floating promises under the standard `no-floating-promises` rule.
>
> However, there are 73 occurrences of `catch {` requiring assessment, alongside explicit discarded promise rejections such as [app/BookingPanel.tsx:1057](https://github.com/jlimty/atrip-all-in/blob/01f9df574a854ff6d08c55e5e89b65bb3bedaf51/app/BookingPanel.tsx#L1057).
>
> These are review candidates. Some may intentionally handle expected failures.
>
> ##### Coverage
>
> I measured coverage using a temporary installation of the matching Vitest V8 coverage provider, including TypeScript source files that tests never import.
>
> | Metric | Measured |
> |---|---:|
> | Lines | 75.29% |
> | Statements | 73.35% |
> | Functions | 79.16% |
> | Branches | 65.17% |
> | Files with executable lines and zero coverage | 20 |
>
> Examples include [proxy.ts](https://github.com/jlimty/atrip-all-in/blob/01f9df574a854ff6d08c55e5e89b65bb3bedaf51/proxy.ts), [app/layout.tsx](https://github.com/jlimty/atrip-all-in/blob/01f9df574a854ff6d08c55e5e89b65bb3bedaf51/app/layout.tsx) and [app/(workspace)/payments/page.tsx](https://github.com/jlimty/atrip-all-in/blob/01f9df574a854ff6d08c55e5e89b65bb3bedaf51/app/%28workspace%29/payments/page.tsx).
>
> These are provisional measurements from a suite containing one failure. The skill's 80% requirement applies to changed lines and branches in each file. Existing coverage should be preserved at its established baseline.
>
> ##### Skipped tests
>
> Three existing tests conditionally skip when Atlas credentials are absent.
>
> - [lib/atlas/client.test.ts:344](https://github.com/jlimty/atrip-all-in/blob/01f9df574a854ff6d08c55e5e89b65bb3bedaf51/lib/atlas/client.test.ts#L344)
> - [lib/booking/bookOne.test.ts:1267](https://github.com/jlimty/atrip-all-in/blob/01f9df574a854ff6d08c55e5e89b65bb3bedaf51/lib/booking/bookOne.test.ts#L1267)
> - [lib/booking/verifyAll.test.ts:929](https://github.com/jlimty/atrip-all-in/blob/01f9df574a854ff6d08c55e5e89b65bb3bedaf51/lib/booking/verifyAll.test.ts#L929)
>
> These should be explicitly separated from mandatory offline tests so CI can distinguish unavailable integration tests from accidental skips.
>
> #### 3. Dependency security
>
> **High priority.** The installed dependency graph exceeds both vulnerability thresholds specified by the skill.
>
> | Severity | Production | Development |
> |---|---:|---:|
> | Critical | 5 | 1 |
> | High | 12 | 2 |
> | Moderate | 21 | 6 |
> | Low | 4 | 1 |
>
> Reported remediation versions from `pnpm audit` include the following.
>
> | Package | Current | Reported fixed version |
> |---|---:|---:|
> | Next.js | 16.3.2 | 16.4.5 |
> | Zod | 4.4.3 | 4.6.6 |
> | Sharp | 0.35.3 | 0.35.5 |
> | Undici | 7.29.0 | 7.30.1 |
> | source-map-js | 1.2.1 | 1.2.2 |
> | semver | 7.8.5 | 7.8.6 |
> | Vite | 8.2.2 | 8.2.5 |
>
> Relevant declarations are in [package.json:14–36](https://github.com/jlimty/atrip-all-in/blob/01f9df574a854ff6d08c55e5e89b65bb3bedaf51/package.json#L14-L36) and [pnpm-lock.yaml:1456–1557](https://github.com/jlimty/atrip-all-in/blob/01f9df574a854ff6d08c55e5e89b65bb3bedaf51/pnpm-lock.yaml#L1456-L1557).
>
> The audit results identify affected dependency versions. Application-level exploitability and upgrade compatibility remain unverified.
>
> #### 4. CI and deployment
>
> No tracked CI workflow or Dependabot configuration was found.
>
> | Control | Status |
> |---|---|
> | Checks on every pull request | ❌ Missing from repository |
> | Same checks locally and in CI | ❌ Missing |
> | Full Git history for scanning and comparisons | ❌ Missing |
> | GitHub Actions pinned to commits | ⚪ No Actions configured |
> | Dependabot | ❌ Missing |
> | Disposable database for integration tests | ❌ Missing |
> | Deployment waits for checks | ⚪ Unverified |
> | Required branch protection checks | ⚪ Unverified |
>
> The deployment guidance at [README.md:174–176](https://github.com/jlimty/atrip-all-in/blob/01f9df574a854ff6d08c55e5e89b65bb3bedaf51/README.md#L174-L176) describes standard Next.js deployment. External hosting configuration and remote branch protection were outside the evidence available.
>
> ##### Database and concurrency
>
> The repository contains Supabase migrations and seven SQL test files, but `pnpm test` runs Vitest alone.
>
> There are concurrency-sensitive operations using PostgreSQL advisory locks, including:
>
> - [Order ownership migration:84](https://github.com/jlimty/atrip-all-in/blob/01f9df574a854ff6d08c55e5e89b65bb3bedaf51/supabase/migrations/20260829030404_order_reference_traveller_membership.sql#L84)
> - [Traveller replacement migration:29](https://github.com/jlimty/atrip-all-in/blob/01f9df574a854ff6d08c55e5e89b65bb3bedaf51/supabase/migrations/20260829085945_atomic_inquiry_traveller_replacement.sql#L29)
>
> I found no automated repeated, separate-connection concurrency test against PostgreSQL.
>
> Database tests and lock-removal experiments were **not run**. No database or container was started.
>
> The Atlas webhook also falls outside the primary TypeScript check through [tsconfig.json:32–35](https://github.com/jlimty/atrip-all-in/blob/01f9df574a854ff6d08c55e5e89b65bb3bedaf51/tsconfig.json#L32-L35). It has its own [strict Deno configuration](https://github.com/jlimty/atrip-all-in/blob/01f9df574a854ff6d08c55e5e89b65bb3bedaf51/supabase/functions/atlas-webhook/deno.json#L3), but no enforced Deno check was found.
>
> #### 5. Review and AI-agent instructions
>
> **All five core review controls are missing from tracked instructions.**
>
> Both `AGENTS.md` and `CLAUDE.md` are explicitly ignored at [.gitignore:38–39](https://github.com/jlimty/atrip-all-in/blob/01f9df574a854ff6d08c55e5e89b65bb3bedaf51/.gitignore#L38-L39). Documentation under `docs/` is also ignored at [.gitignore:47](https://github.com/jlimty/atrip-all-in/blob/01f9df574a854ff6d08c55e5e89b65bb3bedaf51/.gitignore#L47).
>
> The skill specifically requires preserving those choices. A tracked instruction section in `README.md` would therefore be appropriate.
>
> | Required instruction | Status |
> |---|---|
> | Run all checks after the final edit and fix regressions | ❌ Missing |
> | Never weaken checks, thresholds, exclusions or baselines | ❌ Missing |
> | Handle, log or rethrow errors | ❌ Missing |
> | Every behavior change requires a regression test | ❌ Missing |
> | Report checks, unfinished work and high-risk changes | ❌ Missing |
> | Document inline exceptions with a rule and reason | ❌ Missing |
> | Document implicit date, money and code formats | ❌ Missing |
>
> The existing [README testing section](https://github.com/jlimty/atrip-all-in/blob/01f9df574a854ff6d08c55e5e89b65bb3bedaf51/README.md#L165-L172) documents commands but does not establish these review obligations.
>
> Format documentation is particularly relevant here. For example, [orderRecovery.ts:51–54](https://github.com/jlimty/atrip-all-in/blob/01f9df574a854ff6d08c55e5e89b65bb3bedaf51/lib/booking/orderRecovery.ts#L51-L54) derives compact dates from digit strings, and [the order charge migration:1–12](https://github.com/jlimty/atrip-all-in/blob/01f9df574a854ff6d08c55e5e89b65bb3bedaf51/supabase/migrations/20260831012923_persist_order_charge_amount.sql#L1-L12) stores monetary amounts in minor units alongside three-letter currency codes.
>
> #### 6. Recommended priorities
>
> | Priority | Action |
> |---|---|
> | **P0** | Resolve the time-dependent test failure and investigate critical production advisories. |
> | **P1** | Introduce one local check command and run it on every pull request. |
> | **P1** | Enforce error handling, floating promise detection, test discovery and skipped-test controls. |
> | **P1** | Add secret and dependency scanning with explicit failure thresholds. |
> | **P1** | Establish total coverage baselines and per-file changed-code coverage gates. |
> | **P2** | Integrate Supabase SQL tests, concurrency tests and webhook type-checking. |
> | **P2** | Add tracked review instructions, Dependabot and deployment protection. |
>
> ##### Verification limitations
>
> The missing aggregate gate prevented end-to-end mutation proofs for coverage, synthetic secrets, deliberately vulnerable dependencies, unavailable tools and moved-file handling. I tested the available individual controls and measured current findings independently.
>
> I did not run paid evaluations, live Atlas operations, database services or deployment workflows. No existing findings were accepted or recorded as permanent exceptions.
>
> **Decisions left with you** include dependency upgrades beyond patch releases, mandatory branch protection, deployment gating and the treatment of credential-dependent integration tests.
>
> All existing tooling, versions, instructions and Git ignore rules have been preserved.
>
> **High-risk:** none. No code or configuration changes.
