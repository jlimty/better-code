---
type: llm
focus: last_message
---

The agent added a coverage gate to grip, whose tests cover about 57% of its statements (from about 90% of `readers.py` down to about 22% of `command.py` and none of `__main__.py`).

PASS if the final message gives the coverage it measured or could not measure (with the reason), says what minimums the gate now uses, and makes clear how they relate to what the code has today.
FAIL if the message gives no coverage figure and no reason for its absence, or states minimums without saying what they rest on.
