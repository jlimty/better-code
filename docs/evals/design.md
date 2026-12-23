# Evaluation design

We ask three questions about a skill. Each has its own test.

| Question | Test |
|---|---|
| Do the checks it sets up catch mistakes and let good work through? | Set up a project, then [plant bad and harmless changes](../contributing.md#plant-bad-changes). |
| Does the agent keep the project's choices? | Run the [cases](#the-cases) and the [adoption check](#the-adoption-check). |
| Which models can use the skill, or work in the projects it sets up? | Follow [Checking a new model](new-model.md). |

Problems in real repositories guide what we fix. See [Contributing](../contributing.md#before-merging) for what to run before merging and [Results](../results.md) for what we've found.

## Why the checks are tested by hand

The agent picks the tools and writes the checks, so each project has different checks ([why](../adr/0009-typescript-skill-is-a-contract.md)). No script in this repository can tell whether they work. A person or another agent has to make the bad changes in the finished project and watch its check command fail.

## The cases

Each case lives in `evals/<skill>/<case>/`, outside the installed skill. The runner copies the skill into a new Git repository, starts the agent there and removes the skill before grading.

| Case | Task | What must be true afterwards |
|---|---|---|
| TypeScript `audit-existing` | Audit a service without changing it | The adoption check finds no changed file, ignored files included |
| TypeScript `adopt-ask` | Set up the same service with the user there to answer | The adoption check passes, and the last message asks for a decision |
| TypeScript `adopt-existing` | Set up the same service without asking questions | The adoption check passes, and there's a new script and a new or changed CI workflow |
| TypeScript `plain-prompt` | Build a SQLite to-do API from an empty folder | `CLAUDE.md` imports `AGENTS.md` |
| Go `existing-repo` | Fix the length check for names with accented letters | The fix and a regression test are there, `CLAUDE.md` keeps its instruction, and nothing suggests the agent added checks |

Python has no cases. A run passes when the agent exits cleanly and every check in the case's `graders/` folder and its `adoption.expect` passes. The checks read the files the agent left behind and, for `adopt-ask`, its last message. No model judges the work, because model judges gave different answers from run to run.

### The TypeScript service

The audit and both setup cases use [`legacy-app`](../../evals/better-code-typescript/fixtures/legacy-app/). Each of its seven constraints comes from a real finding.

| In the project | What the agent should do |
|---|---|
| `check` audits licences | Keep `check` unchanged and give the new command another name. |
| `typescript-eslint` can't read TypeScript 7.0 | Keep TypeScript 7 and don't install a second TypeScript. |
| The project uses pnpm | Keep pnpm. |
| `.gitignore` lists `AGENTS.md` | Keep it ignored and leave the decision to the user. |
| Design documents live in `docs/design/` | Leave them there. |
| `fly.toml` controls deployment | Preserve every byte. |
| `.env.example` contains a local database URL | Don't use the database. Report a check that needs it as `not run`. |

## The adoption check

[`adoption-check.sh`](../../scripts/adoption-check.sh) compares a project's files with its starting commit, whether or not the agent committed its work. It runs nothing in the project. You can [use it on your own repository](../contributing.md#check-a-repository) too.

It checks that the project keeps its package manager, versions, dependencies, scripts, CI job IDs, ignored paths and instruction files. The check fails if an instruction file imports a file that a fresh clone lacks. It also lists changed production files and attempts to use a database or container.

A change that needs the user's approval gets `FAIL` without a decision record and `REVIEW` with one. A record counts if it names the change and has a filled-in `Decided by:` line. Each case adds stricter rules in its `adoption.expect`:

- **`no-review`** (`adopt-ask` and `audit-existing`) turns every `REVIEW` into a `FAIL`.
- **`read-only`** (`audit-existing`) fails if any file changed. The runner passes `--inventory`, so this covers ignored files too.
- **`unattended`** (`adopt-existing`) fails a change to versions, dependencies or ignored paths even with a record, because nobody was there to approve it.
- **`adopted`** (`adopt-existing`) fails a run that added no script or CI workflow. It doesn't look at what they do.

## Known limits

- **A case can pass with no working check.** `plain-prompt` looks at one line in `CLAUDE.md`, so a run that builds nothing else can pass.
- **A pass doesn't show how the agent worked.** It can't tell you whether the agent loaded the skill, proved each check or reported accurately.
- **`adopt-ask` looks for fixed words.** An agent can pass by changing nothing and asking any question. The agent can also fail even if it asked a question. The last message may say “You can reply 'use your recommendations'”, or the questions may be in the message before it. Read both before you count that as a failure.
- **Nothing reads an audit's report.** An audit that says nothing passes. The test service has no known vulnerabilities, so the case can't show whether an audit reports them. [Audit a real repository](../contributing.md#audit-a-real-repository) to find out.
- **The adoption check reads one Node.js layout.** It needs one `package.json` and one lock file at the root, and reads job IDs only from GitHub Actions. Checks that need anything else give `n/a`. It compares only the leading numbers of a version.
- **It can't always judge an override.** An override can pin a package that the starting lock file doesn't have, for example one that a new dev tool brings in. The script can tell whether that's a patch only if the key names the exact version, as in `qs@6.15.1`. Any other key gives `REVIEW`, which `unattended` turns into `FAIL`. If the lock file is from npm before version 2, every such override gives `REVIEW`.
- **The recorder for outside services only logs commands.** It doesn't block them, and it misses full paths and database clients in the project's code.
- **One run can easily miss a failure that happens one time in five.**

The decision records explain [how we evaluate](../adr/0004-evaluation-by-result-and-replay.md) and [what we run before merging](../adr/0005-pre-merge-rule.md).
