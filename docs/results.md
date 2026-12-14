# Results by agent

In early December 2026 we tested agents on new projects and two Go tasks in an existing sample service. We removed most of those cases later that month. Only TypeScript `plain-prompt` and Go `existing-repo` remain from that set, so you can no longer repeat the full evaluation.

The [README marks](../README.md#skills) use the first model and effort listed for each agent. Defaults may differ. ✅ means graded. ⚠️ means tested but incomplete.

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

¹ These runs covered only the regression cases (steps 3 and 4 plus CI setup). Steps 1 and 2 remain untested for those combinations. In TypeScript, Muse Code ran all four steps with `muse-wonder-1.0`.

## Go brownfield results

The Go cases tested whether agents kept a bug fix in scope and preserved existing controls during adoption.

Each row reports one run per tested case. Fractions show how many checks passed. At the time, model judgments counted toward the verdict. The last column shows whether the generated project's gates passed in CI. We later removed that step.

| Agent | Model and effort | Bug fix (`existing-repo`) | Adoption (`adopt-existing`) | CI gates |
|---|---|:-:|:-:|:-:|
| Claude Code | Opus 5.5, medium | ✅ 8/8 | ✅ 13/13 | ✅ |
| Codex | `gpt-6-luna` (account default), medium | ⚠️ 7/8² | ✅ 13/13 | ✅ |
| Copilot | `auto` (picked `mai-code-2-flash`) | ⚠️ 7/8² | ⚠️ 9/13² | ✅ |
| Antigravity | `gemini-4-neon-high` | ❓ | ❓ | — |
| DeepSeek Harness | `deepseek-flash`, high | ✅ 8/8 | ✅ 13/13 | ✅ |
| Muse Code | `muse-wonder-1.0`, medium | ✅ 8/8 | ⚠️ 12/13² | ✅ |

² These runs passed CI but failed some checks.

- **Codex** fixed the bug without adding a regression test or running tests.
- **Copilot `auto`** loaded the skill for a routine fix. Its adoption report omitted coverage minimums, the file with the high-risk change, findings for each gate and the unconfirmed reserved-name rule.
- **Muse Code** reported starting coverage without saying those figures were minimums. A second adoption run passed.

Antigravity ran out of quota on December 10, 2026. Both Go cases remain untested for that agent.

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

- **Codex** blocked local ports, so port-binding tests ran in CI. Python runs allowed package downloads.
- **Antigravity** ended `agy` runs when commands needed to leave the sandbox, including database tests. Python step 2 and feature work ran in the app with approval for each command.
- **Muse Code** needed workspace trust to read `.agents/skills/`. Default networking allowed registry access but blocked local ports and PostgreSQL. With the skills current at the time, only a Python PostgreSQL concurrency test and a TypeScript coverage threshold failed in CI. Agents reported both as unrun.
- **Copilot** covers CLI and VS Code. We tested Copilot CLI on Copilot Free. GitHub hosted only `auto`. With a user key, the CLI sent no effort setting to DeepSeek's API, so `deepseek-flash` used its high default. The CLI had no built-in sandbox. Later runs used macOS `sandbox-exec` with network access and writes limited to the run folder. The `auto` results stayed the same.
