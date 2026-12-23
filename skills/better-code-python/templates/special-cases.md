# Special cases

`AGENTS.md` says when to read each section. A new rule goes here unless nearly every change needs it. Name each new section in `AGENTS.md`, beside what calls for it.

## Spec files, rule IDs and skipped tests

A stable ID starts a bold list label (`- **BOOK-1** …`) or a table row's first cell. Fenced examples don't count. See `scripts/rule-coverage.sh` where installed. Unknown IDs under active prefixes fail. Remove a prefix's tests with its last rule. Add each new spec file to the list in `AGENTS.md`, and to the files the `rules` gate reads where it is installed.

An ID counts only at a word start in a test's own name. Comments, docstrings, files, classes, suites, subtests and unconditional skips don't count. Review conditional and in-body skips.

## Gates, lint and baselines

Prove each new or changed gate fails on deliberate violations and on missing or crashing tools. Restore and show a pass.

A lint disable names its exact rule and gives a one-line reason.

<If there is a baseline: After a fix, lower it with `command`. Never raise or regenerate it.>

## Decisions

Record lasting decisions in `docs/adr/NNNN-title.md`: context, decision, who decided, consequences. Amend or supersede a revisited record in the same change.

## Merging and deploying

Deploy only after every required check passes on `main`.

Required and report-only checks: <the job ids, or the workflow file whose header lists them>.

## Blocked commands

Never get around a sandbox refusal by changing code, tests, config or dependencies, using substitutes or skipping tests. Report `not run` with the command and the refusal.
