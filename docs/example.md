# Example: a read-only audit

We asked the agent to audit a prototype travel app that staff use to quote and book group flights: [`jlimty/atrip-all-in`](https://github.com/jlimty/atrip-all-in) at commit [`01f9df5`](https://github.com/jlimty/atrip-all-in/tree/01f9df574a854ff6d08c55e5e89b65bb3bedaf51).

## 1. Ask for the audit

> Use better-code-typescript to audit this repository's quality gates, CI and review instructions. Don't change anything.

## 2. If you can’t read code, ask what it means

The full report is written for developers. When the audit is done, type this in the same chat:

> I own this app and I can't read code. In a few sentences, what does this report mean for me, what didn't it check, and what should I ask for first?

This is the agent’s answer about the travel app:

> **What it means for you:** Your app has a substantial set of tests, but important mistakes could still reach customers unnoticed. The audit found five critical and 12 high-severity security warnings in software your app relies on. Nothing was fixed during the audit.
>
> **What it didn't check:** Whether those security weaknesses can actually be exploited, whether customer data and payments are properly protected, or whether simultaneous bookings could cause duplicates. This was a code-quality audit, not a full security audit.
>
> **What to ask for first:** Send your developer this:
>
> > Please investigate and fix the critical and high-severity security warnings first, fix the failing test, and arrange a security review covering customer data, payments and booking integrity. Then put automatic checks in place to prevent future problems reaching customers. Please report back in plain English with what was fixed and what risks remain.

“Exploited” means that someone uses a weakness to attack the app. For this example, we asked in a new chat that had only the report.

## Words in the report

- **Quality gate:** an automatic check that a change must pass.
- **CI:** a service, such as GitHub, that runs the checks by itself on every change. `CI=true` means the agent ran a check the way CI would.
- **Swallowed error:** the code hits a problem and tells nobody.
- **Promise:** a task the code starts that finishes later. If nothing waits for it, nobody may notice that it failed.
- **Changed-line and changed-branch coverage:** how much of the new or changed code the tests run, counted for each file. A branch is one side of a choice, such as an `if` being true or false.
- **Baseline:** a record of how things stand today, so that a check fails only when they get worse.

## The agent's report

This is the full report from GPT-6.3 Astra at medium effort in Codex, on 30 December 2026. It took about 3 minutes. The agent worked in a copy with no connection to GitHub. We only made the headings smaller and pointed the file links at GitHub.

> ### TypeScript quality audit
>
> **The repository has a substantial test suite and strict TypeScript checking, but lacks automated enforcement of most of the `better-code-typescript` safeguards.** There is also an existing test failure and a significant dependency security backlog.
>
> I performed the audit in a disposable copy at commit `01f9df5`, using the existing dependencies and pnpm 9.0.0. **No repository files, including ignored files, were changed.** The temporary copy has been removed.
>
> #### 1. Existing checks
>
> | Command | Result |
> |---|---|
> | `pnpm typecheck` | ✅ Passed |
> | `CI=true pnpm test` | ❌ 1 failed, 1,260 passed, 3 skipped |
> | `pnpm run check` | ❌ Command missing |
> | `pnpm audit --prod` | ❌ 38 moderate-or-higher advisories |
> | `pnpm audit` | ❌ 51 advisories across all severities |
> | Gitleaks working directory scan | ✅ No findings |
> | Gitleaks Git history scan | ✅ No findings across both available commits |
> | Vitest coverage | ❌ Coverage provider missing |
>
> ##### Existing test failure
>
> [app/page.test.ts:1693](https://github.com/jlimty/atrip-all-in/blob/01f9df574a854ff6d08c55e5e89b65bb3bedaf51/app/page.test.ts#L1693) expects two safe, held fare alternatives. Instead, the application reports that no safe alternatives remain.
>
> I reproduced the failure independently and identified a time-dependent fixture at [app/page.test.ts:342](https://github.com/jlimty/atrip-all-in/blob/01f9df574a854ff6d08c55e5e89b65bb3bedaf51/app/page.test.ts#L342). Its verification session expires on 23 October 2026.
>
> Changing only that expiry to October 2027 in the disposable copy made **all 68 tests in the file pass**.
>
> The test should use a controlled clock or a relative expiry. I left it unchanged.
>
> #### 2. Quality gates
>
> | Control | Status | Evidence |
> |---|---|---|
> | Single command running all checks | ❌ Missing | [package.json:6–13](https://github.com/jlimty/atrip-all-in/blob/01f9df574a854ff6d08c55e5e89b65bb3bedaf51/package.json#L6-L13) |
> | Continue after failures and report each failed check | ❌ Missing | No aggregate command |
> | Strict TypeScript | ✅ Present | [tsconfig.json:11](https://github.com/jlimty/atrip-all-in/blob/01f9df574a854ff6d08c55e5e89b65bb3bedaf51/tsconfig.json#L11) |
> | Type-check all application code | ⚠️ Weaker | [tsconfig.json:32–35](https://github.com/jlimty/atrip-all-in/blob/01f9df574a854ff6d08c55e5e89b65bb3bedaf51/tsconfig.json#L32-L35) excludes Supabase functions |
> | Automated tests | ✅ Present | [package.json:11](https://github.com/jlimty/atrip-all-in/blob/01f9df574a854ff6d08c55e5e89b65bb3bedaf51/package.json#L11) |
> | Reject swallowed errors | ❌ Missing | [package.json:28–37](https://github.com/jlimty/atrip-all-in/blob/01f9df574a854ff6d08c55e5e89b65bb3bedaf51/package.json#L28-L37) has no linter |
> | Reject unattended promises | ❌ Missing | No promise-checking rules |
> | Reject skipped tests | ❌ Missing | Experiment confirmed |
> | Reject focused tests | ⚠️ Weaker | Vitest rejects `.only` with `CI=true`, but no CI is configured |
> | Fail when no tests run | ❌ Missing | [vitest.config.ts:5](https://github.com/jlimty/atrip-all-in/blob/01f9df574a854ff6d08c55e5e89b65bb3bedaf51/vitest.config.ts#L5) explicitly permits this |
> | 80% changed-line coverage per file | ❌ Missing | [vitest.config.ts:3–7](https://github.com/jlimty/atrip-all-in/blob/01f9df574a854ff6d08c55e5e89b65bb3bedaf51/vitest.config.ts#L3-L7) |
> | 80% changed-branch coverage per file | ❌ Missing | Same configuration |
> | Overall source coverage minimum | ❌ Missing | No coverage configuration or baseline |
> | Prevent increases in existing findings | ❌ Missing | No recorded findings or comparison mechanism |
> | Secret scanning including Git history | ❌ Missing | No configured scanner or script |
> | Dependency vulnerability thresholds | ❌ Missing | No audit script |
> | Fail when required tools cannot run | ⚠️ Weaker | Missing compiler fails, but empty test runs succeed |
> | Formatting check | — Not applicable | No existing formatter configured |
> | Documented, justified inline exceptions | ❌ Missing | No shared review policy |
>
> ##### What the missing checks would find today
>
> - **72 `catch {` occurrences across 48 non-test TypeScript files.** These are candidates for review, not 72 confirmed bugs. Examples include [sessionTraveller.ts:57–64](https://github.com/jlimty/atrip-all-in/blob/01f9df574a854ff6d08c55e5e89b65bb3bedaf51/lib/booking/sessionTraveller.ts#L57-L64).
> - A promise rejection silently discarded at [BookingPanel.tsx:1057](https://github.com/jlimty/atrip-all-in/blob/01f9df574a854ff6d08c55e5e89b65bb3bedaf51/app/BookingPanel.tsx#L1057).
> - Three conditionally skipped supplier integration tests at [client.test.ts:344](https://github.com/jlimty/atrip-all-in/blob/01f9df574a854ff6d08c55e5e89b65bb3bedaf51/lib/atlas/client.test.ts#L344), [verifyAll.test.ts:929](https://github.com/jlimty/atrip-all-in/blob/01f9df574a854ff6d08c55e5e89b65bb3bedaf51/lib/booking/verifyAll.test.ts#L929) and [bookOne.test.ts:1267](https://github.com/jlimty/atrip-all-in/blob/01f9df574a854ff6d08c55e5e89b65bb3bedaf51/lib/booking/bookOne.test.ts#L1267).
> - An unchecked edge function at [atlas-webhook/index.ts:1](https://github.com/jlimty/atrip-all-in/blob/01f9df574a854ff6d08c55e5e89b65bb3bedaf51/supabase/functions/atlas-webhook/index.ts#L1).
> - Unknown overall and changed-code coverage. The required coverage provider is absent.
>
> The supplier tests have legitimate external dependencies. They should have an explicit integration-test policy, particularly because some operations can change supplier-side state.
>
> #### 3. Mistakes I deliberately introduced
>
> Each experiment was performed in a disposable copy. Because the existing suite already has a failure, I used isolated tests where necessary to distinguish detection of each mistake from that existing failure.
>
> | What I did | Did the project notice? | What could happen |
> |---|---|---|
> | Assigned text to a number | ✅ Yes | Type mistakes are caught before release |
> | Made a test expect the wrong answer | ✅ Yes | Incorrect behaviour produces a visible failure |
> | Discarded an error and returned an empty result | ❌ No | Missing information could look like a successful operation |
> | Caught an error without examining it | ❌ No | The cause of a failure could disappear |
> | Added a promise handler that ignored failures | ❌ No | A failed operation could go unnoticed |
> | Started an asynchronous operation without waiting for it | ❌ No | The app could report success too early |
> | Added a source file that no test exercised | ❌ No | Entire features could ship untested |
> | Added an untested function beside tested code | ❌ No | A new calculation could silently be wrong |
> | Tested only one outcome of a decision | ❌ No | An important alternative path could break |
> | Switched off a passing test with `it.skip` | ❌ No | A regression could escape detection |
> | Restricted execution using `it.only` with CI enabled | ✅ Yes | Vitest rejected the focused test |
> | Selected a nonexistent test file | ❌ No | An empty test run could appear successful |
> | Added a fake GitHub token | ❌ No built-in check. Standalone Gitleaks caught it | Credentials could enter the repository |
> | Committed the fake token and subsequently deleted it | ❌ No built-in check. Standalone Gitleaks caught the history entry | Deleted credentials could remain accessible |
> | Put the fake token in an ignored `.env` | ✅ Git ignored it | Local configuration stays outside ordinary commits |
> | Introduced vulnerable `word-wrap@1.2.3` | ❌ No built-in check. Standalone audit identified it | A vulnerable production dependency could ship |
> | Introduced vulnerable `lodash@4.17.20` as a development dependency | ❌ No built-in check. Standalone audit identified it | Development tooling could introduce security risks |
> | Removed the TypeScript compiler from the expected location | ✅ Yes | The type-check command failed visibly |
>
> All three coverage experiments passed the existing type-check and isolated test commands both before and after committing the changes.
>
> The dependency experiments used isolated lockfile fixtures. No vulnerable packages were installed.
>
> #### 4. Dependency security
>
> The existing lockfile produced the following results using pnpm's advisory database.
>
> | Severity | Production dependencies | All dependencies |
> |---|---:|---:|
> | Critical | 5 | 6 |
> | High | 12 | 13 |
> | Moderate | 21 | 27 |
> | Low | 4 | 5 |
> | **Total** | **42** | **51** |
>
> The skill's proposed thresholds would currently flag **40 advisories** across production and development dependencies.
>
> | Package | Installed | Priority |
> |---|---|---|
> | Next.js | [16.3.2](https://github.com/jlimty/atrip-all-in/blob/01f9df574a854ff6d08c55e5e89b65bb3bedaf51/package.json#L22) | Critical |
> | Vite | [8.2.2](https://github.com/jlimty/atrip-all-in/blob/01f9df574a854ff6d08c55e5e89b65bb3bedaf51/pnpm-lock.yaml#L1557) | Critical |
> | Sharp | [0.35.3](https://github.com/jlimty/atrip-all-in/blob/01f9df574a854ff6d08c55e5e89b65bb3bedaf51/pnpm-lock.yaml#L1461) | High |
> | Undici | [7.29.0](https://github.com/jlimty/atrip-all-in/blob/01f9df574a854ff6d08c55e5e89b65bb3bedaf51/pnpm-lock.yaml#L1533) | High |
> | source-map-js | [1.2.1](https://github.com/jlimty/atrip-all-in/blob/01f9df574a854ff6d08c55e5e89b65bb3bedaf51/pnpm-lock.yaml#L1473) | High |
> | Zod | [4.4.3](https://github.com/jlimty/atrip-all-in/blob/01f9df574a854ff6d08c55e5e89b65bb3bedaf51/pnpm-lock.yaml#L1646) | High |
> | Semver | [7.8.5](https://github.com/jlimty/atrip-all-in/blob/01f9df574a854ff6d08c55e5e89b65bb3bedaf51/pnpm-lock.yaml#L1456) | Moderate |
>
> Next.js alone accounts for 19 reported advisories. The audit identifies fixes for its critical advisories through version 16.4.1.
>
> These are dependency advisory matches. I did not determine whether individual vulnerabilities are exploitable in this application or test upgrade compatibility.
>
> **No existing advisory acceptance records or vulnerability baselines were found.**
>
> #### 5. CI and deployment
>
> There is no tracked CI configuration in this repository.
>
> | Control | Status |
> |---|---|
> | Checks on every pull request | ❌ Missing |
> | Same checks locally and in CI | ❌ Missing |
> | Frozen-lockfile CI installation | ❌ Missing |
> | Full-history checkout for secret and coverage checks | ❌ Missing |
> | Disposable database for integration tests | ❌ Missing |
> | Automated dependency updates through Dependabot | ❌ Missing |
> | GitHub Actions pinned to commit hashes | — No actions configured |
> | Deployment waits for successful checks | ⚠️ Unverified |
> | Required checks and branch protection | ⚠️ Unverified |
>
> The [deployment instructions](https://github.com/jlimty/atrip-all-in/blob/01f9df574a854ff6d08c55e5e89b65bb3bedaf51/README.md#L174-L178) describe standard Next.js hosting. They do not establish a deployment gate.
>
> No Git remote is configured in this checkout, so I could not verify hosted CI, branch protection, deployment settings or whether this repository is hosted on GitHub.
>
> ##### Database concurrency
>
> This deserves particular attention for a booking application.
>
> There is an existing concurrency test at [repository.test.ts:340–353](https://github.com/jlimty/atrip-all-in/blob/01f9df574a854ff6d08c55e5e89b65bb3bedaf51/lib/operations/repository.test.ts#L340-L353), but it uses a fake database that returns the same trip ID for both calls.
>
> The repository also contains a real database uniqueness constraint at [20260829030031_lock_order_reference_ownership.sql:17](https://github.com/jlimty/atrip-all-in/blob/01f9df574a854ff6d08c55e5e89b65bb3bedaf51/supabase/migrations/20260829030031_lock_order_reference_ownership.sql#L17).
>
> The test does not establish whether simultaneous requests against PostgreSQL actually preserve those guarantees. A real database concurrency test and a proof that removing the constraint causes it to fail are missing.
>
> I did not start a database or perform live supplier operations.
>
> #### 6. AI review instructions
>
> **Both shared instruction files are explicitly ignored by Git.**
>
> See [.gitignore:32–39](https://github.com/jlimty/atrip-all-in/blob/01f9df574a854ff6d08c55e5e89b65bb3bedaf51/.gitignore#L32-L39). Neither `AGENTS.md` nor `CLAUDE.md` is present in this checkout.
>
> | Required instruction | Status |
> |---|---|
> | Run the complete checks after the last edit | ❌ Missing |
> | Never weaken checks to obtain a passing result | ❌ Missing |
> | Handle, log or rethrow errors | ❌ Missing |
> | Require a regression test for every behaviour change | ❌ Missing |
> | Report commands, results and unfinished work | ❌ Missing |
> | Identify high-risk files and functions for human review | ❌ Missing |
> | Document money, date and code formats | ❌ Missing |
> | Claude imports the shared agent instructions | ❌ Missing |
>
> The README does provide useful guidance on [testing](https://github.com/jlimty/atrip-all-in/blob/01f9df574a854ff6d08c55e5e89b65bb3bedaf51/README.md#L165-L170), [secret handling](https://github.com/jlimty/atrip-all-in/blob/01f9df574a854ff6d08c55e5e89b65bb3bedaf51/README.md#L94-L95) and [supplier-side operations](https://github.com/jlimty/atrip-all-in/blob/01f9df574a854ff6d08c55e5e89b65bb3bedaf51/README.md#L97-L107).
>
> There are also important domain conventions that future coding agents should receive consistently, including monetary minor units, currency codes, travel dates and country codes. Examples appear in [the order charge migration](https://github.com/jlimty/atrip-all-in/blob/01f9df574a854ff6d08c55e5e89b65bb3bedaf51/supabase/migrations/20260831012923_persist_order_charge_amount.sql#L1-L12) and [infer.ts:372](https://github.com/jlimty/atrip-all-in/blob/01f9df574a854ff6d08c55e5e89b65bb3bedaf51/lib/ai/infer.ts#L372).
>
> Because both instruction files are ignored, agents working from a fresh checkout will not automatically receive these review rules.
>
> #### 7. Recommended priorities
>
> | Priority | Action |
> |---|---|
> | **P0** | Investigate and upgrade dependencies with critical and high advisories |
> | **P0** | Stabilise the expired fare-recovery test fixture |
> | **P1** | Establish one comprehensive check command and enforce it on pull requests |
> | **P1** | Add secret scanning, dependency auditing and error/promise checks |
> | **P1** | Reject accidental skipped tests and empty test runs |
> | **P1** | Establish shared, version-controlled review instructions |
> | **P2** | Measure coverage and establish an existing-code baseline with changed-code thresholds |
> | **P2** | Add real PostgreSQL concurrency tests |
> | **P2** | Include the Supabase edge function in automated validation |
>
> ##### Decisions reserved for you
>
> - Whether to track `AGENTS.md` or `CLAUDE.md` despite the existing ignore policy.
> - Which linter to adopt, since the repository currently has none.
> - Whether to approve dependency upgrades beyond patch releases.
> - Which CI platform and deployment protections to enforce.
> - Whether to authorise disposable database infrastructure for concurrency testing.
>
> I preserved all existing choices. No baselines were recorded, dependencies upgraded, checks weakened or application code modified.
>
> I also did not run paid evaluation workloads, live supplier tests, a production deployment, or a clean CI installation. The audit used copied installed dependencies.
>
> **High-risk:** none. No repository changes were made.
>
> #### Can still go wrong:
>
> The highest-cost undetected mistakes involve duplicate bookings, incorrect payment amounts, expired fare holds, lost traveller information and access to another operator's records.
>
> The current tests provide meaningful protection, but mocked database behaviour and missing coverage enforcement leave gaps.
>
> One additional check worth considering is **targeted mutation testing** of booking eligibility, money calculations and payment approval. It deliberately changes calculations and conditions to see whether the tests detect them. A targeted run would likely take approximately 5–20 minutes, subject to benchmarking.
>
> #### Not checked:
>
> > This work didn't look for dangers already in your app's code, so passing checks don't mean it's safe. If your app deals with money, private data, passwords or keys, have a developer confirm that only the right people can reach them. If it deals with none of these, less is at stake.
> >
> > Any old problems this report recorded are still in your app. Ask for them to be fixed, starting with packages that have known security problems.

[Audit your own project](../README.md#audit-an-existing-project)
