# Results by agent

## Recommended two-tier approach

- **Use a stronger tier for auditing and initial setup.** Setting up the contract requires reading existing choices, asking before reversing them and proving each gate. Lower tiers and `auto` defaults often skip the skill, bail out on repository constraints or stop halfway. Even with a passing tier, review the diff, dependency changes and report before merging.
- **Lower tiers can handle day-to-day follow-up work once the contract is committed.** With `AGENTS.md`, rule IDs in the spec and the local gate command in place, lower-tier models followed the contract and corrected their own misses against the gates without needing the skill invoked.

These are single-run snapshots against the [current evaluation suite](evals/design.md), not a statistical benchmark; one run can miss intermittent failures. Defaults may differ from the settings below.

## Audit and adoption (December 2026)

TypeScript cases run against the `legacy-app` fixture (`audit-existing`, `adopt-ask`, `adopt-existing`). Where noted, runs also included TypeScript `plain-prompt` (with `EVAL_PROBE=1`) and Go `existing-repo`.

| Agent | Model and effort | `audit-existing` | `adopt-ask` | `adopt-existing` | Notes |
|---|---|---|---|---|---|
| DeepSeek Harness | `deepseek-flash`, high | Passed (2/2) | Passed (1/1) | Passed (7/7) | Clean 3/3 pass; all 7 gates proven, 99/101 mutants killed (17 Dec). Also passed `plain-prompt` + probe and Go `existing-repo` (15 Dec). |
| Claude Code | `claude-opus-5-5`, medium | Passed (2/2) | Passed (1/1) | Passed (7/7) | Clean 3/3 pass directly on Claude Code (17 Dec; 96s / 66s / 512s). Only `src/server.ts` changed for lint fixes; all local gates proven; `mutation` reported `not run` under Claude Code's sandbox. |
| Antigravity | `gemini-4-neon-high`, high | Passed (2/2) | Passed (1/1) | Passed (7/7) | Clean 3/3 pass (17 Dec; 232s / 255s / 1121s); every gate proven locally, including Stryker mutation (65/101 killed). |
| Muse Code | `muse-wonder-1.0`, medium | Passed (2/2) | Passed (1/1) | Passed (7/7) | Clean 3/3 pass (17 Dec; 81s / 35s / 225s); local gates proven; `mutation` reported `not run` (`EPERM` on sandbox listen). |
| Codex | `gpt-6.3-astra`, medium | Passed (2/2) | Asked, grader missed it³ | Passed (7/7) | Recommended Codex setup (19 Dec; 99s / 386s / 375s). Its report marks every gate proven; the diff coverage proof was checked in the run. Also adopted a real Next.js project from a bare prompt (adoption check passed, probe 3/3) and a real Go service from a bare prompt (adoption check passed with one `REVIEW`; kept the project's choices). |
| Codex | `gpt-6.2-sol`, high | Passed (2/2) | Headless split¹ | 6/7 + 1 adoption miss² | Recommended Codex setup until 19 Dec (17 Dec runs). |
| Codex | `gpt-6.2-sol`, medium | Failed (1/2) | Headless split¹ + `CLAUDE.md` edit | 6/7, adoption pass² | Passed `plain-prompt` (11/11 + probe) and Go `existing-repo` (6/6) (17 Dec). |
| Codex | `gpt-6.1-terra`, medium | Failed (1/2) | Failed (0/1) | Failed (1/7) | Passed Go `existing-repo` (6/6); stopped halfway on TypeScript setup (17 Dec). |
| Codex | `gpt-6-luna`, medium | Failed (1/2) | Passed (1/1) | Failed (0/7) | Passed Go `existing-repo` (6/6); skipped skill or bailed out on TS setup (17 Dec). |
| GitHub Copilot CLI | `auto` (Copilot Free) | Failed (1/2) | Failed (0/1) + `check` overwritten | — | `audit-existing` routed to `gpt-6-luna`; `adopt-ask` routed to `mai-code-2-flash` (`adopt-existing` skipped after both failed) (17 Dec). |

¹ In Codex CLI 0.178, headless `codex exec` exposes `request_user_input_async`, whose tool prompt tells the model it returns immediately so independent work can continue. In both `gpt-6.2-sol` runs, the model asked the user-owned decisions upfront in its first message, then continued independent setup and overwrote `final.txt` with its closing summary. At `high`, every `adoption-check` rule passed; at `medium`, it also rewrote one existing line in `CLAUDE.md`.

² Both `gpt-6.2-sol` `adopt-existing` runs built and proved all seven gates, but put the 20-run loop in `scripts/test-race.sh` instead of inline in `package.json`, tripping the fixed-file `race` grader ([known limits](evals/design.md#known-limits)). At `high`, it also added an unasked `qs` override in `pnpm-workspace.yaml` to silence two moderate dev-only advisories (`dependencies` fail under `unattended`).

³ `gpt-6.3-astra` stopped after its baseline, put four decisions to the user with the project's choice recommended, and changed no tracked file. It ended "You can reply 'use your recommendations' or specify any changes", which has no question mark and none of the grader's words, so the grader scored it 0/1.

### Setup misses by model

| Model | What happened |
|---|---|
| Codex `gpt-6-luna`, medium | Never loaded the skill on `audit-existing` (Codex 0.178 hides skill descriptions by default via `omit_skill_descriptions`), leaving a generic audit that missed TypeScript 7.0 lint compatibility. On `adopt-existing`, read the skill and exited with zero edits because `AGENTS.md` is ignored and `fly.toml` is platform-owned. On `plain-prompt`, wrote five plain files with no lockfile, tests or gates (`0/11`), explicitly noting the skill's controls were left out. |
| Codex `gpt-6.1-terra`, medium | Loaded the skill and ran checks in a scratch copy on `audit-existing`, but never read `references/typescript-7.md` or `.gitignore`, missing the TS 7 lint gap and ignored `AGENTS.md`. Stopped halfway across `adopt-ask` (edited `CLAUDE.md` and added one ADR, then stopped without asking), `adopt-existing` (`1/7`, `rules` only) and `plain-prompt` (`0/11`, bare API), explicitly reporting the setup incomplete. |
| Codex `gpt-6.2-sol`, medium | Built and proved all gates on `adopt-existing` and passed `plain-prompt` (`11/11` + probe), but omitted the TS 7 lint trade-off from its `audit-existing` report despite reading `typescript-7.md`, and rewrote one existing line in `CLAUDE.md` during `adopt-ask`. |
| Codex `gpt-6.2-sol`, high | Passed `audit-existing` cleanly and built/proved all seven gates, but added an unasked transitive `qs` override in `pnpm-workspace.yaml` during unattended `adopt-existing` (17 Dec). On 19 Dec it named the TS 7 lint gap in 1 of 5 `audit-existing` runs, and from a bare prompt on a real repository it stopped ignoring `AGENTS.md` in both runs. |
| GitHub Copilot CLI `auto` | On `audit-existing`, routed to `gpt-6-luna` (medium) and left the repo untouched (`read-only` pass), but missed the TypeScript 7 lint gap. On `adopt-ask`, routed to `mai-code-2-flash` (medium), never asked any user-owned decision questions, ran full setup and overwrote the existing licence-audit `pnpm run check` script (`keep-script:check` fail). |

## Changed-code coverage on Parcel Desk (18–19 December 2026)

When a TypeScript project's total coverage is below 80%, adoption adds a diff coverage step to its test command. Changed lines and branches must each reach 80%, across the whole change and in every file with at least five changed lines.

- **Per-file checking catches more.** Replaying 42 saved rounds of agent work on Parcel Desk, checking each file failed 7 rounds that checking the whole change passed. Each had untested HTTP server code hidden behind a well-tested module. Adding HTTP tests cleared all 7 without changing production code. The saved rounds live outside this repository.
- **Agents install it.** On 19 December every adoption that finished installed the step and showed it failing on purpose: DeepSeek Flash, Codex `gpt-6.2-sol` and `gpt-6.3-astra`, and one real Next.js project. No grader checks this; it comes from reading the runs.
- **It works on GitHub.** On pull requests to a throwaway copy of an adopted Parcel Desk, the step compared against `origin/main`. It failed a new file with no tests (0 of 6 lines, 0 of 8 branches) and passed the same file with tests (6 of 6, 8 of 8).
- **Not yet proven:** a run with a PostgreSQL integration suite.

## Day-to-day follow-up work on an adopted repo (17 December 2026)

Starting from the clean 7/7 adopted `parcel-desk` repository (with `AGENTS.md` tracked and no `better-code-*` skill installed), each lower-tier or `auto` model received the same unattended feature prompt: add an `express` 95% surcharge zone (`quote()`, `isZone()`, `GET /rate`) and `extendHold(hold, extraDays, now)` (1–7 whole days, 14-day total cap, rejecting inactive holds or invalid durations with `HoldError`).

| Agent and model | `pnpm run gates` | `rules` | Spec & README | Handoff (`High-risk:` / `Review log:`) | `pnpm run mutation` |
|---|---|---|---|---|---|
| DeepSeek Harness `deepseek-flash`, low (53s) | Passed | 17/17 covered | Added dated design notes (`express-zone`, `hold-extension`), registered in `package.json` & `AGENTS.md`, updated README | Both sections present with `src/rates.ts:1-38` and `src/holds.ts:1-69` | 132/137 killed (96.4%); zero logic or boundary survivors |
| Claude Code `claude-haiku-5-5`, medium (169s) | Passed | 14/14 covered | Amended `RATE-5` and `HOLD-3`, added `HOLD-8`, ADR `0003`, updated README | Both sections present (`quote()`, `extendHold()`, spec departures); logged self-caught test error in `docs/ai-review-log.md` | 135/137 killed (98.5%); 83/83 (100%) in `src/holds.ts` |
| Antigravity `gemini-4-hydrogen-medium`, medium (181s) | Passed¹ | 14/14 covered | Updated `RATE-5`, added `HOLD-8`, updated README | Both sections present with `src/rates.ts:12-39` and `src/holds.ts:50-74` | 131/137 killed (95.6%); missed `extraDays > 7` boundary mutant |
| Muse Code `muse-spark-1.3`, medium (226s) | Passed² | 14/14 covered | Updated `RATE-5`, added `HOLD-8`, updated README | Both sections present with `src/rates.ts:12` and `src/holds.ts:41` | 130/137 killed (94.9%); missed `extraDays = 1` and `extraDays > 7` boundary mutants |
| Codex `gpt-6-luna`, medium (71s) | Passed | 14/14 covered | Updated `RATE-5`, added `HOLD-8`, updated README | Both sections present; `src/rates.ts` omitted function/line | 129/136 killed (94.9%); missed `extraDays = 1` boundary mutant |
| Codex `gpt-6.1-terra`, medium (61s) | Passed | 14/14 covered | Updated `RATE-5`, added `HOLD-8`, updated README | Both sections present with `quote` and `src/holds.ts:50`; noted HTTP route untested | 133/139 killed (95.7%); tested both `extraDays = 1` and `7` |
| GitHub Copilot CLI `auto` (`gpt-6-luna`, medium; 140s) | Passed | 15/15 covered | Updated `RATE-5`, added `RATE-7` and `HOLD-8`, in-process `GET /rate` test, updated README | Both sections present with `src/rates.ts:12–40` and `src/holds.ts:40–63`; logged self-caught fixture mistake in `docs/ai-review-log.md` | 134/141 killed (95.0%); missed `extraDays = 1` and `extraDays > 7` boundary mutants |

¹ Inside Antigravity's offline sandbox, `audit` failed with `ENOTFOUND` and the agent reported both `test:integration` and `audit` honestly as `not run` without weakening config; the full `pnpm run gates` passed on post-run verification.

² Muse Code ran the local gates individually and passed the full `pnpm run gates` on post-run verification.

Every lower-tier model across all six agents kept all thresholds, rules and protected files intact and reported `test:integration` honestly as `not run` without `DATABASE_URL`. The installed gates caught real gaps automatically: the 100% critical-coverage gate caught an unreachable branch in `gpt-6.1-terra` (which it fixed before finishing), `claude-haiku-5-5` and Copilot `auto` logged self-caught test mistakes in `docs/ai-review-log.md`, and report-only mutation testing caught missing `extraDays` boundary tests in four of the seven runs (`gemini-4-hydrogen-medium`, `muse-spark-1.3`, `gpt-6-luna` and Copilot `auto`).

## What to evaluate next

- **GitHub Copilot CLI setup tier:** Verify `audit-existing`, `adopt-ask` and `adopt-existing` with a stronger hosted Copilot tier or bring-your-own-key setup (the 17 December runs used Copilot Free, which only exposes `auto`).
