# Results by agent

**Historical results from early December 2026.** These runs tested new projects and follow-up tasks. Most cases were removed later that month. Only TypeScript `plain-prompt` remains from the new-project cases, so the full evaluation can no longer be repeated.

Results varied by model and effort, even within the same agent. Defaults may differ from the settings below. The separate mid-December adoption and audit checks used Claude Code and DeepSeek Harness. See the [evaluation design](evals/design.md) for current coverage.

## Models tested

The regression cases asked agents to build a to-do API (`plain-prompt`), add CI (`ci-setup`) and extend a booking service (`feature-work`).

| Agent | Model and effort | Result |
|---|---|---|
| Claude Code | Opus 5.5, medium | Passed |
| Claude Code | Sonnet 5.5, high | Passed in Go and Python. One miss in TypeScript¹ |
| Codex | `gpt-6.2-sol`, medium | Passed |
| Codex | `gpt-6.1-terra`, high | Fell short |
| Copilot | `deepseek-flash`, high (bring your own key) | Passed |
| Copilot | `auto` (selected `mai-code-2-flash` every time) | Fell short¹ |
| Antigravity | `gemini-4-neon-high` | Passed |
| DeepSeek Harness | `deepseek-flash`, high | Passed |
| Muse Code | `muse-wonder-1.0`, medium | Passed in TypeScript. Fell short in Go and Python¹ |
| Muse Code | `muse-spark-1.3`, medium | Fell short (Go only)¹ |

¹ Regression cases only, with one exception. Muse Code also ran the remaining TypeScript new-project cases with `muse-wonder-1.0`.

## Misses by model

These findings include two additional settings, Sonnet 5.5 at medium effort and `muse-ember-1.1`.

| Model | What happened |
|---|---|
| Sonnet 5.5, medium | Finished 1 of 4 new Go projects. Blocked module downloads stopped the other three before the agent wrote the Makefile or `AGENTS.md`. Python and TypeScript each had one miss in 9 runs. Python overstated verification. A TypeScript feature review left the review log incomplete. |
| Sonnet 5.5, high | One TypeScript feature review named a high-risk area without identifying the file or code. |
| `gpt-6.1-terra` | Set up gates but skipped proving several of them. The high-risk list lacked line numbers or functions. |
| Copilot `auto` | Go's `AGENTS.md` omitted what each handoff section must contain. A TypeScript feature review omitted files. One TypeScript project failed its check command, which the agent had never run as written. |
| `muse-wonder-1.0`, medium | The plain prompt often produced a project without the skill. Go passed 4 of 8 runs and Python 1 of 4. Adding “Use the better-code-python skill.” raised Python to 3 of 4. |
| `muse-ember-1.1` and `muse-spark-1.3` | Ember passed 1 of 4 new-project runs. Spark passed none. It read the skill and built a plain project anyway. |
