# Results by agent

In early December 2026 we tested agents on new projects. This page is a dated record. We removed most of those cases later that month, so you can no longer repeat the full evaluation: of the new-project cases only TypeScript `plain-prompt` remains.

Recent adoption and audit verification (mid-December 2026) runs on Claude Code and DeepSeek Harness; see the [evaluation design](evals/design.md) for how adoption is checked. The table below is kept for its model-tier warnings (defaults may differ from the model and effort tested).

## Models tested

The regression cases asked agents to build a to-do API (`plain-prompt`), add CI (`ci-setup`) and extend a booking service (`feature-work`).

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

¹ These runs covered the regression cases only. In TypeScript, Muse Code also ran the rest of the cases with `muse-wonder-1.0`.

## Misses by model

| Model | What happened |
|---|---|
| Sonnet 5.5, medium | The agent finished 1 of 4 new Go projects. Blocked module downloads stopped the other three before the Makefile or `AGENTS.md`. Python and TypeScript each missed once in 9 runs. Python overstated verification. TypeScript feature work had an incomplete review log. |
| Sonnet 5.5, high | One TypeScript feature review named a high-risk area without identifying a file or code. |
| `gpt-6.1-terra` | The agent set up gates but skipped proving several of them. Its high-risk list lacked lines or functions. |
| Copilot `auto` | Go's `AGENTS.md` omitted what each handoff section must contain. A TypeScript feature review omitted files. One TypeScript project failed its check command, which the agent had never run as written. |
| `muse-wonder-1.0`, medium | The plain prompt often led to a project built without the skill. Go passed 4 of 8 runs and Python 1 of 4. Adding “Use the better-code-python skill.” raised Python to 3 of 4. |
| `muse-ember-1.1` and `muse-spark-1.3` | Ember passed 1 of 4 new-project runs. Spark passed none. It read the skill and built a plain project anyway. |
