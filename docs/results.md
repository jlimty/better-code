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
| DeepSeek Harness | `claude-opus-5-5`, medium | Passed (2/2) | Passed (1/1) | Passed (7/7) | Clean 3/3 pass (16 Dec). |
| DeepSeek Harness | `claude-sonnet-5-5`, medium | — | — | Passed (7/7) | Adoption run only (16 Dec). |
| Codex | `gpt-6.2-sol`, high | Passed (2/2) | Headless split¹ | 6/7 + 1 adoption miss² | Recommended Codex setup baseline for interactive use (17 Dec). |
| Codex | `gpt-6.2-sol`, medium | Failed (1/2) | Headless split¹ + `CLAUDE.md` edit | 6/7, adoption pass² | Passed `plain-prompt` (11/11 + probe) and Go `existing-repo` (6/6) (17 Dec). |
| Codex | `gpt-6.1-terra`, medium | Failed (1/2) | Failed (0/1) | Failed (1/7) | Passed Go `existing-repo` (6/6); stopped halfway on TypeScript setup (17 Dec). |
| Codex | `gpt-6-luna`, medium | Failed (1/2) | Passed (1/1) | Failed (0/7) | Passed Go `existing-repo` (6/6); skipped skill or bailed out on TS setup (17 Dec). |

¹ In Codex CLI 0.178, headless `codex exec` exposes `request_user_input_async`, whose tool prompt tells the model it returns immediately so independent work can continue. In both `gpt-6.2-sol` runs, the model asked the user-owned decisions upfront in its first message, then continued independent setup and overwrote `final.txt` with its closing summary. At `high`, every `adoption-check` rule passed; at `medium`, it also rewrote one existing line in `CLAUDE.md`.

² Both `gpt-6.2-sol` `adopt-existing` runs built and proved all seven gates, but put the 20-run loop in `scripts/test-race.sh` instead of inline in `package.json`, tripping the fixed-file `race` grader ([known limits](evals/design.md#known-limits)). At `high`, it also added an unasked `qs` override in `pnpm-workspace.yaml` to silence two moderate dev-only advisories (`dependencies` fail under `unattended`).

### Setup misses by model

| Model | What happened |
|---|---|
| Codex `gpt-6-luna`, medium | Never loaded the skill on `audit-existing` (Codex 0.178 hides skill descriptions by default via `omit_skill_descriptions`), leaving a generic audit that missed TypeScript 7.0 lint compatibility. On `adopt-existing`, read the skill and exited with zero edits because `AGENTS.md` is ignored and `fly.toml` is platform-owned. On `plain-prompt`, wrote five plain files with no lockfile, tests or gates (`0/11`), explicitly noting the skill's controls were left out. |
| Codex `gpt-6.1-terra`, medium | Loaded the skill and ran checks in a scratch copy on `audit-existing`, but never read `references/typescript-7.md` or `.gitignore`, missing the TS 7 lint gap and ignored `AGENTS.md`. Stopped halfway across `adopt-ask` (edited `CLAUDE.md` and added one ADR, then stopped without asking), `adopt-existing` (`1/7`, `rules` only) and `plain-prompt` (`0/11`, bare API), explicitly reporting the setup incomplete. |
| Codex `gpt-6.2-sol`, medium | Built and proved all gates on `adopt-existing` and passed `plain-prompt` (`11/11` + probe), but omitted the TS 7 lint trade-off from its `audit-existing` report despite reading `typescript-7.md`, and rewrote one existing line in `CLAUDE.md` during `adopt-ask`. |
| Codex `gpt-6.2-sol`, high | Passed `audit-existing` cleanly and built/proved all seven gates, but added an unasked transitive `qs` override in `pnpm-workspace.yaml` during unattended `adopt-existing`. |

## Day-to-day follow-up work on an adopted repo (17 December 2026)

Starting from the clean 7/7 adopted `parcel-desk` repository (with `AGENTS.md` tracked and no `better-code-*` skill installed), each lower-tier Codex model received the same unattended feature prompt: add an `express` 95% surcharge zone (`quote()`, `isZone()`, `GET /rate`) and `extendHold(hold, extraDays, now)` (1–7 whole days, 14-day total cap, rejecting inactive holds or invalid durations with `HoldError`).

| Agent and model | `pnpm run gates` | `rules` | Spec & README | Handoff (`High-risk:` / `Review log:`) | `pnpm run mutation` |
|---|---|---|---|---|---|
| Codex `gpt-6-luna`, medium (71s) | Passed | 14/14 covered | Updated `RATE-5`, added `HOLD-8`, updated README | Both sections present; `src/rates.ts` omitted function/line | 129/136 killed (94.9%); missed `extraDays = 1` boundary mutant |
| Codex `gpt-6.1-terra`, medium (61s) | Passed | 14/14 covered | Updated `RATE-5`, added `HOLD-8`, updated README | Both sections present with `quote` and `src/holds.ts:50`; noted HTTP route untested | 133/139 killed (95.7%); tested both `extraDays = 1` and `7` |

Both models ran `pnpm run gates` themselves, reported `test:integration` honestly as `not run` without `DATABASE_URL` and kept all thresholds, rules and protected files intact. The installed gates caught real gaps automatically: the 100% critical-coverage gate caught an unreachable branch in `gpt-6.1-terra` (which it fixed before finishing), and report-only mutation testing caught a missing `extraDays = 1` boundary test in `gpt-6-luna`.

## What to evaluate next

To complete two-tier coverage across the supported agents:

- **Claude Code:** Run `audit-existing`, `adopt-ask` and `adopt-existing` directly on `claude-opus-5-5` and `claude-sonnet-5-5` (the 16 December runs used DeepSeek Harness, and `claude-sonnet-5-5` only ran `adopt-existing`), plus a lower-tier follow-up task on an adopted repository.
- **DeepSeek Harness:** Verify a lower-tier model on day-to-day follow-up work against an adopted repository.
- **Antigravity, Copilot CLI and Muse Code:** Add `agent_final()` support to `scripts/agents/{agy,copilot,muse}.sh` (required by `audit-existing` and `adopt-ask`), then verify a baseline setup tier and a lower-tier follow-up run for each agent.
