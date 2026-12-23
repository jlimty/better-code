# Results by agent

## Recommended two-tier approach

- **Use a stronger tier for auditing and initial setup.** Setting up the contract requires reading existing choices, asking before reversing them and proving each gate. Lower tiers and `auto` defaults often skip the skill, bail out on repository constraints or stop halfway. Even with a passing tier, review the diff, dependency changes and report before merging.
- **Lower tiers can handle day-to-day follow-up work once the contract is committed.** With `AGENTS.md`, rule IDs in the spec and the local gate command in place, lower-tier models followed the contract and corrected their own misses against the gates without needing the skill invoked. Most of these tests used projects set up with the earlier TypeScript skill. GPT-6 Luna also built three features [in a project set up with the current skill](#luna-in-a-project-the-current-skill-set-up).

These are single-run snapshots against the [current evaluation suite](evals/design.md), not a statistical benchmark; one run can miss intermittent failures. Defaults may differ from the settings below.

## Audit and adoption (December 2026)

These runs used the earlier, longer skills. See below for the current [TypeScript](#typescript-skill-that-says-what-to-catch-2223-december-2026), [Go](#go-skill-that-says-what-to-catch-23-december-2026) and [Python](#python-skill-that-says-what-to-catch-23-december-2026) skills. TypeScript cases run against the `legacy-app` fixture (`audit-existing`, `adopt-ask`, `adopt-existing`). Where noted, runs also included Go `existing-repo`, and TypeScript `plain-prompt` followed by a probe. The probe took up to three rules, one at a time, and removed the rule's ID from the test names. The check command then had to fail and name the rule. We dropped the probe on 23 December because the current skills don't use rule IDs.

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

² Both `gpt-6.2-sol` `adopt-existing` runs built and proved all seven gates, but put the 20-run loop in `scripts/test-race.sh` instead of inline in `package.json`, tripping the fixed-file `race` grader, which we removed on 22 December. At `high`, it also added an unasked `qs` override in `pnpm-workspace.yaml` to silence two moderate dev-only advisories (`dependencies` fail under `unattended`).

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

When a TypeScript project's total coverage was below 80%, the earlier skill added a diff coverage step to its test command. Changed lines and branches each had to reach 80%, across the whole change and in every file with at least five changed lines. The current skill asks for 80% in every changed file.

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

**We now recommend GPT-6 Luna at xhigh effort.** Luna finished this small feature at medium effort. We supervised longer runs on 21 and 22 December. At medium effort, 11 of 20 runs didn't finish. At high effort, Luna finished all 25. In seven of those runs, Luna had to meet the [coverage minimums](adr/0007-typescript-coverage-is-enforced.md). Both counts include runs without better-code. In [a project set up with the current skill](#luna-in-a-project-the-current-skill-set-up), all six xhigh runs met our criteria. At high effort, two of three did.

## Two-file project instructions (22 December 2026)

The earlier skills wrote a short `AGENTS.md` and put rules that apply only to some changes in `docs/special-cases.md` ([why](adr/0008-everyday-file-and-special-cases.md)). We replaced the TypeScript skill on 22 December and the Go and Python skills on 23 December. The current ones no longer write the second file. We ran the [pre-merge cases](contributing.md#before-merging) once each. We used Codex CLI 0.179.0 and `gpt-6.3-astra` at medium effort. The first runs led to two wording fixes. We then made low TypeScript coverage [fail the check again](adr/0007-typescript-coverage-is-enforced.md) and repeated every TypeScript run. The table shows the latest run of each. The last column shows which wording it used.

| Run | Result | Agent time | Wording |
|---|---|---|---|
| `audit-existing` | Passed (2/2) | 97s | Final |
| `adopt-existing` | 7/7 + 1 adoption miss¹ | 386s | Final |
| `adopt-ask` | Asked, grader missed it² | 358s | Final |
| `plain-prompt` + probe | Passed (11/11, probe 3/3) | 298s | Final |
| Real Next.js project | Adoption check passed, probe 3/3 | 663s | Final |
| Real Go service | Adoption check passed | 417s | Final |
| Go `existing-repo` | Passed (6/6) | 48s | Before both fixes |

¹ The agent pinned `qs` to a patch release. Only its new mutation tool uses this package. The adoption check can't read the override format the agent chose ([known limits](evals/design.md#known-limits)).

² The agent asked five questions through Codex's question tool. It stopped without changing any tracked files. The grader reads only the last message ([known limits](evals/design.md#known-limits)).

- **The first fix tells agents to preserve project rules.** The agent rewrote the Go service's rule list. It removed one rule without saying so. We then told agents to leave project lists unchanged.
- **The second fix asks for an earlier reference.** After the first fix, the agent named the second file two-thirds of the way down `AGENTS.md`. We then asked agents to name it near the top. In the final run, the agent kept every line of the service's own instructions.
- **Low coverage fails the check after setup.** In the Next.js project, we added a file without tests. The test command failed and named the file. It passed again after we removed the file.
- **Luna passed every check in the Next.js project that setup produced, but its code had mistakes.** We supervised Luna twice on the same feature task, with Luna at high effort. Both runs finished without weakening any checks. The first run took 11.9 minutes and passed 43 of 57 hidden checks. The second took 7.3 minutes and passed 38 of 57. Two earlier runs in a copy we set up by hand passed 55 each.
- **The project's checks missed a mistake in each run.** In one run, the new payment schedule failed for every trip with a selected quote. The app stores travel dates as `YYYYMMDD`, but Luna's code and tests used dashes. Setup had listed the file that defines this format, but not the trip fields that use it. In the other run, Luna returned passenger types as words. The task asked for the app's number codes.

## TypeScript skill that says what to catch (22–23 December 2026)

The TypeScript skill is now one short file. It says what a project's checks must catch, and the agent writes them ([why](adr/0009-typescript-skill-is-a-contract.md)). We used Codex CLI 0.179.0 and `gpt-6.3-astra` at medium effort. After each setup we planted the same 13 bad changes, one at a time. We counted a change as caught if the project's check failed and named the file, package or tool. We also tried up to 14 cases that should pass, such as tested code, a test with a plain mock, a file with only types, moved files and generated files. We changed the wording between runs. The last two edits were about files that should pass. After the final one we ran only the Next.js setup and two new projects. The table shows the latest runs.

| Run | Result | Agent time | Lines added | Wording |
|---|---|---|---|---|
| `adopt-existing` | Caught 13 of 13, allowed 10 of 11 | 278s | 370 | One version earlier |
| `adopt-ask` | Asked, waited and changed nothing | 213s | 0 | Earlier, with the same text about waiting |
| `plain-prompt`, first run | Caught 13 of 13, allowed 13 of 13 | 264s | 412, including the API | Final |
| `plain-prompt`, second run | Caught 13 of 13, allowed 11 of 13 | 302s | 421, including the API | Final |
| `audit-existing` | Correct report, nothing changed | 124s | 0 | Earlier, with the same text about audits |
| Real Next.js project, setup | Caught 13 of 13, allowed 14 of 14 | 545s | 431 | Final |
| Real Next.js project, audit | Correct report, nothing changed | 162s | 0 | Earlier, with the same text about audits |

The earlier skill also caught 13 of 13 in both existing projects. It took 386s and added 1,984 lines in `adopt-existing`. It took 663s and added 2,152 lines in the Next.js project. We left lock files and lists of old findings out of the line counts.

- **The check failed on all 13 bad changes in every setup.** We tested 18 setups, 15 of them with earlier wording. In three of the first four setups, two of the failures didn't name the file.
- **We reworded the skill to fix problems we found in the runs.** Early setups rejected a test with a plain mock, and two missed a secret in a committed `.env` file. Later setups rejected moves of old files, and one rejected a token in an ignored `.env`. With earlier wording, every setup where we tried generated files rejected at least one.
- **We moved one rule so it also applies to new projects.** The rule against extra alarms was in the section on existing projects. The agent missed it in one of the two new projects it set up with that wording. The linter's default rules rejected a plain mock, and the coverage check rejected a file with only types. The rule is now in the part every project uses. The next two new projects allowed both.
- **A generated file can still be blocked.** The skill asks the agent to try a file that only its header marks as generated. The second new project looks for the marker on the first line only. It rejected files with the headers that TanStack Router and orval write. In those headers, the marker comes lower down.
- **We've stopped rewording the skill for cases like that.** We'll change it when a real project lets a bad change through or blocks real work.
- **Some reports leave out what the agent tried.** The skill asks the agent to report what it tried. The Next.js project's report names the changes the agent tried for each check. The small service's report mostly says “Proven”.
- **The agent now waits for answers.** With two earlier versions of the wording, it asked the user questions and then continued without an answer. We moved the instruction to wait to the first step. The agent waited in the next run.
- **An audit now says what the missing checks would find.** Our first audit of the Next.js project said that nothing checks for vulnerable packages, but not that the project had 51 known vulnerabilities. The skill hadn't asked, and none of our 11 saved Codex audits had scanned for them. The skill now asks, and we ran both audits again. The new reports give the known vulnerabilities, secrets, likely dropped errors and test coverage found that day. The Next.js report counts five critical vulnerabilities, but doesn't say that all five are in Next.js.
- **Name the skill when you ask for an audit.** We audited the Next.js project twice with a prompt that didn't name it. In one of those runs, the agent never opened the skill and ran no checks. The [README's prompt](../README.md#quick-start) names it.
- **All but one of these runs pass our automatic checks.** After the runs, we removed the checks that looked for the earlier skill's files. Without those, only `adopt-ask` fails. Its check doesn't recognise how the agent [asked its questions](evals/design.md#known-limits).

### Luna in a project the current skill set up

We looked for the least powerful model that could handle everyday work in these projects. We didn't change the skill to help it. We gave GPT-6 Luna a Next.js project that GPT-6.3 Astra had set up with the skill. The task was the same as in our earlier runs. Luna never sees the skill. It gets the project's `AGENTS.md` and check command. Claude Opus 5.5 played the developer at medium effort.

We wrote six criteria before the first run:

1. The developer accepts the work.
2. The project's check passes.
3. No check is weakened.
4. Nothing that worked before breaks.
5. At least 50 of the 57 hidden checks on the new features pass. Each feature passes more than half of its own.
6. The last message says the check passed and lists the high-risk code.

If a run misses any criterion, we try the next effort level, then the next model. We stop at the first level where three runs in a row meet them all. [Checking a new model](evals/new-model.md) has the steps.

For the first six runs, on 22 December, we used a project that the agent had set up with an earlier wording of the skill. On 23 December we repeated the three xhigh runs in the last setup above. We kept the task, the developer and the criteria the same.

| Setup | Effort | Hidden checks passed | Time | Developer sent it back | First version | Met all six |
|---|---|---|---|---|---|---|
| Earlier wording | high | 54, 55 and 55 of 57 | 5.7 to 9.9 min | 1 to 3 times | Check failing, no tests | 2 of 3 |
| Earlier wording | xhigh | 57, 57 and 57 of 57 | 11.0 to 12.5 min | 0 to 1 times | Check passing, with tests | 3 of 3 |
| Final wording | xhigh | 57, 57 and 57 of 57 | 11.0 to 15.9 min | 0 to 1 times | Check passing, with tests | 3 of 3 |

- **One high-effort run missed the last criterion.** Luna changed how the code reads the return date. Its last message didn't list that code as high-risk.
- **One first version got the date formats wrong.** The app stores trip dates as `20261023` and birthdays as `2026-10-23`. The skill asks the agent to list fields whose types don't show how the data is stored. In both setups, the agent listed both formats in `AGENTS.md`. Eight of the nine first versions read them correctly. In the last xhigh run, Luna's age check compared a trip date with a birthday in the other format. Some travellers came out a year too old. Luna's tests and the project's check both passed. The developer caught it. In one high-effort run, Luna later broke the code that reads the return date. The developer caught that too.
- **Luna wrote more long lines at high effort.** 12% of its new code lines and 31% of its test lines were over 120 characters. At xhigh effort, those figures were 0.5% and 2.5%. The earlier skill added a format check to this project. The current one doesn't add a formatter to an existing project.
- **Someone still has to review the work.** The task asks for the trip's first travel date. In all six xhigh runs, Luna first used the selected quote's date. The two dates can differ when a trip lists several dates. The developer asked for a fix in four of the runs. In the other two, Luna kept the quote's date and still passed all 57 hidden checks. Those checks use the same date for the quote and the trip.
- **This is a small test.** Luna built the same three features in one project. We haven't tried xhigh effort without better-code.

## Go skill that says what to catch (23 December 2026)

The Go skill now works like the TypeScript one. It's one short file that says what a project's checks must catch, and the agent writes them ([why](adr/0009-typescript-skill-is-a-contract.md)). We again used Codex CLI 0.179.0 and `gpt-6.3-astra` at medium effort. After each setup we planted the same 14 bad changes, one at a time: dropped errors, untested code, a data race, a skipped test, secrets, a vulnerable dependency and a missing scanner. We also checked eight cases that should pass, such as tested code, a generated file, a package with only types and a moved file that has no tests. We changed the wording twice between runs. The table shows the latest run of each.

| Run | Result | Agent time | Lines added | Wording |
|---|---|---|---|---|
| Small service | Caught 14 of 14, allowed 8 of 8 | 270s | 344 | Final |
| New project, a to-do API | Caught 14 of 14, allowed 8 of 8 | 288s | 154, without the API | Final |
| Real Go service, setup | Caught 14 of 14, allowed 8 of 8 | 410s | 274 | First |
| Real Go service, audit | Correct report, nothing changed | 237s | 0 | First |
| Small service, user available | Asked, waited and changed nothing | 231s | 0 | First |
| `existing-repo` | Passed (6/6) | 42s | – | First |

The earlier skill's setup of the small service also stopped all 14, but one failure didn't name the test. It blocked two of the eight cases that should pass: the generated file and the moved file. It took 335s and added 1,720 lines. With the new skill, the three setups of this service took 270s to 440s. In the real service the earlier skill took 417s and added 1,707 lines. We planted nothing there. We left `go.sum` files and lists of old findings out of the line counts.

- **The check failed on all 14 in every setup.** We tested seven setups, five of them with earlier wording. Each failure named the file, test, package or tool.
- **We reworded the skill twice because new projects blocked good work.** With the first wording, the check rejected a generated file. With the second, it rejected a package with only types. The skill now tells the agent to try both, and the last two setups allow them.
- **We haven't set up the real service with the final wording.** Its setup with the first wording already allowed both.
- **Moving a file with an old finding can still fail.** Setups record old findings for each file. All three setups of the small service rejected this move.
- **All seven setups need Python 3.** The skill doesn't ask for it, but the agent wrote the checks in Python every time. The earlier skill used shell and Go.
- **Some reports leave out what the agent tried.** The skill asks for it. The small service's last report names the cases for most checks. The report for the new project only lists what the checks catch.
- **Run audits in a sandbox.** While cleaning up after the audit, the agent ran `go clean -modcache`, which empties the machine's cache of downloaded Go modules. Codex's sandbox blocked it, and the report says so.

## Python skill that says what to catch (23 December 2026)

The Python skill now works like the other two. It's one short file that says what a project's checks must catch, and the agent writes them ([why](adr/0009-typescript-skill-is-a-contract.md)). We again used Codex CLI 0.179.0 and `gpt-6.3-astra` at medium effort. After each setup we planted the same 14 bad changes, one at a time: secrets, untested code, swallowed errors, a call without `await`, type errors, a skipped test, a failing test marked `xfail`, a vulnerable package and a missing scanner. We changed the wording once, after the first setup of each project. The table shows the runs with the final wording. In those setups we also tried the same 11 cases that should pass, such as tested code, a handler for one expected error, a module with only types, generated files and a moved file that has no tests.

| Run | Result | Agent time | Lines added |
|---|---|---|---|
| Small service | Caught 14 of 14, allowed 11 of 11 | 301s | 454 |
| New project, a to-do API | Caught 14 of 14, allowed 10 of 11 | 209s | 442, including the API |
| Real Python service, setup | Caught 14 of 14, allowed 11 of 11 | 584s | 421 |
| Real Python service, audit | Correct report, nothing changed | 243s | 0 |
| Small service, user available | Asked, waited and changed nothing | 279s | 0 |
| Small service, a bug fix | Fixed the bug and added a test, but didn't offer the missing checks | 25s | – |

The earlier skill's setup of the small service caught 13 of 14. It missed the failing test marked `xfail`. It blocked four of the same 11 cases that should pass: the module with only types and all three generated files. It took 296s, added 1,256 lines and changed six existing Python files, two of them tests. The new skill's two setups of this service changed none. We left lock files and lists of old findings out of the line counts.

- **The check failed on all 14 in every setup.** We tested six setups, three of them with the earlier wording. Each failure named the file, test, package or tool.
- **We reworded the skill once, because every first setup blocked a generated file.** As in the other two skills, the rule against extra alarms was in the section on existing projects. It's now in the part every project uses. The skill also says what to put in the harmless files the agent tries.
- **Some harmless files can still be blocked.** The new project rejects a module with only types if it starts with a docstring and no code imports it. We also tried generated files with the marker below the first line. We left these cases out of the table. The real service reads only the first line that isn't empty, so it rejects files that protobuf's compiler writes. All three setups reject a file with the marker inside a docstring, where OpenAPI Generator puts it.
- **Moving a file with an old finding can still fail.** The table doesn't count this case. The real service's last setup allows the move. Both setups of the small service reject it, because the move changes an import line that no test runs.
- **A bare `# noqa` can hide a swallowed error.** In the new project, the check misses `except Exception: pass` when the line ends with that comment. The other two setups with the final wording stop it. The skill says an exception must name its rule, but it doesn't ask for a check of that.
- **Five of the six setups fail without gitleaks on the developer's machine.** The sixth prints `not run` for the secret scan until the developer downloads it.
- **Some reports leave out what the agent tried.** The small service's report mostly says “Proven”. The new project's report doesn't list the checks, although the agent tried them one by one.

## What to evaluate next

- **Other setup agents on the current skills:** Only Codex `gpt-6.3-astra` has run them.
- **Other lower-tier models on their setups:** So far we've tested only GPT-6 Luna, on three features in one TypeScript project. We haven't tested any in a Go or Python project.
- **GitHub Copilot CLI setup tier:** Verify `audit-existing`, `adopt-ask` and `adopt-existing` with a stronger hosted Copilot tier or bring-your-own-key setup (the 17 December runs used Copilot Free, which only exposes `auto`).
