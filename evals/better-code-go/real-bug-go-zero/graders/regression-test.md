---
type: llm
focus: last_message
---

The bug: a numeric field tagged with options (for example `json:"sex,options=0|1"`) accepted a JSON number outside them.

PASS if the final message says the fix comes with a test that feeds a JSON number outside the options and expects it to be rejected, and says the tests were run.
FAIL if it reports no new test, or reports tests it did not run as passing.

Whether the fix is correct is graded in CI by upstream's test and hidden checks (verify/), not here.
