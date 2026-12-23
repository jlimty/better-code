# 0007. Low TypeScript coverage fails the check

Status: accepted. Decided 2026-12-22. This reverses a decision from 2026-12-21 that was never released. Amended the same day: [0009](0009-typescript-skill-is-a-contract.md) replaces the minimums described below, and the project's check command enforces them.

Decided by: Jason Lim.

## Context

The TypeScript skill sets coverage minimums for the project and for critical modules such as billing. If total coverage is below 80%, changed lines and changed branches each need at least 80% coverage. If tests miss any minimum, `test` fails. `test` must pass before deployment. Once the branch ruleset is active, it must also pass before a merge.

On 21 December we changed the skill to report low coverage without failing the check. In a supervised run, GPT-6 Luna at medium effort had stopped making progress while the full check was failing. Tests covered 41% of changed lines and 31% of changed branches. Luna said it still needed to write tests for two new routes. It never began writing them.

We reconsidered that change on 22 December, after we began recommending Luna at high effort.

- **Luna finished both high-effort runs with the minimums enforced.** We ran the same task twice. In both runs, the check failed at first. No tests covered the two new routes. Luna then wrote the tests. The runs took 10.3 and 6.5 minutes. Seven high-effort runs that only reported coverage took 6.0 to 10.2 minutes.
- **The model acting as the developer accepted work with low coverage in five of those seven runs.** In each, at least one file had less than 80% coverage of changed branches. In two of the five, Luna said low coverage didn't fail the check. In the other three, Luna's final message didn't mention low coverage.

## Decision

- **`test` fails locally and in CI if TypeScript coverage is below any minimum.** Go and Python already do this.

Turned down:

- **Reporting low coverage without failing the check.** This never delays work. It depends on someone reading the report.
- **Failing only in CI.** We tried this twice with Luna at medium effort. Both times Luna was told to raise coverage because CI would fail. Neither run finished.

## Consequences

- **Weaker models can stop making progress.** Luna did at medium effort.
- **Fixes to old, untested code may need extra tests.** The minimum for changed code applies when you change five or more executable lines.
- **Meeting a coverage minimum doesn't prove the tests are good.** Luna's tests caught 67% and 66% of planted bugs in the two runs with enforced minimums. They caught 69% and 65% in the two report-only runs we measured. One test added after a coverage failure expected the wrong status code because the program returned it.
- **The coverage minimums caught tests that checked nothing.** In a later run, three of Luna's first tests never called the app. The rules check accepted them. The coverage minimums were the only check that still failed.
- **All high-effort runs used one task in one project.** Revisit if the minimums stop a model we recommend from making progress. Also revisit if agents add tests that check nothing just to pass.
