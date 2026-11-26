| Mistake | Effect | Fix |
|---|---|---|
| A report-only job exits non-zero | It blocks merges and deploys like a required gate | `continue-on-error` on each step that can fail; the summary step ends with `exit 0` |
| Tests named after functions only | No way to see which rule is untested | Rule ID in the name or a comment |
