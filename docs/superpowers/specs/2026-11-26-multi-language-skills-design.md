# Design: better-code skills for more languages

Date: 2026-11-26. Status: draft for review.

## Intent

`better-code` is an open-source collection of agent skills for projects whose code is written by AI coding agents and reviewed by a human. Today it has one skill, `better-code-go`. This design extends the collection to the most popular languages, for the maintainer's own use and for other people.

Each skill adds only what an agent leaves out by default: tests tied to spec rules, gates proven to fail, an AI review log with a guardrail for each mistake, a list of high-risk changes for line-by-line review, ADRs, and CI that separates blocking checks from reports. About two-thirds of `better-code-go` is language-neutral. The rest (lint additions, tool pinning, coverage tooling, mutation testing, and "rules lint cannot check") is specific to each language.

## Goals

- **Full skills for Python and TypeScript.** Each is held to the same bar as Go: a baseline run with no skill, then runs with it, reviewed by the maintainer, who is fluent in both languages.
- **Experimental skills for Rust, Java/Kotlin and C#.** They have the same structure and are marked experimental in their skill text and in the README until someone fluent reviews them.
- **One source of truth for the language-neutral process**, so the skills cannot drift apart.
- **Every skill installs and works on its own.** Linking one skill folder gives the whole skill.

## Non-goals

- A single combined `better-code` skill (approach B below).
- A plugin or marketplace package. Install stays as it is today: link a skill folder. Packaging can come later.
- Changing what `better-code-go` asks of a project. The restructure moves text around and does nothing else.
- Covering every framework. Each language skill targets the project kinds it names in its description (see "Left to the builder").

## Anti-goals (failure even if it technically works)

- A language skill that restates what agents already do well (choosing a formatter, laying out a repo). The README promises "only what an agent leaves out by default". The baseline run decides what goes in, not a checklist copied from Go.
- Shared text that reads as Go with the word "Go" taken out. Shared blocks must hold up when read in a Python or TypeScript skill.
- An experimental skill that reads as proven. The label must be visible both to the agent using the skill and to the human installing it.
- A sync step that can be forgotten. Drift must fail CI, not depend on someone remembering to run a script.

## Constraints

- Skills load from their `description` alone. The Go skill's plain-prompt test ("build a Go REST API for a team to-do list") passing is the bar each language must meet.
- The repo rule in README "Changing a skill": run the motivating scenario without the change, make it, and run it again. This applies to the Go restructure too.
- Every pinned tool is verified against a checksum, through the language's own package manager where it offers one. In Go this means "built through the module proxy". Each language states its equivalent. Release-binary downloads are out. The one exception is the secrets scanner outside Go, which runs as a container image pinned by digest (see "Each language skill").

## Approaches considered

| | Approach | Trade-off | Outcome |
|---|---|---|---|
| A | A core `better-code` skill holds the neutral contract; thin language skills tell the agent to load it too | No duplication, but installing one language skill gives half a skill, and it relies on the agent following "load this other skill", which is the kind of step the baseline tests showed agents skip | Rejected |
| B | One `better-code` skill with `references/<language>.md` | One install and one source, but a generic description triggers less reliably, proven and experimental content mix in one skill, and existing `better-code-go` installs break | Rejected |
| C | A standalone skill per language. Neutral text lives once in `shared/` and is synced into each skill; CI fails on drift | Each skill installs and triggers alone, "experimental" is just a label on a skill, and Go keeps its name. Contributors edit `shared/`, not the copies | **Chosen by the maintainer** |

## Design

### Repository layout

```
shared/
  blocks/                      # text fragments injected into SKILL.md and references
    agents-md-sections.md
    ci-rules.md
    verify-gates-intro.md
    ...
  templates/                   # whole files copied into each skill's templates/
    adr.md
    ai-review-log.md
skills/
  better-code-go/
  better-code-python/
  better-code-typescript/
  better-code-rust/            # experimental
  better-code-java/            # experimental; covers Kotlin
  better-code-csharp/          # experimental
scripts/
  sync-shared.sh               # writes shared content into skills; --check fails on any difference
Makefile                       # `make check` runs sync --check and any other repo gates
.github/workflows/check.yml    # runs `make check` on push and PR
```

### How sharing works

- **Whole files.** Files in `shared/templates/` are copied byte for byte into each skill's `templates/`.
- **Fragments.** A skill file marks an injection point with a pair of comments:

  ```markdown
  <!-- shared:agents-md-sections -->
  (generated; edit shared/blocks/agents-md-sections.md)
  <!-- /shared:agents-md-sections -->
  ```

  `sync-shared.sh` replaces everything between the markers with the block's content. There is no templating and there are no variables: a block is either fully language-neutral or it is not shared. Language-specific rows (for example the Go "Errors" wording with `_ = f()`) stay outside the markers in each skill.
- **`--check` mode** runs the sync into a temporary copy and diffs it against the tree. Any difference fails, and so do an unknown block name, an unpaired marker, and a skill that lacks a required block (see below). Show it failing once by editing a copy by hand (the repo's own "gates are proven" rule).
- **Every shared block is required in every skill** (builder's call). The shared contract is the collection's core promise, and the Go baseline showed agents skip all of it. A language's baseline decides what that language *adds*. It never removes shared items. If a baseline shows agents already do one of them, keep it anyway and note the finding in that skill's commit message. The sync script keeps the list of required blocks. Blocks are cut by the table or section they sit in, because a Markdown table cannot continue across a marker line. The six blocks are `agents-md-sections`, `ci-rules`, `verify-report`, `common-mistakes`, `report-only-principle` and `deploy-gating`. Making one row optional later means splitting its table into two blocks.
- **Changing a shared block after step 1** (builder's call). This is a normal skill change that touches every skill. Its commit lists the skills affected. If it changes what agents are asked to do, rerun step 3 of the testing protocol (the plain prompt) for each stable skill. A wording-only edit that leaves the instructions unchanged needs no rerun. Before step 1 freezes `shared/`, read each block as it would appear in a Python and a TypeScript skill, and move anything that reads as Go out of the block.
- Generated regions are visible to the agent reading the skill. The marker comments are short, so the cost is small. The note inside tells contributors where to edit.

### What is shared and what is not

| Shared (neutral) | Per language |
|---|---|
| The AGENTS.md sections: spec and rule IDs, tests from rules, gates proven, high-risk changes, AI review log, decisions | The "rules lint cannot check" list and the language wording of the Errors rule |
| The CI rules: one job per gate, blocking vs report-only, stable job ids, deploy only after required checks | The CI snippets (setup steps, caches) and the Dependabot ecosystems |
| The report-only job principle and the deploy-gating prose | The coverage gate, including how critical packages or modules are measured on their own tests |
| The "verify before reporting done" structure | The deliberate violation for each gate |
| The `adr.md` and `ai-review-log.md` templates | Tool choice and pinning for lint, types, vulnerability scan, secrets scan and mutation testing |
| The common mistakes that are not about tools (a report-only job exiting non-zero, tests named after functions only) | The tool-specific common mistakes |

The high-risk list is shared. A language may add items outside the markers (for example `unsafe` in Rust, or `eval`/`pickle` in Python).

### Each language skill

Same shape as Go: `SKILL.md` with the four-part contract (AGENTS.md sections, `make check` gates, CI/CD rules, required files), "Verify before reporting done", and "Common mistakes"; `references/<language>.md` and `references/ci-cd.md`; and `templates/`.

- **The task runner may differ.** The contract names a single `check` entry point. Go uses `make check`. A language may use its native runner instead (`npm run check`, `just check`, `uv run poe check`) if the baseline shows agents reach for it. Shared text therefore says "the check command" and each skill names its own. Decide this per language after the baseline (left to the builder), and record it in that skill.
- **The secrets gate keeps both scopes**: git history and the working tree.
  - **Go** keeps gitleaks built through the module proxy, as it does today.
  - **Every other language** runs the official gitleaks container image, pinned by digest. The digest is a content hash, so the checksum constraint holds. The image is named in a small `tools/gitleaks/Dockerfile` (`FROM <image>:<tag>@sha256:<digest>`). The check command builds or runs it, and Dependabot's `docker` ecosystem covers `/tools/gitleaks` so the digest stays current.
  - Each skill says plainly that its check command needs Docker locally. CI runners already have it.
  - When building the first of these skills, confirm that Dependabot actually opens a pull request for the digest, and show the gate failing on a fake token, as the Go skill does. The working-tree scan mounts the repo read-only and uses the same allowlist config as Go (`scripts/gitleaks-worktree.toml`).

  Rejected options: requiring a Go toolchain only to build gitleaks, because many Python and TypeScript developers won't have Go installed; and native scanners such as detect-secrets or secretlint, because they don't scan git history.
- **Mutation testing stays report-only**, with the same rule that a run testing zero mutants is a failure, not a score.

### Experimental skills

- `SKILL.md` opens with a one-paragraph banner after the title: the skill is experimental, has not been reviewed by a fluent maintainer, and the agent should state this to the user when it applies the skill.
- The README table has a Status column: `stable` or `experimental`.
- The description does not say "experimental", so triggering still works the same way.
- Testing: steps 1 and 2 of the protocol (baseline, then the skill with an explicit prompt), reviewed by an agent, not the maintainer. A skill becomes stable after a fluent reviewer runs all four steps.

### Testing protocol (per stable language)

The same four steps as Go, recorded in the skill's commit message and summarised in the README:

1. **Baseline, no skill.** Fresh agents in empty folders set up a repository and write a small service in the language. The maintainer reviews the output and lists the gaps and the mistakes. This list decides the skill's contents.
2. **Skill, explicit prompt.** Every gap from step 1 is closed and the check command passes.
3. **Skill, plain prompt.** The skill loads from its description alone, with no pointer in `CLAUDE.md`.
4. **Feature work in the generated repository.** A later agent writes rules before code, names tests after rules, flags high-risk lines, and logs its own mistakes. Removing a guard makes a test fail.

### Order of work

1. **Restructure with Go only.** Add `shared/`, the sync script, the Makefile and the workflow. Move Go's neutral text into blocks, make sure Go-specific wording stays outside them, and run the Go plain-prompt scenario again to confirm nothing changed in behaviour. Show the drift check failing once.
2. **Python** (stable).
3. **TypeScript** (stable).
4. **Rust, Java/Kotlin, C#** (experimental), in that order of popularity among AI-agent users. Each can be done independently once step 1 lands.
5. **README**: Status column, a section for contributors on `shared/` and the sync, and an update to the line "Other languages will follow".

Python and TypeScript can run in parallel after step 1. They touch different skill folders and share only `shared/`, which step 1 freezes.

## Decided by the maintainer

- Open-source collection, for the maintainer and for others.
- Python and TypeScript are stable and maintainer-reviewed. Rust, Java/Kotlin and C# are experimental.
- Approach C: standalone skills, with shared text synced from one place and drift failing CI.
- Secrets scanning outside Go: the gitleaks container image pinned by digest. Go keeps its module-proxy build.

## Left to the builder

- The exact split of Go's text into blocks, within the rule that a block is fully neutral.
- The sync script's implementation (POSIX shell is preferred, matching `coverage-gate.sh`).
- Per language, after its baseline: tool choices, pinning, the coverage-gate mechanism, the mutation tool, the check entry point, and the "rules lint cannot check".
- The small service used in each baseline. Something comparable to the Go one (a REST API with a rule worth testing, such as booking overlap) keeps the results comparable.
