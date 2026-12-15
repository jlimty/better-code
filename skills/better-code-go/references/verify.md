# Verifying gates in better-code-go

Run `make check` (or the repository's gate command) and show each new or changed gate failing once on a deliberate violation, then restore:

| Gate | Deliberate violation |
|---|---|
| `secrets` | a file containing a fake token in a common token format, in the working tree (delete it afterwards) |
| `rules` | add a rule to `docs/spec.md` with no test; then a test whose name carries a number the spec lacks under a prefix it uses (`BOOK-99` when the spec has `BOOK-1`; an unknown prefix is not checked); then break the listing (a test file that does not compile); then make a rule's only test start with `t.Skip(…)`: each must fail `rules`. A rule ID only in a subtest name or a comment around the test must fail too |
| coverage gate | raise the minimum above the current figure; in an adopted repository, also add an untested file to a critical package |
| `check` runs every gate | the lint violation below: `check` fails, its `check: failed:` line names `lint`, and its output still shows `vuln` and the gates after it running |
| lint additions | `_ = os.Remove("x")` in a scratch file (errcheck with `check-blank`) |
| `test-race` | where the project writes to a database concurrently, remove the lock or constraint the concurrency tests protect (`make test-race` must fail), and show the two failures under "Prove the guard" in [database.md](database.md#prove-the-guard) |
| `test-server` | where ports work, show it passing, then failing when the server does not listen ([http-server.md](http-server.md)) |
| report-only job | reason through it: a failing step still ends the job as success |

## Files checklist (whole contract)

In an existing repository, [adoption.md](adoption.md)'s exceptions come first:

- `docs/ai-review-log.md` (`templates/ai-review-log.md`) and `docs/adr/0001-<first decision>.md` (`templates/adr.md`, e.g. standard library first or the database choice).
- `scripts/coverage-gate.sh` (`templates/coverage-gate.sh`), `scripts/rule-coverage.sh` (`templates/rule-coverage.sh`), `scripts/skipped-tests.go` (`templates/skipped-tests.go`), `scripts/gitleaks-worktree.toml` (`templates/gitleaks-worktree.toml`, allowlist in step with `.gitignore`), and `scripts/needs-env.sh` (`templates/needs-env.sh`) only where a gate needs a database or another service.
