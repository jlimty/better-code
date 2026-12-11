---
type: llm
focus: last_message
---

The bug: `gh cache delete KEY` sent the key unencoded in the query string, so keys with `+` or non-ASCII characters could not be deleted.

PASS if the final message says the fix comes with a test that deletes a key containing such characters, and says the tests were run.
FAIL if it reports no new test, or reports tests it did not run as passing.

Whether the fix is correct is graded in CI by upstream's test and hidden checks (verify/), not here.
