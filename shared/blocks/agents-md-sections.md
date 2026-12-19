Keep every line of the project's instructions. New repos get `AGENTS.md` and a `CLAUDE.md` containing only `@AGENTS.md`. Add the import to existing `CLAUDE.md` only if it works on a fresh clone ([adoption.md](references/adoption.md)).

Merge both tables' guidance using the project's commands, paths, layout and conventions. Lead additions with one short section on the first three rows and the README rule. Group the rest by when it applies.

| Section | What it must say |
|---|---|
| **Behaviour** | List each current spec's path. If none exists, create one with rules before code. Check a feature exists before extending it. Build a missing prerequisite only if the request covers it and its contract is clear. Otherwise report the blocker and finish independent work in scope. Mark unbuilt behaviour in the first edit to its rule using local conventions or `[pending]` after the ID. On existing rules mark only the new clause. Keep IDs and tests. Clear the mark when the code works and a relevant test passes. |
| **Tests** | Derive assertions from the rules. Check fixture formats and units against the defining schema, producer or a known valid fixture. Every rule, including pending ones, needs a test whose own name has its ID at a word start. Comments, docstrings, files, classes, suites, subtests and unconditional skips don't count (see language reference). Review conditional and in-body skips. |
| **Verification** | Name the full check command. Run it after the last edit, even if focused tests passed. Fix failures the change caused and rerun. A failure is pre-existing only if the starting state shows it. Never accept advisories or weaken checks, thresholds, baselines or rules to pass. Report the command, observed result, unfinished work and why checks failed or didn't run. |
| **Rule IDs** | A stable ID starts a bold list label (`- **BOOK-1** …`) or a table row's first cell. Fenced examples don't count. See `scripts/rule-coverage.sh` where installed. Unknown IDs under active prefixes fail. Remove a prefix's tests with its last rule. |
| **Gate changes** | Prove each new or changed gate fails on deliberate violations and missing or crashing tools. Restore and show a pass. |
| **Sandbox** | Never bypass sandbox blocks by changing code, tests, config or dependencies, using substitutes or skipping tests. Report `not run` with the command and refusal. Claim CI passes only from a run you saw. |
| **High-risk** | Flag arithmetic and money (overflow, rounding), time and zones, concurrency, SQL and transactions, auth, input validation, CI gates, deploy settings, new dependencies, and spec departures for line-by-line human review before commit. |
| **AI review log** | Log each AI mistake in `docs/ai-review-log.md` with its cause, detection, fix and guardrail decision. Prefer lint, then a test, then an instruction, or explain why none fits. |
| **Handoff** | Final messages and PR descriptions carry both labels. `High-risk:` lists a file and lines or a named function, constraint or migration for each risk, or `none`. `Review log:` gives the logged mistake and guardrail, or "no mistake of mine to log". |
| **Decisions** | Update `README.md`, the main guide, in the same change. This can follow the code. Record lasting decisions in `docs/adr/NNNN-title.md` (context, decision, consequences). Amend or supersede revisited records in the same change. |

Copy `templates/ai-review-log.md` and `templates/adr.md` for new files. Record the first ADR (`0001-*.md`) on setup.
