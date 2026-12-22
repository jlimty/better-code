# Verifying gates in better-code-typescript

Run `npm run check` (or the repository's gate command) and show each new or changed gate failing once on a deliberate violation, then restore:

| Gate | Deliberate violation |
|---|---|
| `check` runs every gate | the lint violation below: `check` fails, its `check: failed:` line names `lint`, and its output still shows `audit` and the gates after it running |
| `secrets` | a fake token in a common token format in an untracked file such as `.env.example` (delete it afterwards); then change one digit of this platform's line in `tools/gitleaks/checksums.txt` and run it with an empty cache (`GITLEAKS_CACHE=$(mktemp -d "${TMPDIR:-/tmp}/gitleaks.XXXXXX")`): it must fail on the checksum, not fall back (restore the file afterwards) |
| `rules` | add a rule to `docs/spec.md` with no test; then a test whose name carries a number the spec lacks under a prefix it uses (`BOOK-99` when the spec has `BOOK-1`; an unknown prefix is not checked); then break the listing (a test file that does not compile); then make a rule's only test `it.skip` or `it.todo`: each must fail `npm run rules`. A rule ID only in a `describe` title around the test must fail too |
| `audit` | `npm audit` in a scratch folder whose `package.json` holds `"lodash": "4.17.20"` (`npm install --package-lock-only --ignore-scripts` first) |
| coverage report | raise a critical module's `min` above its current figure: its line says BELOW and `test` still passes |
| [diff coverage on adoption](adoption.md#coverage-on-changed-code) | add an unimported production module with at least five executable lines on a clean branch. Run `test` against the starting commit. Require `coverage-diff` to report BELOW, name the file and uncovered lines, and still exit 0. Leave the module out of `coverage.include` and confirm it fails as missing, then put it back. Add enough covered changes in another file to pass the overall thresholds and confirm the output shows `overall PASS` while the untested file fails. Cover every changed line but only one outcome of a conditional and confirm branch coverage fails; cover both and see it pass. Confirm the PR checkout fetches the base. |
| `lint` | in a scratch file under `src/`: an unawaited call to an async function, `catch { return null }`, `.catch(() => {})` and `/* v8 ignore next */`; and a `coverage.exclude` entry in `vitest.config.ts` |
| `test:race` | remove the lock or constraint the concurrency tests protect; `npm run test:race` must fail. Where the store is a database, also show the two failures under "Prove the guard" in [database.md](database.md#prove-the-guard) |
| `test:server` | where ports work, show it passing, then failing (the test itself, not the build) when the server does not listen ([http-server.md](http-server.md)) |
| report-only job | reason through it: a failing step still ends the job as success |

## Files checklist (whole contract)

In an existing repository, [adoption.md](adoption.md)'s exceptions come first:

- `scripts/`, copied from `templates/`: `audit-signatures.sh` (npm only), `check.sh`, `coverage-critical.mjs`, `coverage-diff.mjs` when [adoption requires it](adoption.md#coverage-on-changed-code), `mutation-report.mjs`, `rule-coverage.sh`, `rules.sh`, `secrets.sh`, `gitleaks-worktree.toml` (keep allowlist in step with `.gitignore`), and `needs-env.sh` only where a gate needs a database or another service.
- `eslint.config.mjs` from `templates/eslint.config.mjs`, or the oxlint files where [typescript-7.md](typescript-7.md) applies.
- `tools/gitleaks/checksums.txt` from `templates/gitleaks-checksums.txt`.
- `docs/ai-review-log.md` from `templates/ai-review-log.md` and `docs/adr/0001-<first decision>.md` from `templates/adr.md` (TypeScript 6.0 for type-aware lint makes a good first one).
