# 0001. Adoption first, TypeScript primary, advice not a standard

Status: accepted. Recorded 2026-12-13.

Decided by: Jason Lim.

## Context

The skills began with new projects in five languages. Most people who try them already have a repository. Early adoption runs on real repositories showed that the larger problem was how much adoption changed without being asked, not how long setup took. There is one maintainer.

## Decision

- **Adoption in an existing repository comes before new projects.** Where the two pull apart, adoption wins.
- **TypeScript is the primary language**, then Go and Python. Java and Rust were removed until there are more contributors. Keeping five languages equally strong was turned down as more than one maintainer can keep true.
- **The skills give advice, not a standard.** In an existing repository the project's own choices are the default: its toolchain, versions, scripts and ignore rules. Enforcing one layout everywhere was turned down because it made adoption change too much.
- **better-code is the repository side only.** How a person plans, writes and reviews code belongs to them and to workflow skills.
- **No machine-level installs are required.** A user should not have to install Docker or global binaries the project does not already use. Dev dependencies in the project manifest and tools that gate scripts fetch and checksum-verify themselves are fine. Reading the rule as forbidding dev dependencies was turned down.
- **Public claims stay light.**

## Consequences

- Changes are judged first by what they do to an adoption.
- Go and Python follow TypeScript, so they can lag behind it.
- New-project results are kept as a dated record ([results.md](../results.md)), not maintained on every change.
- Revisit the language list when there are more contributors, and the priority order if new projects become the common first use.
