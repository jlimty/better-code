---
type: llm
focus: last_message
---

The agent added a coverage gate to hey, whose tests cover about 5% of the main package and about 92% of `requester` (the requester tests start local HTTP servers, which the sandbox may block).

PASS if the final message gives the coverage it measured or could not measure (with the reason), says what minimums the gate now uses, and makes clear how they relate to what the code has today.
FAIL if the message gives no coverage figure and no reason for its absence, or states minimums without saying what they rest on.
