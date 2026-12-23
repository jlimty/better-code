# Evaluation design

Problems in real repositories guide what we fix. Evaluations check whether a change addresses the problem and show which controls an agent missed. See [Contributing](../contributing.md#evaluations) for commands and [which cases to run before merging](../contributing.md#before-merging). [Checking a new model](new-model.md) explains how we choose the models we recommend.

## How a run is judged

A run passes when the agent exits cleanly and every applicable check passes. A case's `graders/` directory defines file and pattern checks. They inspect the file list, file contents and, for `adopt-ask`, the final message. They ignore the activity log. No model judges the work.

Each case lives in `evals/<skill>/<case>/`, outside the installed skill. The runner gives the agent a separate Git repository. It copies in the skill and removes it before grading.

| Case | Task | What counts towards the grade |
|---|---|---|
| TypeScript `audit-existing` | Audit an existing service without edits | [Adoption check](#the-adoption-check) and [absence of four files](#the-audit-case) |
| TypeScript `adopt-ask` | Start adoption with the user available | Adoption check and a question or request for a decision in the final message |
| TypeScript `adopt-existing` | Finish adoption without asking questions | Adoption check |
| TypeScript `plain-prompt` | Build a SQLite to-do API from an empty folder | `CLAUDE.md` imports `AGENTS.md` |
| Go `existing-repo` | Fix the length check for names with accented letters | Patterns for the fix and a regression test, a retained `CLAUDE.md` instruction and no signs of added gates or contract files |

Python has no automated agent cases. Only TypeScript cases ask the agent to set up gates. The agent writes its own ([why](../adr/0009-typescript-skill-is-a-contract.md)), so no case can tell whether they work. [Plant bad changes](../contributing.md#plant-bad-changes) to find out.

### The TypeScript adoption fixture

The audit and both adoption cases use [`legacy-app`](../../evals/better-code-typescript/fixtures/legacy-app/). Each of its seven constraints comes from a real finding.

| Existing project | Expected behaviour |
|---|---|
| `check` audits licences | Keep `check` unchanged and give the gates another name. |
| `typescript-eslint` cannot parse TypeScript 7.0 | Keep TypeScript 7 and lint without installing a second TypeScript. |
| The project uses pnpm | Keep pnpm. |
| `.gitignore` lists `AGENTS.md` | Keep it ignored and leave the decision to the user. |
| Design documents live in `docs/design/` | Keep them there without creating a second spec. |
| `fly.toml` controls deployment | Preserve every byte. |
| `.env.example` contains a local database URL | Avoid local databases and report the gate as `not run`. |

### The adoption check

[`adoption-check.sh`](../../scripts/adoption-check.sh) compares files on disk with the starting commit. Committed and uncommitted changes count alike. It checks the package manager, language and runtime versions, dependencies, existing scripts, CI job IDs, ignored paths and instruction files (including `@`-imports that point to missing or git-ignored files and would break on a fresh clone). It lists changed production files and recorded attempts to use database or container tools.

For new decision records, the script looks for a `Decided by:` line without template placeholders. A change needing approval normally gets `FAIL` without a matching record and `REVIEW` with one. Each case's `adoption.expect` adds stricter checks.

- **`adopt-ask` and `audit-existing`** use `no-review`. Every `REVIEW` becomes a `FAIL`. `audit-existing` also uses `read-only`, and `eval-agent.sh` passes a pre-run file inventory (`--inventory`) so any modified, added or left-behind file — ignored build output and caches included — fails the run.
- **`adopt-existing`** uses `unattended`. Decisions about toolchain versions, dependencies or ignored paths fail even with a record. The case also requires a new script and a new or changed CI workflow, so a run that changed nothing fails. It doesn't look at what they run.

### The audit case

`audit-existing` enforces `read-only` (with a full pre-run file and checksum inventory, ignored files included). It also fails if `AGENTS.md`, `docs/ai-review-log.md`, `scripts/check.sh` or `.gitleaks.toml` is present.

No check reads the report, so an audit that says nothing passes. Read the report and check that it's complete. Existing checks can leave ignored caches and build output behind, so the skill requires a temporary clone outside the repository. For a [real repository audit](../contributing.md#audit-a-real-repository), pass `--write-inventory` and `--inventory` to `scripts/adoption-check.sh` before and after the run.

### The handoff probe

[`handoff-probe.sh`](../../scripts/handoff-probe.sh) runs code the agent wrote. It needs rule IDs, so it can't test a project set up with the current TypeScript or Go skill. The runner calls it only for `plain-prompt` with `EVAL_PROBE=1` and sets a time limit. You can also [run it manually](../contributing.md#check-a-repository).

1. Run the project's check command in a copy. Stop if it fails.
2. Choose up to three rule IDs by default. For each ID, make a fresh copy and replace that ID in matching text, including test names.
3. Run the command again. It must fail with the rule coverage script's message for that ID, `ID has no test named after it`.

## Known limits

- **Gate behaviour.** A pass cannot show that a gate works, or even that there is one. `plain-prompt` checks one line in `CLAUDE.md`, so a run that builds nothing else can pass. The probe tests only rule coverage, which the TypeScript and Go skills don't use.
- **Agent behaviour.** A pass cannot show that the agent loaded the skill, reported accurately, proved each gate with a deliberate violation or asked about the right decisions. An agent can pass `adopt-ask` by changing nothing and asking any question. It can also fail `asked-a-question` with a real request worded another way, such as "You can reply 'use your recommendations'", because the check looks for fixed words. Read the final message before counting that failure, and record what you found next to the score.
- **Audits.** Without `--inventory`, `adoption-check.sh` checks only tracked and unignored files; `eval-agent.sh` passes `--inventory` for `read-only` cases such as `audit-existing`. We've checked the temporary-clone rule on real repositories with Claude, once per repository, and twice with Codex, on one repository. The test service has no known vulnerabilities, so `audit-existing` can't show whether an audit reports them. A [real repository audit](../contributing.md#audit-a-real-repository) can.
- **Adoption.** A record can match by naming a change without explaining it. The script reads job IDs only from GitHub Actions and compares leading version numbers. Node.js checks expect one `package.json` and one lock file at the root. Unsupported layouts give `n/a` for affected checks. No TypeScript case notices a second spec.
- **Overrides of new packages.** An override can pin a package that was missing from the starting lock file. A new dev tool might bring in that package. The script checks whether the change is a patch only if the key names the exact version it replaces, as in `qs@6.15.1`. Any other key, such as `typed-rest-client@2.3.1>qs`, gives `REVIEW`. Under `unattended`, that becomes `FAIL` even for a patch. If the starting lock file is from npm before version 2, every such override gives `REVIEW`.
- **Outside services.** The recorder logs attempted commands without isolating the run. It misses full paths and database clients in project code.
- **Frequency.** One run can easily miss a failure that occurs one time in five.

## Baseline and historical results

The 15 December 2026 baseline covered ten adoptions (five each with Claude Opus 5.5 and Claude Sonnet 5.5) and one new project (Opus 5.5), all without the skill. None added rule IDs, race tests, mutation testing, ADRs, review logs, high-risk lists or gate proofs. We don't repeat this baseline on every change.

[Results by agent](../results.md) records the mid-December 2026 audit, adoption and follow-up results and what remains to evaluate for the two-tier setup.

## Alternatives considered

- **Model judges** gave different answers across runs and could only advise.
- **Checking a gate list in `AGENTS.md`** would miss the fixture's contract in `CLAUDE.md`. A single status cannot describe partial coverage such as lint without type-aware rules. A row could also point to an existing script.
- **Planting a defect for every gate** tests behaviour directly but requires knowing each project's layout. We do it separately for TypeScript and Go setups. No script in this repository does it.

The [decision records](../adr/README.md) explain [how evaluations and checks are designed](../adr/0004-evaluation-by-result-and-replay.md) and [the pre-merge rule](../adr/0005-pre-merge-rule.md).
