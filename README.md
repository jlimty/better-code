# better-code

Agent skills for projects whose code is written by AI coding agents and reviewed by a human.

Each skill adds only what an agent leaves out by default. Agents already write idiomatic code and set up a reasonable repository; what they skip are the controls that make their work safe to review: tests tied to spec rules, gates proven to fail, a log of AI mistakes with the guardrail each one led to, and CI that separates blocking checks from reports.

## Skills

| Skill | For | Status |
|---|---|---|
| [`better-code-go`](skills/better-code-go/SKILL.md) | Go services and tools: repository setup, quality gates, CI/CD and `AGENTS.md` | stable |

Python and TypeScript are next, as stable skills reviewed by a maintainer fluent in each. Rust, Java/Kotlin and C# will follow as experimental skills until someone fluent reviews them.

## What `better-code-go` adds

- **`AGENTS.md` sections**: spec rule IDs, tests written from rules and named after them, gates shown failing before they are trusted, a list of high-risk changes for line-by-line human review, an AI review log, ADRs, and Go rules that lint cannot check.
- **Gates**: secrets scanning (gitleaks over history and working tree), a stricter coverage bar for critical packages measured from their own tests, lint additions (`errcheck` with `check-blank`, `errorlint`, `contextcheck`), and report-only mutation testing.
- **CI/CD**: named required checks, report-only jobs that never block, deploys gated on every required check, tools built through the Go module proxy, Dependabot for tool modules.
- **Templates**: coverage gate script, gitleaks working-tree config, AI review log, ADR.

## How it was tested

Following the write-a-failing-test-first approach for skills:

1. **Baseline, no skill.** Fresh agents in empty folders set up a Go repository and wrote a small service. The code was idiomatic and the repository solid, but it had no secrets scan, no tests tied to rules, no review log, no high-risk list, no ADRs, no critical-package coverage, and the "prove each gate fails" practice was not written down for later agents. The coding run also discarded errors and wrote HTTP status before encoding the body.
2. **With the skill, explicit prompt.** The skill loaded from its description alone and every gap above was closed; `make check` passed.
3. **With the skill, plain prompt** ("build a Go REST API for a team to-do list"). The skill still loaded, with no pointer in `CLAUDE.md`.
4. **Feature work in the generated repository.** A later agent wrote spec rules before code, named every test after its rule, added the booking package as critical, flagged high-risk lines with `file:line`, and logged its own mistakes. Removing the overlap lock made the concurrency test fail.

After the shared-text restructure, step 3 was rerun with the same plain prompt. The skill loaded from its description; the run needed one scripted answer (SQLite) because another installed skill paused it to ask about storage. The resulting repository had every `AGENTS.md` section, the four contract files and a passing `make check`. Its permissions did not let it read the skill's reference files, so that rerun covers `SKILL.md` only.

## Install

Clone the repository and link the skill into your user skills folder, so edits here take effect everywhere:

```sh
git clone https://github.com/jlimty/better-code.git ~/GitHub/better-code
ln -s ~/GitHub/better-code/skills/better-code-go ~/.claude/skills/better-code-go
```

Claude Code loads the skill when a task matches its description, for example starting a Go project or setting up its CI. To use it explicitly, ask for it by name.

## Changing a skill

Treat a skill edit like a code change: run the scenario that motivated it without the change, make the change, and run it again. Record what changed and why in the commit message.

### Shared text

The language-neutral parts of every skill live once in `shared/`. Text between `<!-- shared:NAME -->` and `<!-- /shared:NAME -->` in a skill is generated from `shared/blocks/NAME.md`, and each skill's `templates/` gets a copy of every file in `shared/templates/`. Edit the files in `shared/`, not the copies, then run:

```sh
make sync
make check
```

CI runs `make check` and fails when a skill is out of date with `shared/`. A shared change that alters what agents are told to do, rather than only its wording, means rerunning the plain-prompt test for each stable skill.
