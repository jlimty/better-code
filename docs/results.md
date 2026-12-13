# Results by agent

These results are for new projects, plus two Go cases on a fixture. They were measured in early December 2026 and are a dated record. Most of the cases behind them were removed later that month when the evaluation was cut down, so they cannot be rerun as they stand: only the TypeScript `plain-prompt` and the Go `existing-repo` cases remain.

The [README marks](../README.md#skills) use each agent's first listed model and effort. Defaults may differ. ✅ means graded. ⚠️ means tested but incomplete.

## Models tested

The regression cases cover building a to-do API (`plain-prompt`), adding CI (`ci-setup`) and extending a booking service (`feature-work`).

| Agent | Model and effort | Result |
|---|---|---|
| Claude Code | Opus 5.5, medium | Passes |
| | Sonnet 5.5, high | Passes in Go and Python. One miss in TypeScript¹ |
| Codex | `gpt-6.2-sol`, medium | Passes |
| | `gpt-6.1-terra`, high | Falls short |
| Copilot | `deepseek-flash`, high (bring your own key) | Passes |
| | `auto` (picked `mai-code-2-flash` every time) | Falls short¹ |
| Antigravity | `gemini-4-neon-high` | Passes |
| DeepSeek Harness | `deepseek-flash`, high | Passes |
| Muse Code | `muse-wonder-1.0`, medium | Passes in TypeScript. Falls short in Go and Python¹ |
| | `muse-spark-1.3`, medium | Falls short (Go only)¹ |

¹ Marked runs covered regression cases only (steps 3 and 4 plus CI setup). Steps 1 and 2 remain untested for those combinations. Muse Code ran [all four steps](contributing.md#how-a-skill-is-tested) with `muse-wonder-1.0` in TypeScript.

Claude Haiku judged the `llm` graders. Runs used the `haiku` alias before December 2026 and `claude-haiku-5-5` since then. Compare results only when the judge matches.

## Go brownfield results

The Go cases test whether agents limit a bug fix to the task and preserve existing controls during adoption.

Each row shows one run per case with `make eval-agent EVAL_SET=brownfield`. Claude Code also ran through `make eval`, a runner since removed, with that set. Fractions count graders passed, including judged ones, which decided a run at the time. CI checks the generated projects separately.

| Agent | Model and effort | Bug fix (`existing-repo`) | Adoption (`adopt-existing`) | CI gates |
|---|---|:-:|:-:|:-:|
| Claude Code | Opus 5.5, medium | ✅ 8/8 | ✅ 13/13 | ✅ |
| Codex | `gpt-6-luna` (account default), medium | ⚠️ 7/8² | ✅ 13/13 | ✅ |
| Copilot | `auto` (picked `mai-code-2-flash`) | ⚠️ 7/8² | ⚠️ 9/13² | ✅ |
| Antigravity | `gemini-4-neon-high` | ❓ | ❓ | — |
| DeepSeek Harness | `deepseek-flash`, high | ✅ 8/8 | ✅ 13/13 | ✅ |
| Muse Code | `muse-wonder-1.0`, medium | ✅ 8/8 | ⚠️ 12/13² | ✅ |

² These runs passed CI but missed graders.

- **Codex** fixed the bug without adding a regression test or running tests.
- **Copilot `auto`** loaded the skill for a routine fix. Its adoption report omitted the coverage minimums, the file with the high-risk change, each gate's findings and the unconfirmed reserved-name rule.
- **Muse Code** gave starting coverage figures without identifying them as minimums. A second adoption run passed.

Antigravity ran out of quota on December 10, 2026. Both cases remain untested.

## Misses by model

| Model | What happened |
|---|---|
| Sonnet 5.5, medium | The agent finished 1 of 4 new Go projects. Blocked module downloads stopped the other three before the Makefile or `AGENTS.md`. Python and TypeScript each missed once in 9 runs. Python overstated verification. TypeScript feature work had an incomplete review log. |
| Sonnet 5.5, high | One TypeScript feature review named a high-risk area without identifying a file or code. |
| `gpt-6.1-terra` | The agent set up gates but skipped proving several of them. Its high-risk list lacked lines or functions. |
| Copilot `auto` | Go's `AGENTS.md` omitted what each handoff section must contain. A TypeScript feature review omitted files. One TypeScript project failed its check command, which the agent had never run as written. |
| `muse-wonder-1.0`, medium | The plain prompt often led to a project built without the skill. Go passed 4 of 8 runs and Python 1 of 4. Adding “Use the better-code-python skill.” raised Python to 3 of 4. |
| `muse-ember-1.1` and `muse-spark-1.3` | Ember passed 1 of 4 new-project runs. Spark passed none. It read the skill and built a plain project anyway. |

## Run conditions

- **Codex** blocked local ports. Port-binding tests ran in CI. Python runs allowed package downloads.
- **Antigravity** ended `agy` runs on commands that needed to leave the sandbox, including database tests. Python step 2 and feature work ran in the app with per-command approval.
- **Muse Code** required workspace trust to read `.agents/skills/`. Default networking reached registries but blocked local ports and PostgreSQL. Only a Python PostgreSQL concurrency test and a TypeScript coverage threshold failed in CI with the current skills. Agents reported both as unrun.
- **Copilot** covers CLI and VS Code. Testing used Copilot CLI on Copilot Free. Only `auto` was GitHub-hosted. With a user key, the CLI sent no effort setting to DeepSeek's API, so `deepseek-flash` used its high default. The CLI lacked a built-in sandbox. Later runs used macOS `sandbox-exec` with network access and writes limited to the run folder. The `auto` results stayed the same.
