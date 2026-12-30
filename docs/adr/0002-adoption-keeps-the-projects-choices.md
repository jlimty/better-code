# 0002. Setup keeps the project's choices and leaves old problems to the user

Status: accepted. Recorded 2026-12-13. Updated 2026-12-23.

Decided by: the maintainer.

## Context

Setup can uncover bugs. Fixing them during setup changes behaviour without permission.

## Decision

- If the user offers to answer questions, ask and wait. Otherwise keep the project's choices and report pending decisions.
- Apply a patch release if it fixes a known security problem and passes the tests. Leave other version changes to the user.
- The user decides on a second linter or a second Python type checker. In TypeScript, the user also decides on another language, compiler or runtime. A linter may bundle its own compiler.
- If Git ignores `AGENTS.md`, leave it ignored. Put the rules in `CLAUDE.md` if Git tracks it. If it tracks neither, add no other file, because agents wouldn't load it. Tell the user.
- Report existing bugs. Leave fixes to the user.
- Record the number of findings for each rule in each file. Counts follow moved files and can only fall. Fail the check if a count rises.
- A secret in a file Git doesn't ignore blocks changes until the user removes it. Tell the user to replace secrets in Git history. Accept only those individual findings.
- If testing simultaneous writes exposes a bug, leave that test out of the check command until the user decides.
- Never weaken a check to pass a run.

## Consequences

Replacing one finding with another under the same rule in the same file can pass unnoticed.
