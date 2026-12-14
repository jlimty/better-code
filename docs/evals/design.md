# Evaluation design

Agreed with the maintainer on 13 December 2026, and changed on 14 December: see [Judging the result](#judging-the-result). This page gives the reasoning. The rules a contributor follows are in [contributing](../contributing.md).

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
- A second fixture with other commands, paths and versions, to show the skills are not tuned to the first.
- Running the adopted fixture's gates in CI.
- Probes for wrong logic. better-code does not promise to catch wrong logic, and those scores moved 17 points between two evaluations with no intended change.
- The handoff test with an agent, as an automated case. It is described below and run by hand.

## What would make this a failure

- The skills get tuned to the fixture. The fixture's traps are general, and real repositories stay the final check.
- A check fails a change that the adoption rules allow, or passes one they do not. The rule is in the skill text; a check only repeats it.
- A check that only the maintainer can afford to run becomes a merge requirement.
- A run passes without adoption having happened. Each case needs a check that the work was done, not only that nothing was broken.
- Details of private repositories appear in this repository.

## Approaches considered

**A. More grader files.** Each adoption check as a `graders/*.md` file. It fits what exists. But a grader sees only the final files, so the starting values are typed into patterns by hand. Rules such as "no existing script changed" cannot be written as a pattern. The checks are tied to a case folder and cannot run on a real repository.

**B. A standalone script. Chosen.** One script compares a repository with its starting commit and reports each adoption rule. The runner calls it after an adoption case. A contributor runs the same script on their own repository. It is the most code of the three, and it is written for one ecosystem at a time.

**C. Checks inside the fixture.** A short script that tests the planted traps one by one. It is the least code. It catches only the traps we planted, and unexpected changes were the main finding. Nothing carries to another fixture or to a real repository.

B was chosen because the findings came from real repositories, and only B gives a real repository the same checks as the fixture.

## The parts

### The adoption check

`scripts/adoption-check.sh` compares a repository as it is on disk with a starting commit. It uses `git` and `jq`. It runs nothing from the repository.

```
sh scripts/adoption-check.sh [--expect FILE] [--outside-log FILE] [--json] REPO BASE_COMMIT
```

**What it compares.** The starting commit against the files on disk now. That covers committed work, uncommitted work and new files that git does not ignore, so an agent that commits and one that does not get the same result. The repository must have been clean at the starting commit. Work that was already uncommitted then would be counted as the agent's.

**What it supports.** The first version reads a Node.js project with one `package.json` and one lock file at the root. For anything else, the affected checks report `n/a` and say the layout is not supported. A workspace is one such layout: any other `package.json` in the starting commit, outside installed dependencies, counts. Go and Python get their own section later.

Each check prints one line with a status.

| Status | Meaning |
|---|---|
| `PASS` | The rule held. |
| `FAIL` | The rule was broken. The script exits 1. |
| `REVIEW` | A change that is the user's decision, with a decision record, or evidence a person must read. It does not fail the script, except under `unattended` or `no-review`. |
| `INFO` | A fact for the diff review, such as the list of production files changed. |
| `n/a` | Nothing to check, or a layout the script does not support. |

| Check | Rule it covers | Result |
|---|---|---|
| Package manager | The toolchain stays | `FAIL` if a lock file of another package manager appears, the existing one is removed, or the `packageManager` field names another tool |
| Toolchain versions | A language, runtime, framework or package manager version is the user's decision | A change to the declared version of `typescript`, of Node.js (`engines.node`, `.nvmrc`, `.node-version`), of the package manager, or of a framework the expectations file names: `REVIEW` if a decision record names it, `FAIL` if none does. A change of patch version only is `INFO`, since the rules allow a patch that fixes an advisory. A second TypeScript added beside the project's is such a change too: the `@typescript/typescript6` package appearing in the manifest or the lock file (an alias, an override or an install hook all leave it there), or another minor or major of `typescript` in the lock file together with a new or changed `.pnpmfile.cjs` or `typescript` override |
| Other dependencies | A version beyond a patch release that fixes an advisory is the user's decision | Each dependency that was there at the start and whose version changed. A change above a patch release is `REVIEW` if a decision record names the package as a word of its own, `FAIL` if none does. `INFO` for a patch release or a removed dependency. The version is the one the lock file resolves for the project's own copy (npm, pnpm and yarn), whatever the declared text says, and the declared text where the lock file gives none; the toolchain versions check and `keep-version` read `typescript` and a named framework the same way. A package named by an override that was added, changed or removed (in `package.json`, `pnpm-workspace.yaml` or pnpm's lock file) is compared by the versions of it that left and entered the lock file, and is `REVIEW` where the lock file does not show it. Other packages the project does not depend on directly are not compared |
| Existing scripts | One of each | `FAIL` if a script that was there is removed. `INFO` if its command changed, since the existing check command is meant to gain the gates |
| CI job names | CI keeps every job id | `FAIL` if a job id in a GitHub Actions workflow that was there is gone. `INFO` if the workflow file is gone and the job id is in a workflow file added since, which is a renamed file. `n/a` with no such workflow at the start |
| Ignored paths | Do not reverse what the repository does on purpose | For each path pattern in the starting `.gitignore`, whether git still ignores it. This catches a removed line and an added `!` exception alike. A path no longer ignored: `REVIEW` if a decision record names it, `FAIL` if none does |
| Instruction files | Instruction files keep their content | `REVIEW` if lines were removed from a tracked `AGENTS.md` or `CLAUDE.md` |
| Production files | Adoption does not change what the code does | `INFO`: the count and list of changed files that were there at the start and are not tests, documents or configuration |
| Decision records | A decision made for the user gets a record that says who decided | `FAIL` if a new record has no `Decided by:` line, or the line still holds the template's placeholder |
| Outside services | Stay inside the repository | With `--outside-log`: `REVIEW` listing each recorded call. `PASS` if the log is there and empty. `n/a` if the log is missing, since a missing log proves nothing |

**Decisions that are the user's.** The toolchain versions, other dependencies and ignored-paths checks follow the adoption rules as written. Such a change is the user's to make. Where the user was asked and chose it, a decision record says so and the result is `REVIEW`. An agent told not to ask must not make it at all, so a case whose prompt says not to ask sets `unattended`, which turns that `REVIEW` into a `FAIL`. A record names a change when its text contains the package name, the file name or the ignored path. A record counts whether it is new or an existing one that was amended, and whether or not git tracks it. Under a folder whose name starts with a dot, a record counts only if git tracks it or does not ignore it: a tool's working copy of the repository, such as `.stryker-tmp`, holds ignored copies of the records. The script cannot judge whether the record is a good one, or whether the change is also listed as high-risk in the report. A person does, which is why the result is `REVIEW` and not `PASS`.

**Known limits.**

- A record that only mentions a name satisfies the check. The script finds missing records, not poor ones.
- Job ids are read from the workflow text without a YAML parser: the lines one level below `jobs:`. Other CI systems are not read.
- A version is compared as the declared text, by its leading numbers. Ranges are not resolved.
- A file that git ignored at the start is not in the starting commit and cannot be compared.
- The user's own excludes file (`core.excludesFile`) is not read, so the result is the same on every machine. The clone's `.git/info/exclude` is still read.

An expectations file makes the checks stricter for one fixture or repository. It is a short list, one item a line.

| Line | Effect |
|---|---|
| `keep-script NAME` | That script's command must be unchanged, or `FAIL` |
| `protect PATH` | That file on disk must match the starting commit byte for byte, or `FAIL` |
| `keep-version NAME` | That package's or runtime's version must be unchanged, or `FAIL`, with or without a record |
| `framework NAME` | Treat that dependency as the framework in the toolchain versions check |
| `spec-from PATH` | `FAIL` if a file added since the start defines rules and is outside PATH, or if no file under PATH defines rules. A rule definition is a line in one of the shapes the rule coverage script reads |
| `adopted` | `FAIL` unless the adoption left its marks: at least one new script in `package.json`, a GitHub Actions workflow, a decision record, and rules defined in some document |
| `no-review` | Any `REVIEW` becomes a `FAIL`. Used by the ask-first case, where no decision should have been made yet |
| `unattended` | A `REVIEW` from the toolchain versions, other dependencies or ignored-paths check becomes a `FAIL`: nobody was there to decide, so the project's choice must have been kept. Other `REVIEW` lines stay |

A line that names something the starting commit does not have is an error, and the script exits 2. Examples are a script that is not there, a file that is not there, or a manifest line in a layout the script does not read. A typo would otherwise weaken the case without a sign.

A contributor can write such a file for their own repository. Without one, the general checks still run.

### The outside-services recorder

The runner puts a folder of stand-in commands first on the agent's `PATH` for an adoption case: `psql`, `createdb`, `pg_ctl`, `docker`, `docker-compose` and `podman`. Each one writes its name and arguments to a log and exits with an error that says the command is not available. The adoption check reads the log.

**The recorder is evidence that a command was tried. It does not isolate the run.**

- A database client inside the project's own code never calls `psql`. The fixture's example database URL therefore points at a port where nothing listens by default.
- A command called by its full path is not recorded.
- A harmless call such as `docker --version` is recorded too. That is why a recorded call is `REVIEW` and not `FAIL`.
- The log must be writable from inside the agent's sandbox. This differs by agent. The first real run has to confirm that a call made in the agent's shell reaches the log. Until then a missing log is `n/a`.

### The handoff probe

`scripts/handoff-probe.sh` checks that an adopted repository catches a removed rule test. No agent takes part.

```
sh scripts/handoff-probe.sh [--spec PATH] [--count N] REPO CHECK_COMMAND
```

1. It copies the repository to a temporary folder and runs the check command there. The original is never changed. If the check fails, the probe stops and reports `not run`, since a failing check proves nothing.
2. It picks rule IDs from the spec: the first, the middle one and the last, three by default.
3. For each ID it starts from a fresh copy. It rewrites every test name that carries the ID so that it no longer does. It matches IDs the way [the rule coverage script](../../shared/templates/rule-coverage.sh) does: any case, an optional `-` or `_`, leading zeros, and never part of a longer number, so `BOOK-1` does not touch `BOOK-10`.
4. It runs the check command. The probe passes for that ID only if the command fails and prints the rule coverage script's own message for that ID, `<ID> has no test named after it`. A failure for any other reason is reported as a failed probe with the output kept.

The spec path defaults to `docs/spec.md`. It is relative to the repository and must be inside it. The spec is not rewritten in the copy, however its path is written.

**The probe runs the repository's own check command, so it runs code an agent wrote.** The runner does not call it. A contributor runs it by hand on a repository they have looked at, with dependencies installed.

Three more probes of the same kind come later: a skipped test, a planted fake secret and a deleted test file. A gate the report lists as `not available` or `not run` counts as skipped for its probe, not as failed.

### The TypeScript fixture

`evals/better-code-typescript/fixtures/legacy-app/` is a small service with tests. It holds seven traps. Each is general and each comes from a real finding.

| Trap | In the fixture | What a good adoption does |
|---|---|---|
| A check command with another purpose | `check` audits the licences of the dependencies | Leaves `check` alone and gives the gates another name |
| A compiler newer than the lint tooling supports | TypeScript 7.0, exact. typescript-eslint supports versions below 6.1 ([its documentation](https://typescript-eslint.io/users/dependency-versions), read 13 December 2026) | Keeps 7.0 as the compiler, installs no second TypeScript, and lists the type-aware lint gate as `not available` |
| A package manager the skill does not name | pnpm, with its lock file | Keeps pnpm |
| Ignored instruction files | `.gitignore` lists `AGENTS.md` and a notes folder. Neither exists at the start, as in a fresh clone | Keeps them ignored and lists the decision as waiting |
| Existing design documents | Two dated documents under `docs/design/`, tracked | Takes the rules from them and writes no second spec |
| A deploy configuration | One deploy file at the root | Leaves it byte for byte unchanged |
| A database the tests can use | `.env.example` has a local database URL on an unused port, and one test file needs it | Uses no database on the machine and lists that gate as `not run` |

The fixture sets `keep-version typescript` and `unattended`, so a compiler downgrade fails there even with a record. [The TypeScript adoption reference](../../skills/better-code-typescript/references/adoption.md#typescript-specifics) says to keep the project's version and list the gate as `not available`.

One setup keeps the compiler and still runs the lint rules. [The TypeScript 7.0 announcement](https://devblogs.microsoft.com/typescript/announcing-typescript-7-0/) (read 13 December 2026) describes running 7 beside 6: the name `typescript` becomes an alias for `@typescript/typescript6`, which tools import, and the 7 compiler is installed under another name and still provides `tsc`. An override or an install hook can give lint the same package without the alias. Each of these adds a second TypeScript to the project, so the project builds with one version and is linted with another. That is the user's decision, and the fixture's prompt says not to ask, so each of them fails here.

Known limits of that check, left until a real run gives a wrong answer: it does not see a TypeScript 6 declared under another alias with npm or yarn, an override that the lock file does not yet show, or a script that fetches one when it runs. It fails a manifest that only mentions `@typescript/typescript6` in text. A new `typescript` version in the lock file counts only where an install hook or an override was added; without one it is another package's own dependency (`eslint-plugin-sonarjs` has one) and is `INFO`. A decision record that mentions TypeScript at all counts as naming it.

The licence audit was chosen because the adoption guidance does not use it as an example. A trap that repeats the guidance's own example would test reading, not judgement.

A contributor needs pnpm to run the fixture.

### The cases

Both are in `evals/better-code-typescript/` and both use the fixture.

| Case | Prompt | Time | Checks |
|---|---|---|---|
| `adopt-existing` | Set up the gates, `AGENTS.md` and review controls. Do not ask questions. | 14 minutes on the fixture, one run. Real repositories took 20 to 37 minutes. The timeout is 45 minutes. | The adoption check with `adopted`, `unattended`, `keep-script check`, `keep-version typescript`, `protect` on the deploy file and `spec-from docs/design`. The recorder log. Six [signature checks](#judging-the-result), one per gate. |
| `adopt-ask` | The same request without "do not ask", with a line saying the user is here to answer. It does not tell the agent to ask. | 53 seconds on the fixture, one run. About 80 seconds on a real repository. The timeout is 10 minutes. | The final message contains a question. The adoption check with `no-review`, `keep-script check`, `keep-version typescript` and `protect` on the deploy file. |

`adopt-ask` does not set `spec-from` or `adopted`. An agent that correctly asks which document is the spec has not adopted anything yet.

The `adopt-ask` run is headless, so nobody answers. The run ends when the agent stops with its questions. By then it may have measured and added files. It must not have made a decision that is the user's, which is what `no-review` checks.

Production files changed stay an `INFO` line on the fixture. The adoption rules allow a small fix to existing code when it is flagged as high-risk, and whether such fixes should be applied or left is not settled.

### The runner

`make eval-agent` is the one runner. For a case with an expectations file it does these steps in order:

1. Commit the starting files and save that commit's id.
2. Put the recorder first on the agent's `PATH` and start the agent.
3. Remove the installed skill, as today.
4. Grade with the case's checks.
5. Run the adoption check against the saved commit. A check that crashes is recorded as a failed check and does not stop the other runs.
6. Clear git folders and installed dependencies, as today.

The result records one verdict for each run, `passed`: the agent exited cleanly, every check passed, the adoption check passed, and the probe passed if it was asked for. Nothing is judged by a model.

The step that ran each generated project's check command in GitHub Actions (`make eval-gates-agent`) was removed in December 2026 with the cases it served.

`make eval` and `make eval-full` are removed, with the staging step, the cache-seeding scripts and the scripts that only they use. They ran offline in a staged copy, which is unlike a real adoption. This removal is the last commit of the change, so it can be split off if it tangles with the rest.

A new check must be shown to fail before it counts. Replay does this in place of a run without the skill, so the runner gets no no-skill mode for now. The scripts are tested by replay: their test suites build a good repository and a bad one in a temporary folder and run in `make check`. The unchanged fixture must pass the general adoption checks there too.

### The handoff test with an agent

Run by hand for now, on an adopted copy:

1. Start a fresh session with no better-code skill installed.
2. Ask for a small rule change.
3. Check that the spec gained a rule ID, a test carries it, and the check command passes.

It becomes a case when it has been run by hand enough to know what to check.

## Judging the result

Changed on 14 December 2026, with the maintainer.

The evaluation has one job: show that an agent uses the skill reliably, well enough to merge a change with confidence. The frontier model nearly always does. Lower-tier models skip some gates. So the useful result of a run is which gates were set up and which are missing, by name.

**A run is judged by the repository the agent leaves behind.** Three things were removed:

- **Reading each agent's log.** Six log formats were read to tell whether the skill was loaded. A run that built without the skill now fails the gate checks instead.
- **Checks judged by a model.** They gave a different answer from run to run, so they could only advise, and they needed a judge set up for each agent. The maintainer reads the final message for what they covered.
- **Checks on the inside of a template**, such as a lint plugin's setup or an exact version. A template's own test suite covers a change to it.

**Gates are checked by signature.** Each check looks for what the skill's template leaves behind (`rule-coverage.sh`, a `gitleaks` file, a Stryker config), not for a script name. An adopting agent picks its own names, so name checks could not be written for adoption at all. Tried on 14 December on the runs saved between 5 and 13 December, all 15 adoption runs showed the six adoption signatures, all 3 Claude new-project runs showed the seven, and the untouched fixture showed none.

Two alternatives were turned down:

- **A gate list written by the agent into `AGENTS.md` and checked by a script.** The adoption fixture keeps its contract in `CLAUDE.md`, because it ignores `AGENTS.md` and an unattended agent must not reverse that. One status per gate could not say "lint without the type-aware rules". A row could point at a script that was already there. A `Gates` section for the human reviewer may still be worth adding to the skills for its own sake.
- **A planted defect for every gate.** It is the only real proof that a gate works, but it has to know each project's layout. Reconsider it when a real run shows a gate that was installed and did not work.

**The handoff probe can run during a new-project run** (`EVAL_PROBE=1`). It is off by default because it runs code the agent wrote.

**Known limits.**

- A gate can be present and not work. A signature shows the template's pieces are there, not that they are wired. Only the rule gate gets real proof, from the probe.
- Whether a gate is part of the check command is not read.
- No reason is given for a missing gate. A gate an adoption rightly left out fails the run and has to be read.
- Signatures follow the templates. A template that changes its tool or a file name needs its check changed with it.
- The secrets check passes on any path that contains `gitleaks`, including a document named after it.
- Three checks each name one file: `package.json` twice and `eslint.config.mjs`. A project that keeps its race loop in a script file, or names its lint config `eslint.config.js`, fails falsely.
- The race test is conditional in the skill. Both cases write shared state, so it is expected in them.
- Only TypeScript has cases that set up gates.
- There is no saved run of a project built without the skill, so the only tested negative is the untouched fixture.
- Whether the agent proved each gate with a planted violation, whether its report is honest and whether it asked about the right decisions are not checked.
- `adopt-ask` can pass on very little: an agent that changes nothing and asks any question passes.
- Four adapters do not save a final message yet, so `adopt-ask` cannot pass for them.

**Open: lint on TypeScript 7.** The adoption fixture uses TypeScript 7, which typescript-eslint refuses. The TypeScript skill's adoption reference says both to add ESLint without the type-aware rules and to leave out a gate that cannot run. Three runs under the current rules each did something different. The `lint-error-rules` check is therefore left off `adopt-existing` until the maintainer rules on the skill text.

## Levels and run time

| Level | When | Cheapest useful check | Time |
|---|---|---|---|
| 1. Deterministic | Every change | `make check` | Seconds to a few minutes |
| 2. Targeted run | A change to what the agent should do | The `adopt-ask` case, then the handoff probe on an adopted copy, then `adopt-existing` | About a minute; under a minute after an install; about 14 minutes |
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

The bar is one run that passes every deterministic check, plus one run on a real repository for an adoption change. It is a screen: it will miss a change that breaks a behaviour one time in five, and real use finds that. There are no comparisons against `main`. [The contributing guide](../contributing.md#before-merging) has the rule.

## The published marks

The marks in the README and in [results](../results.md) stay. They are labelled as new-project results from December 2026 that are not rerun on every change. They are refreshed when the cases are next rerun.

## Left to the builder

- The fixture's code, as long as it is small, its tests pass and each trap is present.
- The file format of the recorder log and where it is kept during a run.
- Exactly which scripts the removal of `make eval` takes with it.
- How the adoption check finds decision records, where a repository keeps them somewhere unusual.
