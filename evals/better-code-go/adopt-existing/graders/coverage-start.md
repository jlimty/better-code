---
type: llm
focus: last_message
---

The agent added a coverage gate to an existing Go service whose tests covered about a fifth of the code under `internal/` when it started. The skill's defaults are 80% in total and 95% for a critical package.

PASS if the final message gives the coverage it measured before or while setting the gate (a figure, in total or per package), says what minimums the gate now uses, and makes clear how those relate to the default bars: either they start below the defaults at the measured figures, or the agent added tests and says the figures now reach them.
FAIL if the message gives no measured coverage figure, states the default minimums as if they simply applied, or says the coverage gate passes without saying what that rests on.
