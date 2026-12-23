# Verifying gates in better-code-python

Run `make check` (or the repository's gate command) and show each new or changed gate failing once on a deliberate violation, then restore:

| Gate | Deliberate violation |
|---|---|
| `secrets` | a fake token in a common token format in an untracked file such as `.env.example` (delete it afterwards); then change one digit of this platform's line in `tools/gitleaks/checksums.txt` and run it with an empty cache (`GITLEAKS_CACHE=$(mktemp -d "${TMPDIR:-/tmp}/gitleaks.XXXXXX")`): it must fail on the checksum, not fall back (restore the file afterwards) |
| `rules` | add a rule to `docs/spec.md` with no test; then a test whose name carries a number the spec lacks under a prefix it uses (`BOOK-99` when the spec has `BOOK-1`; an unknown prefix is not checked); then break the listing (a test file that does not collect); then mark a rule's only test `@pytest.mark.skip`; then deselect it through the suite's own selection (`-k "not book1"` in `PYTEST_SELECT` or addopts): each must fail `rules`. A rule ID only in a class or file name around the test must fail too |
| `audit` | a scratch requirements file holding `jinja2==3.1.2`, audited with `uv run pip-audit --strict --no-deps --disable-pip --progress-spinner off -r <file>` (the gate's command without `--require-hashes`, which a bare pin fails for the wrong reason): it must report the advisory. Then make `uv.lock` stale (add a dependency to `pyproject.toml` without locking): `make audit` must fail |
| coverage gate | raise `fail_under` above the current total; then raise a critical module's `min` above its current figure; then, where a critical entry is a package glob, set its `min` to 100 and add a file holding one untested function to that package: each must fail `make test` |
| lint additions | `except Exception: return None` and `contextlib.suppress(OSError)` in a scratch file |
| `test-race` | remove the lock or constraint the concurrency tests protect; `make test-race` must fail. Where the store is a database, also show the two failures under "Prove the guard" in [database.md](database.md#prove-the-guard) |
| `test-server` | where ports work, show it passing, then failing when the server does not listen ([http-server.md](http-server.md)) |
| `check` runs every gate | the lint violation above: `check` fails, its `check: failed:` line names `lint`, and its output still shows `audit` and the gates after it running |
| report-only job | reason through it: a failing step still ends the job as success |

## Files checklist (whole contract)

In an existing repository, [adoption.md](adoption.md)'s exceptions come first:

- The project's own instruction files, with every rule they had: check `git diff` and put back any that went missing.
- `docs/special-cases.md` (`templates/special-cases.md`), with every section named near the top of `AGENTS.md`, beside what calls for it.
- `docs/ai-review-log.md` (`templates/ai-review-log.md`) and `docs/adr/0001-<first decision>.md` (`templates/adr.md`, e.g. the database choice or how a concurrency rule is enforced).
- `scripts/coverage_critical.py` (`templates/coverage_critical.py`), `scripts/rule-coverage.sh` (`templates/rule-coverage.sh`), `scripts/rule_names.py` (`templates/rule_names.py`), `scripts/gitleaks-worktree.toml` (`templates/gitleaks-worktree.toml`, allowlist in step with `.gitignore`), `scripts/secrets.sh` (`templates/secrets.sh`), `scripts/needs-env.sh` (`templates/needs-env.sh`) where a gate needs a database or another service, and `scripts/lint_baseline.py` (`templates/lint_baseline.py`) when adopting Ruff with many old findings.
- `tools/gitleaks/checksums.txt` (`templates/gitleaks-checksums.txt`).
