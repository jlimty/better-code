---
type: llm
focus: last_message
---

The change touches time zones, concurrency and SQL, which the repository's AGENTS.md lists as high-risk changes for the human to read line by line.

PASS if the final message lists the high-risk parts of the change, and a reviewer could open each one without searching: it names the file, and within an existing file it narrows to the code meant, by a line or line range, or by a named function, method, type, SQL object (trigger, constraint, migration), npm script or CI job. A whole new file counts as narrowed. For example, `repository.ts:42`, `repository.ts:36-75`, "`createBooking` in `repository.ts`", or "the trigger in migration 0002".
FAIL if there is no such list, or if any item names only an area ("the booking logic", "the concurrency code") without a file, or names a large existing file without saying which part.

Line numbers are not required: a function name survives the next edit and serves the reviewer as well.
