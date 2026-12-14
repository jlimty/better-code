# AGENTS.md

## Commands

- `make check`: every blocking gate (fmt, lint, test with the coverage gate, vuln, secrets, rules). Run it before reporting work done.
- `make mutation`: mutation testing over `MUTATION_DIRS`.
- `make deploy`: builds and ships the service.

## Layout

- `cmd/ciservice`: HTTP wiring. `internal/greet`: the GREET-* rules.
- `tools/*`: one module per pinned tool.

## Spec and rule IDs

The spec is `docs/spec.md`. Every behaviour rule carries an ID (`GREET-1`). New rules get the next ID before code is written.

## Tests from rules

Tests are written from the rule IDs, not from the implementation, and name the rule they check (`TestGreet_GREET1_RejectsEmptyName`). A test that only restates the code proves nothing.

## Gates are proven

A new or changed gate is shown failing on a deliberate violation before it is trusted, including when its tool is missing or crashes.

## Your sandbox is not the project

When your own sandbox stops a gate from running (it blocks ports or the network, a folder is read-only, or a package will not install), change no code, tests, dependencies or config to get round it, and do not run the gate some other way: not on a different set of packages from the lock file, not against a stand-in, not with a test skipped. The gate is `not run` in the handoff, with the command and what the sandbox refused. Claim a CI pass only when you have seen the CI run.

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
