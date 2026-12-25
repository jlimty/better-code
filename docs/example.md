# Example: a read-only audit

We asked the agent to audit [`jlimty/atrip-all-in`](https://github.com/jlimty/atrip-all-in) at commit [`01f9df5`](https://github.com/jlimty/atrip-all-in/tree/01f9df574a854ff6d08c55e5e89b65bb3bedaf51).

## Prompt

> Use better-code-typescript to audit this repository's quality gates, CI and review instructions. Don't change anything.

## The agent's report (shortened)

> ### TypeScript quality audit
>
> #### 1. Baseline results
>
> | Check | Result |
> |---|---|
> | `pnpm typecheck` | ✅ Passed |
> | `CI=true pnpm test` | ❌ 1,260 passed, 1 failed, 3 skipped |
>
> **Confirmed time-dependent test failure** in [app/page.test.ts:1693](https://github.com/jlimty/atrip-all-in/blob/01f9df574a854ff6d08c55e5e89b65bb3bedaf51/app/page.test.ts#L1693).
>
> The test expects two held fare options. Its fixture expires on October 23, 2026, while the application evaluates availability against the current clock.
>
> I recommend controlling the clock in this test.
>
> #### 2. Quality gates
>
> | Control | Status | Evidence |
> |---|---|---|
> | Single command running all checks | ❌ Missing | [package.json:6–13](https://github.com/jlimty/atrip-all-in/blob/01f9df574a854ff6d08c55e5e89b65bb3bedaf51/package.json#L6-L13) |
> | Failing test detection | ✅ Proven | [package.json:11](https://github.com/jlimty/atrip-all-in/blob/01f9df574a854ff6d08c55e5e89b65bb3bedaf51/package.json#L11). Injected incorrect expectation rejected |
> | Discarded error detection | ❌ Missing | All three injected catch patterns passed type-checking |
> | Prevent skipped tests | ❌ Proven gap | Injected `it.skip` passed under CI |
> | Reject empty test runs | ❌ Proven gap | [vitest.config.ts:5](https://github.com/jlimty/atrip-all-in/blob/01f9df574a854ff6d08c55e5e89b65bb3bedaf51/vitest.config.ts#L5) explicitly permits them |
> | Dependency vulnerability scanning | ❌ Missing | Standalone audits found existing advisories |
>
> #### 3. Dependency security
>
> | Severity | Production | Development |
> |---|---:|---:|
> | Critical | 5 | 1 |
> | High | 12 | 2 |
>
> The audit results identify affected dependency versions. Application-level exploitability and upgrade compatibility remain unverified.
>
> #### 4. CI and deployment
>
> No tracked CI workflow or Dependabot configuration was found.
>
> The repository contains Supabase migrations and seven SQL test files, but `pnpm test` runs Vitest alone.
>
> Database tests and lock-removal experiments were **not run**. No database or container was started.
>
> #### 5. Review and AI-agent instructions
>
> Both `AGENTS.md` and `CLAUDE.md` are explicitly ignored at [.gitignore:38–39](https://github.com/jlimty/atrip-all-in/blob/01f9df574a854ff6d08c55e5e89b65bb3bedaf51/.gitignore#L38-L39).
>
> The skill specifically requires preserving those choices. A tracked instruction section in `README.md` would therefore be appropriate.
>
> #### 6. Recommended priorities
>
> | Priority | Action |
> |---|---|
> | **P0** | Resolve the time-dependent test failure and investigate critical production advisories. |
> | **P1** | Introduce one local check command and run it on every pull request. |
> | **P1** | Add secret and dependency scanning with explicit failure thresholds. |
> | **P2** | Add tracked review instructions, Dependabot and deployment protection. |
>
> **Decisions left with you** include dependency upgrades beyond patch releases, mandatory branch protection, deployment gating and the treatment of credential-dependent integration tests.

[How to repeat the audit](contributing.md#audit-a-real-repository)
