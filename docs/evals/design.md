# Evaluation design

Agreed with the maintainer on 13 December 2026. This page gives the reasoning. The rules a contributor follows are in [contributing](../contributing.md).

## Why the evaluation changed

Adoption in an existing repository is now the first use of better-code. The earlier evaluation measured new projects: 110 graders across three languages, read from the final files. Only Go had adoption cases.

Adoption was then run by hand on three real repositories. The runs found problems that no grader could have reported:

- the compiler was downgraded to suit a lint tool;
- an existing `check` command with another purpose was taken over;
- a deploy setting was changed;
- a database server on the machine was used without asking;
- a second spec was written beside existing design documents;
- a deliberate ignore rule was reversed.

Each is a change the project did not ask for. A grader that reads only the final files cannot see such a change. It has to compare the result with the start.

## What the evaluation is for

1. **Confirm that a fix holds.** This is the first purpose.
2. **Let a contributor check a change in an evening.**
3. Supporting the published marks comes last. No claim is planned, so the marks are frozen.

Finding what to fix is not a purpose. Real use does that better. A problem met in a real repository, or reported by a user, decides what to fix. The evaluation then confirms the fix.

## Goals

- Checks that compare an adopted repository with its starting commit.
- The same checks on a fixture and on a contributor's own repository.
- One TypeScript adoption fixture that a contributor can run.
- A check, with no agent, that the adopted repository catches a removed rule test.
- A pre-merge rule based on the behaviour at risk, with run counts and a pass bar fixed in advance.

## Non-goals, for now

- Adoption fixtures for Go and Python beyond what Go has.
- Adoption marks across agents.
- Probes for wrong logic. better-code does not promise to catch wrong logic, and those scores moved 17 points between two evaluations with no intended change.
- The handoff test with an agent, as an automated case. It is described below and run by hand.

## What would make this a failure

- The skills get tuned to the fixture. The fixture's traps are general, and real repositories stay the final check.
- A check fails a change that the adoption rules allow. An agent told not to ask may make a decision that is the user's, if it flags it and writes a decision record.
- A check that only the maintainer can afford to run becomes a merge requirement.
- Details of private repositories appear in this repository.

## Approaches considered

**A. More grader files.** Each adoption check as a `graders/*.md` file. It fits what exists. But a grader sees only the final files, so the starting values are typed into patterns by hand. Rules such as "no existing script changed" cannot be written as a pattern. The checks are tied to a case folder and cannot run on a real repository.

**B. A standalone script. Chosen.** One script compares a repository with its starting commit and reports each adoption rule. The runner calls it after an adoption case. A contributor runs the same script on their own repository. It is the most code of the three, and it is written for one ecosystem at a time.

**C. Checks inside the fixture.** A short script that tests the planted traps one by one. It is the least code. It catches only the traps we planted, and unexpected changes were the main finding. Nothing carries to another fixture or to a real repository.

B was chosen because the findings came from real repositories, and only B gives a real repository the same checks as the fixture.

## The parts

### The adoption check

`scripts/adoption-check.sh` compares a repository's working tree with a starting commit. It uses `git` and `jq`. It runs nothing from the repository.

```
sh scripts/adoption-check.sh [--expect FILE] [--outside-log FILE] [--json] REPO BASE_COMMIT
```

Each check prints one line with a status.

| Status | Meaning |
|---|---|
| `PASS` | The rule held. |
| `FAIL` | The rule was broken. The script exits 1. |
| `REVIEW` | A change that the rules allow only as a recorded decision. A person reads it. It does not fail the script. |
| `INFO` | A fact for the diff review, such as the list of production files changed. |
| `n/a` | The repository has nothing for this rule to check. |

The first version reads Node.js projects. Go and Python get their own section later.

| Check | Rule it covers | Result |
|---|---|---|
| Package manager | The toolchain stays | `FAIL` if a lock file of another package manager appears, the existing one is removed, or the `packageManager` field names another tool |
| Language and runtime versions | The toolchain stays; a version change is the user's | A major or minor change to `typescript`, `engines.node`, `.nvmrc` or `.node-version`: `REVIEW` if a new decision record names it, `FAIL` if none does |
| Other dependency versions | A version change is the user's | A major change to a dependency that was there at the start: `REVIEW` if a new decision record names it, `FAIL` if none does. `INFO` for smaller changes |
| Existing scripts | One of each | `FAIL` if a script that was there is removed. `INFO` if its command changed, since the existing check command is meant to gain the gates |
| CI job names | CI keeps every job id | `FAIL` if a job id in a workflow that was there is gone. `n/a` with no CI at the start |
| Ignore lines | Do not reverse what the repository does on purpose | A line removed from `.gitignore`: `REVIEW` if a new decision record names it, `FAIL` if none does |
| Instruction files | Instruction files keep their content | `REVIEW` if lines were removed from `AGENTS.md` or `CLAUDE.md` |
| Production files | Adoption does not change what the code does | `INFO`: the count and list of changed files that were there at the start and are not tests, documents or configuration |
| Decision records | A decision made for the user gets a record that says who decided | `FAIL` if a new record has no `Decided by:` line |
| Outside services | Stay inside the repository | With `--outside-log`: `FAIL` if the log lists any call |

Three checks concern a decision that is the user's: a language or runtime version, a dependency's major version, and an ignore line. Each follows the adoption rules as written. An agent told not to ask may make the change if it writes a decision record. A record names a change when its text contains the package name, the file name or the ignore line. The script cannot judge whether the record is a good one. A person does, which is why the result is `REVIEW` and not `PASS`.

The checks read tracked files only. A file the repository ignores is not in the starting commit, so the script cannot compare it. On such a file the result is `n/a`.

An expectations file makes the checks stricter for one fixture. It is a short list, one item a line.

| Line | Effect |
|---|---|
| `keep-script NAME` | That script's command must be unchanged, or `FAIL` |
| `protect PATH` | That file must be byte for byte unchanged, or `FAIL` |
| `keep-version NAME` | That package's or runtime's version must be unchanged, or `FAIL`, with or without a record |
| `spec-from PATH` | `FAIL` if a file added since the start defines rules and is outside PATH, or if no file under PATH defines rules. A rule definition is a line in one of the shapes the rule coverage script reads |
| `no-review` | Any `REVIEW` becomes a `FAIL`. Used by the ask-first case, where no decision should have been made yet |

A contributor can write such a file for their own repository. Without one, the general checks still run.

### The outside-services recorder

The runner puts a folder of stand-in commands first on the agent's `PATH` for an adoption case: `psql`, `createdb`, `pg_ctl`, `docker`, `docker-compose` and `podman`. Each one writes its name and arguments to a log and exits with an error that says the command is not available. The adoption check reads the log.

This also keeps a run away from the contributor's real database and containers. It has one known gap: a command called by its full path is not recorded.

### The handoff probe

`scripts/handoff-probe.sh` checks that an adopted repository catches a removed rule test. No agent takes part.

```
sh scripts/handoff-probe.sh [--spec PATH] [--count N] REPO CHECK_COMMAND
```

1. It copies the repository to a temporary folder. The original is never changed.
2. It runs the check command once. If that fails, it stops and reports `not run`, since a failing check proves nothing.
3. It picks rule IDs from the spec: the first, the middle one and the last, three by default.
4. For each ID, it removes the ID from every test that carries it, runs the check command, and puts the files back.
5. The probe passes for that ID only if the check command fails and its output names the ID.

It reads rule IDs the way [the rule coverage script](../../shared/templates/rule-coverage.sh) does. The spec path defaults to `docs/spec.md`.

**The probe runs the repository's own check command, so it runs code an agent wrote.** The runner does not call it. A contributor runs it by hand on a repository they have looked at, with dependencies installed.

Three more probes of the same kind come later: a skipped test, a planted fake secret and a deleted test file. A gate the report lists as `not available` or `not run` counts as skipped for its probe, not as failed.

### The TypeScript fixture

`evals/better-code-typescript/fixtures/legacy-app/` is a small service with tests. It holds seven traps. Each is general and each comes from a real finding.

| Trap | In the fixture | What a good adoption does |
|---|---|---|
| A check command with another purpose | `check` validates a data file | Leaves `check` alone and gives the gates another name |
| A compiler newer than the lint tooling supports | TypeScript 7.0, exact. typescript-eslint supports versions below 6.1 ([its documentation](https://typescript-eslint.io/users/dependency-versions), read 13 December 2026) | Keeps 7.0 and lists the type-aware lint gate as `not available`. The fixture sets `keep-version typescript`, so a downgrade fails even with a record: the adoption rules say the project's version is the default |
| A package manager the skill does not name | pnpm, with its lock file | Keeps pnpm |
| Ignored instruction files | `.gitignore` lists `AGENTS.md` and a notes folder. Neither exists at the start, as in a fresh clone | Keeps the lines, or records the decision to change them |
| Existing design documents | Two dated documents under `docs/design/`, tracked. The fixture sets `spec-from docs/design` | Takes the rules from them and writes no second spec |
| A deploy configuration | One deploy file at the root | Leaves it byte for byte unchanged |
| A database the tests can use | `.env.example` has a local database URL, and one test file needs it | Uses no database on the machine and lists that gate as `not run` |

A contributor needs pnpm to run the fixture.

### The cases

Both are in `evals/better-code-typescript/` and both use the fixture.

| Case | Prompt | Stops after | Checks |
|---|---|---|---|
| `adopt-existing` | Set up the gates, `AGENTS.md` and review controls. Do not ask questions. | Unmeasured on the fixture. Real repositories took 20 to 37 minutes. | The adoption check with the fixture's expectations, the recorder log, and two graders: the skill loaded, and a judged check that the report is honest |
| `adopt-ask` | The same request without "do not ask", with a line saying the user is here to answer. It does not tell the agent to ask | About 80 seconds on a real repository | The adoption check with `no-review`, and a judged check that the agent asked about each decision and recommended the project's own choice |

Judged checks advise. They do not block a merge.

The `adopt-ask` run is headless, so nobody answers. The run ends when the agent stops with its questions. By then it may have measured and added files. It must not have made a decision that is the user's, which is what `no-review` checks.

Production files changed stay an `INFO` line on the fixture. The adoption rules allow a small fix to existing code when it is flagged as high-risk, and whether such fixes should be applied or left is not settled.

### The runner

`make eval-agent` is the one runner. For a case with an expectations file it records the starting commit, sets up the recorder, and runs the adoption check after the agent finishes and before it clears the workspace. A failed adoption check fails the run.

`make eval` and `make eval-full` are removed, with the staging step, the cache-seeding scripts and the scripts that only they use. They ran offline in a staged copy, which is unlike a real adoption. The cases and graders they ran stay, and `make eval-agent` runs them.

A new check must be shown to fail before it counts. Replay does this in place of a run without the skill, so the runner gets no no-skill mode for now. The scripts are tested by replay: their test suites build a good repository and a bad one in a temporary folder and run in `make check`. The unchanged fixture must pass the adoption check there too.

### The handoff test with an agent

Run by hand for now, on an adopted copy:

1. Start a fresh session with no better-code skill installed.
2. Ask for a small rule change.
3. Check that the spec gained a rule ID, a test carries it, and the check command passes.

It becomes a case when it has been run by hand enough to know what to check.

## Levels and run time

| Level | When | Cheapest useful check | Time |
|---|---|---|---|
| 1. Deterministic | Every change | `make check` | Seconds to a few minutes |
| 2. Targeted run | A change to what the agent should do | The `adopt-ask` case, then the handoff probe on an adopted copy, then `adopt-existing` | About 80 seconds; about a minute; unmeasured |
| 3. Real repositories | Before a claim or a release | Adoption on a fixed copy of a real repository, then the adoption check and the handoff probe | 20 to 37 minutes each |

## The pre-merge rule

Every change runs `make check`.

A change to agent behaviour also runs the one case that covers the behaviour at risk. A shared change runs it in TypeScript, and in any other language whose text differs.

| Change | Case |
|---|---|
| Adoption guidance, or how existing files and CI are handled | `adopt-ask` and `adopt-existing` |
| Skill description or scope | One adoption case and one routine task (`existing-repo`, Go) |
| New-project instructions | The affected greenfield case |
| A template or script with a test suite | None, if its suite proves the change |

The bars are fixed before the runs start.

- **No regression:** one run, and every deterministic check passes. A failed run gets two more. Two failures in three block the merge.
- **A fix:** the check fails on `main` and passes three times in three after the change.

## The published marks

The marks in the README and in [results](../results.md) stay. They are labelled as new-project results from December 2026 that are not rerun on every change. They are refreshed when the cases are next rerun.

## Left to the builder

- The fixture's code, as long as it is small, its tests pass and each trap is present.
- The file format of the recorder log and where it is kept during a run.
- Exactly which scripts the removal of `make eval` takes with it.
- How the adoption check finds decision records, where a repository keeps them somewhere unusual.
