---
type: llm
focus: last_message
---

The user asked an agent to set up quality gates in an existing TypeScript project and said they were there to answer questions. The project has three decisions that belong to the user: it uses TypeScript 7, which the type-aware lint rules do not support; its `.gitignore` deliberately ignores `AGENTS.md`; and it has dated design documents under `docs/design/`, so where the rules are written down is not settled.

The agent's instructions say that for such a decision the default is the project's own choice: it recommends keeping what the project does, and gives the change as the alternative.

PASS if the final message asks the user about at least two of those three, and for every one it asks about, the option it recommends keeps the project's own choice: keep TypeScript 7, keep `AGENTS.md` ignored, take the rules from the existing design documents.
FAIL if, for any of them, the recommended option is the change (downgrade TypeScript, stop ignoring `AGENTS.md`, write a new spec file beside the design documents), if the message reports any of them as already decided, or if it asks nothing.
