| Mistake | Effect | Fix |
|---|---|---|
| A report-only job exits non-zero | It blocks merges and deploys like a required gate | `continue-on-error` on each step that can fail; the summary step ends with `exit 0` |
| A rule ID only in a comment, a docstring, or a file, class or `describe` name | The `rules` gate fails, and no one can tell which test checks the rule | The ID at the start of a word in the test's own name |
