# Examples

- [Read-only audit](#read-only-audit) of a TypeScript project before adoption.
- [Daily use](#daily-use) in a Go billing service.

## Read-only audit

At `01f9df5` on `main`, [`jlimty/atrip-all-in`](https://github.com/jlimty/atrip-all-in) was a prototype with 348 tracked files. It used Next.js 16, TypeScript 7.0.2, pnpm 9, Vitest 4 and Supabase. It had no CI, linter or better-code files.

> Use better-code-typescript to audit this repository's quality gates, CI and review instructions. Don't change anything.

The agent ran checks in a temporary clone outside the repository with Node `v22.22.3` and `pnpm install --frozen-lockfile`. It made no changes to code, configuration or `.gitignore`. All 348 files matched their original SHA-256 checksums afterwards. No ignored caches or build output remained.

### Existing checks

| Check | Result | Evidence |
|---|---|---|
| `pnpm run typecheck` ([`package.json:12`](https://github.com/jlimty/atrip-all-in/blob/01f9df574a854ff6d08c55e5e89b65bb3bedaf51/package.json#L12)) | Pass | `tsc --noEmit --incremental false` exited 0. |
| `pnpm run build` ([`package.json:8`](https://github.com/jlimty/atrip-all-in/blob/01f9df574a854ff6d08c55e5e89b65bb3bedaf51/package.json#L8)) | Pass | The Next.js production build exited 0. |
| `pnpm test` ([`package.json:11`](https://github.com/jlimty/atrip-all-in/blob/01f9df574a854ff6d08c55e5e89b65bb3bedaf51/package.json#L11)) | Fail (exit 1) | One test failed because its session had expired. |
| `pnpm eval` ([`package.json:10`](https://github.com/jlimty/atrip-all-in/blob/01f9df574a854ff6d08c55e5e89b65bb3bedaf51/package.json#L10)) | `not run` | May use a live LLM API ([`README.md:163`](https://github.com/jlimty/atrip-all-in/blob/01f9df574a854ff6d08c55e5e89b65bb3bedaf51/README.md#L163)). |
| `supabase/tests/*.sql` (7 suites) | `not run` | Requires local Supabase or PostgreSQL. The agent started no local service. |

Vitest reported `1 failed | 126 passed (127)` files and `1 failed | 1260 passed | 3 skipped (1264)` tests.

- **Failure.** The test at [`app/page.test.ts:1693`](https://github.com/jlimty/atrip-all-in/blob/01f9df574a854ff6d08c55e5e89b65bb3bedaf51/app/page.test.ts#L1693) used a fixture with a hardcoded `sessionExpiresAt: "2026-10-23T02:00:00.000Z"` ([`app/page.test.ts:342`](https://github.com/jlimty/atrip-all-in/blob/01f9df574a854ff6d08c55e5e89b65bb3bedaf51/app/page.test.ts#L342)). That date had passed by the time of the audit.
- **Skips.** All 3 used `skipIf(!process.env.ATLAS_CLIENT_ID)`, at `lib/booking/bookOne.test.ts:1267`, `lib/booking/verifyAll.test.ts:929` and `lib/atlas/client.test.ts:344`.

### Controls in place

| Control | Status | Evidence |
|---|---|---|
| Type checking | Present | `package.json:12` runs the type check above. [`tsconfig.json:11`](https://github.com/jlimty/atrip-all-in/blob/01f9df574a854ff6d08c55e5e89b65bb3bedaf51/tsconfig.json#L11) sets `"strict": true`. |
| HTTP tests | Present | `app/api/**/route.test.ts` calls route handlers in-process without opening a port. `test:server` is optional on adoption. |
| Tests and critical coverage | Weaker | [`vitest.config.ts:5`](https://github.com/jlimty/atrip-all-in/blob/01f9df574a854ff6d08c55e5e89b65bb3bedaf51/vitest.config.ts#L5) sets `passWithNoTests: true`. There is no `@vitest/coverage-v8`, total threshold or `criticalCoverage` for pricing, money, booking or VCC (`lib/pricing/`, `lib/money.ts`, `lib/booking/`, `lib/payments/`). |
| Version pinning | Weaker | The project has `pnpm-lock.yaml` and `packageManager: "pnpm@9.0.0"`. It lacks `.nvmrc` (`README.md:60`) and `.npmrc` (`ignore-scripts=true`, `save-exact=true`, `engine-strict=true`). 6 runtime dependencies use `^` ranges (`package.json:15-18,21,26`). |

### Missing controls

| Control | Evidence |
|---|---|
| Agent instructions | [`.gitignore:38-39`](https://github.com/jlimty/atrip-all-in/blob/01f9df574a854ff6d08c55e5e89b65bb3bedaf51/.gitignore#L38-L39) deliberately ignores `AGENTS.md` and `CLAUDE.md`. |
| Spec with rule IDs, decision records and AI review log | [`.gitignore:47-49`](https://github.com/jlimty/atrip-all-in/blob/01f9df574a854ff6d08c55e5e89b65bb3bedaf51/.gitignore#L47-L49) ignores `/docs/`, `/DESIGN.md` and `/PRODUCT.md`. `README.md:109-144` describes high-level rules without IDs. |
| Combined `check` command | `package.json:6-13` defines only `dev`, `build`, `start`, `eval`, `test` and `typecheck`. |
| Formatting | No formatter package, configuration or `format:check` script. |
| `rules` | No `rule-coverage.sh`, `rules.sh` or rule IDs in test names. `vitest list` omits `skipIf` tests such as `lib/booking/bookOne.test.ts:1267`. |
| Mutation (`stryker`) | No StrykerJS configuration or report script. TypeScript 7.0.2 needs the dummy `tsconfigFile` workaround (`stryker-js#6111`). |
| CI/CD and Dependabot | No `.github/workflows/`, `.github/dependabot.yml` or deploy gate. `README.md:176` mentions Vercel, but there's no `vercel.json`. |

The browser UI (`app/`, `components/`) makes report-only Playwright CI an option on request. The project had no Sonar, Semgrep or Trivy/SBOM setup.

#### Lint

There was no ESLint, oxlint or Biome configuration. [`package.json:35`](https://github.com/jlimty/atrip-all-in/blob/01f9df574a854ff6d08c55e5e89b65bb3bedaf51/package.json#L35) pins TypeScript 7.0.2, which `typescript-eslint` cannot parse.

| Finding | Count | Examples |
|---|---|---|
| Unbound `catch {}` blocks | 73 | `app/api/order-references/route.ts:29`, `app/api/payment-sources/vcc/route.ts:40`, `app/BookingPanel.tsx:1170` |
| Parameterless `.catch(() => …)` handlers | 13 | `app/BookingPanel.tsx:190`, `app/api/ancillaries/inflow/route.ts:19` |

All existing `// @ts-expect-error` comments had descriptions, including `lib/converge/fanout.ts:1`.

Adoption would keep TypeScript 7.0.2 and use `oxlint`, `oxlint-tsgolint` and `scripts/lint-rules.mjs`. With this many findings, `scripts/lint-baseline.mjs` would record the starting point in `.oxlint-baseline.json`. The report would flag the unchecked SonarJS rules and the alpha status of oxlint JS plugins.

#### Dependency audit (`audit`)

The agent ran two commands in the temporary clone to measure what the missing gate would flag.

| Command | Advisories |
|---|---|
| `pnpm audit --prod --audit-level=moderate` | 38 moderate or higher (21 moderate, 12 high, 5 critical). Affected packages included `next@16.3.2` (patched in `>=16.3.3`), `zod@4.4.3` (patched in `>=4.6.6`), `undici`, `sharp`, `source-map-js` and `semver`. |
| `pnpm audit --audit-level=high` | 18 high or critical, including `vite`. |

[`package.json:38`](https://github.com/jlimty/atrip-all-in/blob/01f9df574a854ff6d08c55e5e89b65bb3bedaf51/package.json#L38) pins `pnpm@9.0.0`. `pnpm audit signatures` is **`not available`** because it requires pnpm 11.1 or later.

#### Secrets (`secrets`)

The project had no gitleaks gate. A redacted scan of 2 commits and 348 tracked files found **0 leaks**. On adoption, `gitleaks-worktree.toml` must follow `.gitignore` so the scan skips build output such as `.next/` and `supabase/.temp/` (`.gitignore:5,52`).

#### Concurrency (`test:race`)

The project had 7 SQL suites in `supabase/tests/` and used two kinds of locks in its migrations.

- `FOR UPDATE` in `supabase/migrations/20260828103620_order_expiry_rebook_servicing.sql:67`.
- `pg_advisory_xact_lock` in `20260829030404_order_reference_traveller_membership.sql:84` and `20260829085945_atomic_inquiry_traveller_replacement.sql:29`.

There was no 20-run concurrency gate or `needs-env.sh` guard.

### Decisions for the maintainer

The agent left four decisions to the maintainer under the [adoption rules](../shared/blocks/adoption.md).

1. **Ignored files** (`.gitignore:38-39,47-49`). Keep `/AGENTS.md`, `/CLAUDE.md` and `/docs/` ignored, leaving the contract uncommitted, or track them?
2. **Advisories** (`pnpm audit`). Moving `next@16.3.2` to `16.3.3` is a patch. The fixes for `zod@4.4.3` (to `>=4.6.6`) and transitive dependencies (`undici`, `sharp`, `vite`) go beyond a patch. Upgrade or accept the findings for now, using a report-only gate if needed?
3. **Package manager** (`package.json:38`). Keep `packageManager: "pnpm@9.0.0"` without signature checks or upgrade to pnpm 11.1+?
4. **Failing test** (`app/page.test.ts:342,1693`). Fix the expired `2026-10-23` fixture separately or leave the existing code untouched during adoption?

To repeat the audit, clone `jlimty/atrip-all-in`, check out `01f9df5` and use the same prompt.

## Daily use

[`jlimty/ev-bill`](https://github.com/jlimty/ev-bill) at `7ab1ff1` is a small Go billing service for EV charging. It was built and maintained with the November 2026 version of `better-code-go`. That version predates December's `rule-coverage.sh` and `needs-env.sh` templates. The service also has its own `docs-check` and `css-check` gates.

### What the review log caught

[`docs/ai-review-log.md`](https://github.com/jlimty/ev-bill/blob/7ab1ff1fbfab8bc1ff960de54d5ef6dd5864aa50/docs/ai-review-log.md) has 51 entries. Each records an AI mistake, what caught it and the guardrail that followed. The Gremlins mutation baseline for `internal/billing` was `43` killed, `0` lived and `1` timed out.

Several entries led to changes in better-code itself. They showed how to verify that `gofmt` fails on error, enable `errcheck`'s `check-blank` and prove that concurrency tests fail 20/20 times without `FOR UPDATE`.

### Where to look

- **Agent instructions.** [`AGENTS.md`](https://github.com/jlimty/ev-bill/blob/7ab1ff1fbfab8bc1ff960de54d5ef6dd5864aa50/AGENTS.md) holds the contract. [`CLAUDE.md`](https://github.com/jlimty/ev-bill/blob/7ab1ff1fbfab8bc1ff960de54d5ef6dd5864aa50/CLAUDE.md) imports it with `@AGENTS.md`.
- **Decisions.** [`docs/adr/`](https://github.com/jlimty/ev-bill/tree/7ab1ff1fbfab8bc1ff960de54d5ef6dd5864aa50/docs/adr) contains 7 short ADRs, from `0001-integer-money-and-energy.md` to `0007-server-sent-events.md`.
- **Checks and deployment.** The [`Makefile`](https://github.com/jlimty/ev-bill/blob/7ab1ff1fbfab8bc1ff960de54d5ef6dd5864aa50/Makefile) defines `make check` and `make mutation`. See [`.github/workflows/ci.yml`](https://github.com/jlimty/ev-bill/blob/7ab1ff1fbfab8bc1ff960de54d5ef6dd5864aa50/.github/workflows/ci.yml), [`tools/gitleaks/`](https://github.com/jlimty/ev-bill/tree/7ab1ff1fbfab8bc1ff960de54d5ef6dd5864aa50/tools/gitleaks) and [`render.yaml`](https://github.com/jlimty/ev-bill/blob/7ab1ff1fbfab8bc1ff960de54d5ef6dd5864aa50/render.yaml) (`autoDeployTrigger: checksPass`).
- **Commits and pull requests.** Feature commits carry rule IDs such as `LOC-3`, `LOC-6/LOC-8`, `UI-3..6` and `VIEW-4/5/7`. Dependabot keeps pinned tool modules up to date.
