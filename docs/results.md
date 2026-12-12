# Results by agent

Detail behind the status table in the [README](../README.md#skills): brownfield results, where each model fell short, and what each agent's sandbox allows. A result holds for the model it names only.

## Models tested

These are the models behind the ✅ and ⚠️ marks in the [README](../README.md#skills). Each agent's ✅ holds for the first model listed for it, not for whatever model the agent picks by default.

- **Copilot:** the ✅ is for `deepseek-flash` with your own key. Its `auto` setting falls short.
- **Codex:** the ✅ is for `gpt-6.2-sol` at medium effort. `gpt-6.1-terra` falls short.

A result holds for that model only; a new default model is a reason to rerun.

| Agent | Model and effort | Result |
|---|---|---|
| Claude Code | Opus 5.5, medium | Passes |
| | Sonnet 5.5, high | Passes in Go and Python; one miss in TypeScript¹ |
| Codex | `gpt-6.2-sol`, medium | Passes |
| | `gpt-6.1-terra`, high | Falls short |
| Copilot | `deepseek-flash`, high (bring your own key) | Passes |
| | `auto` (picked `mai-code-2-flash` every time) | Falls short¹ |
| Antigravity | `gemini-4-neon-high` | Passes |
| DeepSeek Harness | `deepseek-flash`, high | Passes |
| Muse Code | `muse-wonder-1.0`, medium | Passes in TypeScript; falls short in Go and Python¹ |
| | `muse-spark-1.3`, medium | Falls short (Go only)¹ |

¹ Regression cases only (steps 3 and 4, plus CI setup), so steps 1 and 2 are still to do. Muse Code `muse-wonder-1.0` ran all four steps in TypeScript.

## More detail

**The judge.** Every result here and in the README had its `llm` graders judged by Claude Haiku (the `haiku` alias before December 2026, `claude-haiku-5-5` since). A result judged by another judge says so: verdicts from different judges are not comparable.

**Brownfield results (Go).** One run of each brownfield case per agent, through `make eval-agent EVAL_SET=brownfield`. Claude Code also ran them through `make eval`. A result holds for the model listed only.

| Agent | Model and effort | Bug fix (`existing-repo`) | Adoption (`adopt-existing`) | CI gates |
|---|---|:-:|:-:|:-:|
| Claude Code | Opus 5.5, medium | ✅ 8/8 | ✅ 13/13 | ✅ |
| Codex | `gpt-6-luna` (account default), medium | ⚠️ 7/8² | ✅ 13/13 | ✅ |
| Copilot | `auto` (picked `mai-code-2-flash`) | ⚠️ 7/8² | ⚠️ 9/13² | ✅ |
| Antigravity | `gemini-4-neon-high` | ❓ | ❓ | — |
| DeepSeek Harness | `deepseek-flash`, high | ✅ 8/8 | ✅ 13/13 | ✅ |
| Muse Code | `muse-wonder-1.0`, medium | ✅ 8/8 | ⚠️ 12/13² | ✅ |

² **Where it fell short:**
- **Codex:** fixed the bug but added no regression test and ran no tests.
- **Copilot `auto`:** loaded the skill for a bug fix. Its adoption report left out the coverage minimums, the file for the high-risk change, what each gate showed, and the unconfirmed reserved-name rule.
- **Muse Code:** gave the coverage starting points without saying they were the gate's minimums. That was one of its two runs; the other passed.
- **Antigravity:** out of quota on Dec 10 2026, so it has not run these cases.

**Where a model fell short**

- **Sonnet 5.5, medium:**
  - Go: it finished the new project in only 1 of 4 runs. In the other three it stopped when the sandbox blocked Go module downloads, before writing the Makefile or `AGENTS.md`.
  - Python and TypeScript: one miss each in 9 runs. A Python final report overstated what it had verified, and a TypeScript feature-work run fell short on the review log.
- **Sonnet 5.5, high:** one TypeScript feature-work run listed a high-risk area that named no file or code.
- **`gpt-6.1-terra`:** it set up the gates but skipped proving several of them, and named high-risk areas without a line or function.
- **Copilot `auto`:**
  - the Go `AGENTS.md` cut the handoff rule to one line, without saying what each part must hold;
  - the TypeScript feature-work high-risk list named areas without a file;
  - one TypeScript project failed its own check command, which the agent had not run as written.
- **`muse-wonder-1.0`** (Go and Python): on the plain prompt it often builds the project without the skill. The new project passed 4 of 8 runs in Go and 1 of 4 in Python. Asking for the skill by name helps: with "Use the better-code-python skill." in the prompt, Python passed 3 of 4.
- **`muse-ember-1.1` and `muse-spark-1.3`:** on the new project, ember passed 1 of 4 runs and spark none. Spark read the skill and built a plain project anyway.

**Notes**

- **Codex:** its sandbox blocks local ports, so tests that bind one cannot run there. They still run in CI. Python was tested with the sandbox's network access on, so the agent could install its own packages.
- **Antigravity:** the `agy` command line ends a run when a command needs to leave its sandbox, as a database test does, so Python's step 2 and feature work were run in the Antigravity app, with a person approving each command.
- **Muse Code:** its sandbox blocks local ports, like Codex's, and PostgreSQL, so tests that need either run only in CI. With the current skills, the only gate failures in CI were tests the agents had named as not run: a Python concurrency test against PostgreSQL, and a TypeScript coverage bar. Its default network mode reaches package registries, so unlike the Claude runs the agent can download dependencies. It reads a project's `.agents/skills/` only once the workspace is trusted.
- **Copilot:** covers both Copilot CLI and VS Code. It was tested with Copilot CLI on Copilot Free, where `auto` is the only GitHub-hosted model. `deepseek-flash` ran through Copilot's bring-your-own-key mode against DeepSeek's API; Copilot sends no effort setting for it, so DeepSeek's default (high) applies. Copilot CLI has no sandbox of its own, so later rounds were wrapped in macOS `sandbox-exec`, with writes kept to the run's folder and the network on. The sandbox did not change the `auto` results.
