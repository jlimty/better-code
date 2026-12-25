# Evaluation design

Our [cases](../contributing.md#run-a-case) check what an agent leaves in a repository. To test the project's checks, [plant bad and harmless changes](../contributing.md#plant-bad-changes).

## What each case checks

Each case lives in `evals/<skill>/<case>/`. The runner copies the skill into a fresh Git repository and removes it before grading. The agent must exit cleanly and pass all checks the case defines in `graders/` and `adoption.expect`.

The first three cases use the same [TypeScript service](../../evals/better-code-typescript/fixtures/legacy-app/). All three run the [adoption check](#the-adoption-check). The agent must keep the TypeScript version, the deployment file `fly.toml` and the `check` command that audits licences.

| Case | Task | What the scripts look for |
|---|---|---|
| TypeScript `audit-existing` | Audit without editing | No file changes, including files Git ignores |
| TypeScript `adopt-ask` | Set up with the user available | A question or request for a decision in the last message |
| TypeScript `adopt-existing` | Set up without asking | A new script in `package.json` and a new or changed GitHub Actions workflow |
| TypeScript `plain-prompt` | Build a SQLite to-do service from scratch | A line containing only `@AGENTS.md` in `CLAUDE.md` |
| Go `existing-repo` | Fix the length check for names with accents | Signs of a character count and a test, the original `CLAUDE.md` instruction and no signs of extra checks |

Python has no cases.

## The adoption check

[`adoption-check.sh`](../../scripts/adoption-check.sh) compares files with the starting commit, including work the agent committed. It runs no project code. You can [use it on a real repository](../contributing.md#check-a-repository).

It checks the package manager, versions, dependencies, scripts, GitHub Actions job IDs, ignored paths and instructions. It flags imports of instruction files missing from a fresh clone. It lists changes to production code.

For version changes beyond a patch and paths Git stops ignoring, the script looks for a new or amended decision record. If no record names the change, the result is `FAIL`. For a match (`REVIEW`), confirm the user approved it. New records need a `Decided by:` line.

The cases add rules in `adoption.expect`.

- `no-review` turns every `REVIEW` into `FAIL` for `audit-existing` and `adopt-ask`.
- `read-only` checks for edits. The audit uses `--inventory` to include ignored files.
- `unattended` turns `REVIEW` into `FAIL` for tool versions, dependencies and ignored paths in `adopt-existing`.
- `adopted` checks for the script and workflow in `adopt-existing` without running them.

## Known limits

- `plain-prompt` can pass without a working service.
- The Go case looks for text in files. It doesn't run the test.
- `adopt-ask` looks for a question mark or set phrases in the last message. Any question can pass. Read the session log to check what the agent asked and whether it waited.
- An empty audit report can pass. [Audit a real repository](../contributing.md#audit-a-real-repository) to check the findings.
- Read the session log to see whether the agent loaded the skill and proved the checks.
- The adoption check reads package details only for Node.js projects with one `package.json` and one lock file at the root. Check other layouts yourself.
- Compare full package versions yourself, especially when a project forces a particular version. The script compares only leading numbers.
- During adoption and audit cases, stand-ins for commands such as `psql` and `docker` log attempts in `outside.log` and fail. They miss commands called by full path and database connections made by project code.
