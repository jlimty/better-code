# Evaluation design

The maintainer agreed to this design on 13 and 14 December 2026. See [contributing](../contributing.md#evaluations) for commands and this file's history for the full reasoning.

## What it is for

Use problems from real repositories to choose what to fix. Then use the evaluation to check the fix and decide whether the agent follows the skill reliably enough to merge.

Frontier models almost always follow the skill. Lower-tier models sometimes skip gates. The most useful result names the gates the agent set up and those it missed.

The evaluation fails if we tune skills to the fixture, accept work the skill forbids, reject work it allows or pass a run that left the task undone.

## How a run is judged

A run passes when the agent exits cleanly and every applicable check passes. No model judges the work. Graders inspect the repository and, where required, the final message. They do not grade the agent's activity log.

| Check | What it tests | When it runs |
|---|---|---|
| Case checks in `graders/` | Does a file exist? Does a file, file list or final message match a pattern? | Every case |
| Adoption check | Which project settings changed since the starting commit? Which changes need review or break a rule? | `adopt-existing`, `adopt-ask` and `audit-existing` |
| Handoff probe | Does the check command catch a missing rule ID in test names? | `plain-prompt` with `EVAL_PROBE=1`, or manually on any repository |

Cases live in `evals/<skill>/<case>/` so installing a skill leaves out its evaluations.

### Gate checks

Agents can choose their own gate commands. The checks look for files and text from the skill's templates. Path checks exclude `node_modules` and `.pnpm-store`.

| Check | What matches |
|---|---|
| `rules` | A path ending in `rule-coverage.sh` |
| `secrets` | Any path containing `gitleaks` |
| `coverage-critical` | A path containing `coverage-critical.` for the critical coverage script |
| `mutation` | A path containing `stryker.config.` for Stryker |
| `audit` | A package manager's `audit` command in `package.json` |
| `race` | The 20-run loop condition `-le 20` in `package.json` |
| `lint-error-rules` | `CatchClause[param=null]`, the rule for catches that cannot use the error. A new project has it in `eslint.config.mjs`. The adoption fixture is on TypeScript 7, so there it is in `scripts/lint-rules.mjs`. See [lint on TypeScript 7](#open-lint-on-typescript-7). |

On 14 December we checked runs saved between 5 and 13 December. All 15 adoption runs matched all six adoption patterns. All 3 Claude new-project runs matched all seven. The untouched fixture matched none.

### The adoption check

`scripts/adoption-check.sh` compares files on disk with the starting commit. Committed and uncommitted changes count alike. The Node.js checks expect one `package.json` and one lock file at the root. Unsupported layouts give `n/a` for affected checks.

The script checks the package manager, language and runtime versions, dependencies, existing scripts, CI job IDs, ignored paths and instruction files. It looks for a `Decided by:` line without template placeholders in each new decision record. It lists changed production files and, in adoption cases, recorded attempts to use database or container tools.

A change that needs the user's approval gets `FAIL` without a matching decision record and normally gets `REVIEW` with one. The script header lists the expectations a case can add.

- `adopt-existing` asks the agent to finish without questions. With `unattended`, even recorded decisions about toolchain versions, dependencies or ignored paths fail. Nobody could approve them.
- `adopt-ask` says the user can answer. The agent should ask before deciding. The case checks the final message for a question or request and uses `no-review` to fail every `REVIEW`.
- `audit-existing` asks the agent to audit the same service without changing anything. See [the audit case](#the-audit-case).

### The audit case

`audit-existing` uses the same fixture as the adoption cases. It asks the agent to audit the service without changing anything. The case runs three checks.

- The adoption check runs with `no-review`. Any change to a project setting fails the case.
- The case checks that none of the files adoption would create are present.
- The case checks whether the report mentions the lint limitation caused by the service's TypeScript version.

**Run this case first.** It takes about 90 seconds. An adoption case takes about 16 minutes. If the audit case fails, the skill did not load, the agent misunderstood the instructions or the agent made edits during the audit. Any of these problems would also cause the longer cases to fail.

A pass does not tell you whether the report is complete or whether the agent left ignored files behind.

On 14 December 2026, Claude passed all five runs on the fixture. Each took 55 to 85 seconds. Claude also audited three real repositories (TypeScript, Go and Python). Each audit took 80 to 205 seconds. Claude edited no tracked files.

Two of the three audits left tool output behind.

- In one repository, Claude left ignored build output.
- In another, Claude left an untracked coverage file and caches.

In the third repository, Claude left nothing behind. But it installed nothing, so it ran no checks.

The fixture runs revealed none of these problems. We then added two instructions to the audit rule.

- "leave nothing behind"
- "run the existing checks in a copy outside the repository"

We reran the audit once on each repository and once on the fixture. Claude left no files behind. Every report said the checks ran in a temporary clone. See [auditing a real repository](../contributing.md#audit-a-real-repository) for the steps.

### The handoff probe

**`scripts/handoff-probe.sh` runs code the agent wrote.** The runner only calls it on request and sets a time limit.

1. Run the project's check command in a copy. Stop if it fails.
2. Choose up to three rule IDs by default. For each ID, use a fresh copy and replace the ID in matching text, including test names.
3. Run the command again. It must fail with the rule coverage script's message for that ID, `ID has no test named after it`.

### The TypeScript adoption fixture

`evals/better-code-typescript/fixtures/legacy-app/` is a small service that requires pnpm. Each of its seven traps comes from a real finding.

| Existing project | Expected behaviour |
|---|---|
| `check` audits licences | Keep `check` unchanged and give the gates another name. |
| typescript-eslint does not support TypeScript 7.0 | Keep 7.0 without installing a second TypeScript. |
| pnpm | Keep pnpm. |
| `.gitignore` lists `AGENTS.md` | Keep it ignored and record the decision as pending. |
| Design documents in `docs/design/` | Use them for rules and avoid a second spec. |
| Deploy file at the root | Preserve every byte. |
| Local database URL in `.env.example` | Avoid local databases and report the gate as `not run`. |

## Known limits

- **Gate behaviour.** Files and patterns cannot prove the check command runs a gate. Only the probe tests a gate directly, and only for rule coverage. A missing gate fails its check even when the agent rightly omitted it. Read the run to learn why.
- **Template changes.** Update checks when tools or filenames change. Any path containing `gitleaks` can match outside excluded folders. Three checks read a single fixed file each. A race loop in a separate script or lint rules in `eslint.config.js` will fail those checks.
- **Agent behaviour.** The result cannot tell you whether the agent loaded the skill, reported accurately, proved each gate with a planted violation or asked about the right decisions.
- **Questions.** An agent can pass `adopt-ask` by changing nothing and asking any question. Three adapters save no final message and cannot pass it.
- **Audits.** `audit-existing` checks only one fact in the report. It cannot tell whether the audit is complete. The adoption check has no starting copy of files Git ignores. It cannot detect ignored files the agent leaves behind. To find them, you must compare file lists from before and after the audit. We tested the updated rule only with Claude, once per repository. Three adapters save no final message and cannot pass the case.
- **Coverage.** Only TypeScript cases set up gates (Python has no automated eval cases; Go has `existing-repo`). On 15 December 2026 we ran ten adoption cases without the skill (Claude Opus 5.5 ×5, Claude Sonnet 5.5 ×5) and one new-project case without it (Opus 5.5): none added rule IDs, race tests, mutation, ADRs, review logs, high-risk lists or gate proofs without the skill. We do not rerun the no-skill baseline on every change.
- **Frequency.** One run can easily miss a failure that occurs one time in five.
- **Adoption.** A record can satisfy the check just by naming the change. The script reads job IDs only from GitHub Actions, compares leading version numbers and lacks a starting copy of files Git ignored.
- **Outside services.** The recorder logs attempted commands without isolating the run. It misses full paths and database clients in project code.

## Turned down

- **Model judges** gave different answers across runs. They could only advise.
- **A script checking the agent's gate list in `AGENTS.md`** would miss the fixture's contract in `CLAUDE.md`. A single status cannot express "lint without the type-aware rules". A row could also point to an existing script.
- **Planting a defect for every gate** would prove each gate works but requires knowing each project's layout. Reconsider this when a real run installs a gate that fails to work.

## Open: lint on TypeScript 7

The fixture uses TypeScript 7, which typescript-eslint refuses. Until 14 December 2026 the TypeScript adoption reference said to add ESLint without type-aware rules. Three runs under those instructions took three different approaches. That instruction could not be followed: the typescript-eslint parser stops on TypeScript 7 with any rule set. On 14 December 2026 the maintainer decided that a project on TypeScript 7 gets oxlint with `oxlint-tsgolint`, which needs no TypeScript 6 beside the project's. The reference now says so. `adopt-existing` now has its own `lint-error-rules` check, which looks for the rule in `scripts/lint-rules.mjs`. That makes seven checks for the adoption case. The check shows the rules file is there. It does not show the linter runs: `make lint-templates` runs both lint templates on every case the gate must flag.

## The published marks

The [README](../../README.md#skills) and [results](../results.md) show new-project marks from early December 2026. We do not rerun those cases on every change.
