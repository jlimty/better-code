# 0004. Evaluations confirm fixes by inspecting the repository and replaying checks

Status: accepted. Recorded 2026-12-13. Consolidated 2026-12-16. Amended 2026-12-22: the TypeScript skill has no templates, so the template signature checks and the TypeScript 7 lint check are gone. Contributors plant bad changes by hand instead ([0009](0009-typescript-skill-is-a-contract.md)). Amended 2026-12-23: the Go and Python skills have no templates either. We removed the handoff probe because the current skills don't write the rule IDs it needs.

Decided by: Jason Lim and the agent.

## Context

The evaluation harness had grown to two runners (an offline seeded runner and an online runner), 19 cases, about 150 graders, per-agent log readers and model judges. A full pass took hours per agent and close to a third of commits were evaluation maintenance, while three adoption runs on real repositories immediately found five problems that none of the graders caught. Meanwhile, the failures that mattered most — downgrading a compiler, hijacking an existing script, reversing `.gitignore`, calling a local database — could only be seen by comparing against the starting commit.

## Decision

- **The first purpose of evaluations is to confirm a fix and screen adoption regressions.** Finding new failure modes is left to real repositories. Supporting broad per-agent benchmarks comes last: `README.md` gives a stack table and model-tier warning pointing to the dated record in [docs/results.md](../results.md). Keeping the 19-case matrix or maintaining a live per-agent checkmark grid was turned down.
- **One runner (`make eval-agent`) across all adapters.** Runs happen in real git repositories with the agent's normal network mode. The separate offline runner and built-in no-skill comparison mode were removed because they behaved differently from real adoption.
- **A run is judged deterministically by the repository it leaves behind.** Per-agent log readers, `llm` graders and `tool_used` checks were removed; no model judges a run. Gates are checked by template signatures, and the final message is checked only for simple facts (asking a question, naming the TS 7 lint gap). Turned down: asking agents to write a self-reported gate checklist (easy to game and fails valid adoptions), planting a defect for every gate (layout-dependent), and tool-specific hooks.
- **Standalone scripts check adoption and handoff on both fixtures and real repositories.** `scripts/adoption-check.sh` compares the workspace against the starting commit without running repository code (supporting `--expect` rules including `unattended` and `read-only` with `--inventory`). `scripts/handoff-probe.sh` mutates spec rule IDs out of test names and requires the check command to fail naming each rule.
- **Checks and gate templates are proven by replay in `make check`.** Every check script and executable gate template gets deterministic fixture tests (`scripts/test-*.sh`) that run in seconds without calling an agent.

The detailed design and known limits live in [the evaluation design](../evals/design.md).

## Consequences

- No model judge or extra login is needed to grade a run, and every agent adapter runs the same way.
- A contributor can verify an adoption on their own repository with the same `adoption-check.sh` and `handoff-probe.sh` scripts the runner uses.
- Signature checks cannot prove every installed gate executes cleanly on its own, and whether the agent loaded the skill is no longer inspected directly; a human still reads the final message and diff.
- `scripts/adoption-check.sh` currently parses single-manifest Node.js layouts (`package.json` + one root lock file) and reports `n/a` for unsupported layouts.
- Revisit planting per-gate defects if real runs repeatedly install broken gates that pass signature checks, and revisit the broad suite before publishing any cross-agent reliability claim.
