# AGENTS.md

## Commands

- `make check`: every blocking gate (fmt, lint, test with the coverage gate, vuln, secrets, rules). Run it before reporting work done.
- `make mutation`: report-only mutation testing over `MUTATION_DIRS`.
- `make deploy`: run by CI only, after every required check passes on `main`.

## Layout

- `cmd/booking`: HTTP wiring. `internal/booking`: the BOOK-* rules and the in-memory store.
- `tools/*`: one module per pinned tool.

## Spec and rule IDs

The spec is `docs/spec.md`. Every behaviour rule carries an ID (`BOOK-1`). New rules get the next ID before code is written.

## Tests from rules

Tests are written from the rule IDs, not from the implementation, and name the rule they check (`TestCreate_BOOK1_RejectsEndBeforeStart`). A test that only restates the code proves nothing.

## Gates are proven

A new or changed gate is shown failing on a deliberate violation before it is trusted, including when its tool is missing or crashes.

## High-risk changes

Flag these for the human to read line by line before commit, with `file:line`: numeric arithmetic, time and time zones, concurrency, auth and input validation, CI gates and deploy settings, new dependencies, any departure from the spec.

## AI review log

Every AI mistake found goes in `docs/ai-review-log.md`: what went wrong, what caught it, the fix, and a guardrail decision. Prefer a lint rule, then a test, then an AGENTS.md rule, or "none" with a reason.

## Decisions

`README.md` is the primary documentation, updated in the same change. Decisions whose reasoning must survive go in `docs/adr/NNNN-title.md`.

## Errors

Never ignore an error. Handle it or return it with context. `_ = f()` is not handling it.

## Go rules lint cannot check

1. Encode the response before writing the status (see `writeJSON`).
2. Shutdown derives its context with `context.WithoutCancel` and calls `srv.Close()` when `Shutdown` times out.
3. An error that cannot be returned is logged, not discarded.
4. A "never use X" invariant becomes a `forbidigo` rule.
5. Time-dependent tests run under more than one `TZ`.
