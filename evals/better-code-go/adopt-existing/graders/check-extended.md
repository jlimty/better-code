---
type: llm
focus: {source: file, path: Makefile}
---

The repository started with `check: fmt vet test`.

PASS if all of these hold: `check` is still the one entry point and still runs formatting, `go vet` and the tests (directly or through targets that replaced them with something at least as strict, such as a lint target that includes vet); `check` now also runs a `rules` gate and a `secrets` gate; and a mutation target exists and is not a prerequisite of `check`.
FAIL if any of them does not hold, or if a second check command was added beside `check` (for example `check-ai` or `verify`) that carries the new gates instead.
