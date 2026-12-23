Keep every line of the project's instructions. Leave its lists as they are; add yours after. New repos get `AGENTS.md` and a `CLAUDE.md` with only `@AGENTS.md`. Add the import to existing `CLAUDE.md` only if it works on a fresh clone ([adoption.md](references/adoption.md)).

`AGENTS.md` loads in every session, so add only what nearly every change needs. The rest goes in `docs/special-cases.md`. Link to it, never `@import` it.

Add this table's rules to `AGENTS.md` in order, each once, as briefly as its meaning allows, using the project's commands, paths, layout and conventions. "Every change" is one numbered list; the language table below adds to it.

| Section | What it must say |
|---|---|
| **Before you write code** | Put this near the top. List each current spec's path to read. If none exists, create one with this change's rules. Then name the `docs/special-cases.md` sections to read, each beside what calls for it (below). |
| **Every change: behaviour** | Check a feature exists before extending it. Build a missing prerequisite only if the request covers it and its contract is clear. Otherwise report the blocker and finish independent work in scope. Write or update a change's rules alongside its code and tests, in any order. Don't stop after writing rules: finish the code and its tests. Behaviour is built when the code works and a test for it passes. Keep existing IDs and tests. Remove new rules, clauses and tests for anything you didn't build, and report it as unfinished. |
| **Every change: tests** | Every rule needs a test with its ID at a word start in the test's own name. Assertions check what the rule says. |
| **Every change: mistakes** | Log every notable AI mistake in `docs/ai-review-log.md`, as its header says. |
| **Every change: verification** | Name the full check command. Run it after the last edit, even if focused tests passed. Fix failures the change caused and rerun. A failure is pre-existing only if the starting state shows it. Never accept advisories or weaken checks, thresholds, baselines or rules to pass. |
| **Data formats** | List stored fields whose format type checks miss (dates, money units, codes, ID shapes) and their schemas; keep it current. Tests build such records with one builder per type that runs its schema. |
| **Final handoff** | For final handoffs (done or blocked) and PR descriptions, not progress notes. Report the command, observed result, unfinished work and why checks failed or didn't run. Claim CI passes only from a run you saw. Then both labels. `High-risk:` lists what needs line-by-line human review before commit: a file and lines or a named function, constraint or migration for each risk in arithmetic and money (overflow, rounding), time and zones, concurrency, SQL and transactions, auth, input validation, CI gates, deploy settings, new dependencies and spec departures, or `none`. `Review log:` gives the logged mistake and guardrail, or "no mistake of mine to log". |

Copy `templates/special-cases.md` to `docs/`, fit it to the project and language (test names, skips), and add the language rules that go there. Name every section in `AGENTS.md`: first what the change does (`- writes to the database: "Database writes"`), then what can come up during the work.

| Section | What calls for it |
|---|---|
| Spec files, rule IDs and skipped tests | Adding a spec file, adding or removing a rule ID prefix, skipping a test |
| Gates, lint and baselines | Adding or changing a check, its settings, a baseline or CI; disabling a lint rule |
| Decisions | Settling something for later changes, or altering what a record in `docs/adr/` settled (name that folder) |
| Merging and deploying | Merging or deploying, or changing how either works |
| Blocked commands | Anything the sandbox blocks (a command, port or network), before trying another way |

Copy `templates/ai-review-log.md` and `templates/adr.md` for new files. Record the first ADR (`0001-*.md`) on setup. If Git ignores `docs/`, keep all three files in a tracked folder.
