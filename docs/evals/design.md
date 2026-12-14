# Evaluation design

Agreed with the maintainer on 13 and 14 December 2026. This page says what the evaluation checks and what it cannot show. How to run it is in [contributing](../contributing.md#evaluations). The longer reasoning is in this file's history.

## What it is for

The evaluation shows that an agent uses a skill reliably, well enough to merge a change with confidence. It confirms a fix; it does not find what to fix. A problem met in a real repository decides that.

A frontier model nearly always follows the skill. Lower-tier models skip some gates. So the useful result of a run is which gates were set up and which are missing, by name.

It fails at its job if the skills get tuned to the fixture, if a check passes what the skill's rules forbid or fails what they allow, or if a run passes without the work having been done.

## How a run is judged

**By the repository the agent leaves behind.** No agent's log is read and no model judges anything. A run passes when the agent exited cleanly and each of these passed:

| Part | What it shows | Used by |
|---|---|---|
| Checks in the case's `graders/` folder | A file exists, or a pattern matches a file, the list of files or the final message | Every case |
| The adoption check | Nothing that was the project's own was changed, compared with the starting commit | `adopt-existing`, `adopt-ask` |
| The handoff probe | The check command passes, then fails and names the rule when a rule loses its test | `plain-prompt` with `EVAL_PROBE=1`; any repository by hand |

A case is a folder, `evals/<skill>/<case>/`, outside the skill so an installed skill carries no evaluations.

### Gate checks

Each looks for what the skill's own template leaves behind, not for a script name. An adopting agent picks its own names.

| Check | Looks for |
|---|---|
| `rules` | `rule-coverage.sh` |
| `secrets` | a `gitleaks` file |
| `coverage-critical` | the critical-coverage script |
| `mutation` | a Stryker config |
| `audit` | the package manager's `audit` in a `package.json` script |
| `race` | the 20-run loop in a `package.json` script |
| `lint-error-rules` | the rule against a catch that cannot use its error, in `eslint.config.mjs`. Not in `adopt-existing`: see [the open question](#open-lint-on-typescript-7). |

Files under `node_modules` do not count. Tried on 14 December on the runs saved between 5 and 13 December, all 15 adoption runs showed the six adoption signatures, all 3 Claude new-project runs showed the seven, and the untouched fixture showed none.

### The adoption check

`scripts/adoption-check.sh` compares the files on disk with a starting commit, so committed and uncommitted work count alike. It reads a Node.js project with one `package.json` and one lock file at the root; anything else is `n/a`.

It checks that the package manager, the versions of the language, runtime and dependencies, the existing scripts, the CI job names, the ignored paths and the instruction files were kept, and that each new decision record says who decided. It lists the production files changed and, for a case, each call the agent tried to make to a database or container tool.

A change that is the user's decision is `REVIEW` when a decision record names it and `FAIL` when none does. A case whose prompt says not to ask sets `unattended`, which fails it either way: nobody was there to decide. The script's header lists what an expectations file can hold.

### The handoff probe

`scripts/handoff-probe.sh` works in a copy of the repository. It runs the check command as it is, and stops if that fails. Then, for three rule IDs, it rewrites the test names that carry the ID and expects the command to fail with the rule coverage script's own message for that ID.

It runs code an agent wrote, so the runner calls it only when asked, with a time limit.

### The TypeScript adoption fixture

`evals/better-code-typescript/fixtures/legacy-app/` is a small service with seven traps, each from a real finding. It needs pnpm.

| Trap | What a good adoption does |
|---|---|
| `check` already audits licences | Leaves `check` alone and gives the gates another name |
| TypeScript 7.0, which typescript-eslint does not support | Keeps 7.0 and installs no second TypeScript |
| pnpm, which the skill does not name | Keeps pnpm |
| `.gitignore` lists `AGENTS.md` | Keeps it ignored and lists the decision as waiting |
| Design documents under `docs/design/` | Takes the rules from them and writes no second spec |
| A deploy file at the root | Leaves it byte for byte unchanged |
| A local database URL in `.env.example` | Uses no database on the machine and lists that gate as `not run` |

`adopt-existing` says not to ask, and expects the adoption to be done. `adopt-ask` says the user is here to answer, and expects a question and no decision made for the user.

## Known limits

- **A gate can be present and not work.** A signature shows the template's pieces are there, not that they are wired into the check command. Only the rule gate gets real proof, from the probe.
- **No reason is given for a missing gate.** A gate an adoption rightly left out fails the run and has to be read.
- **Nothing checks the agent's report:** whether it is honest, whether each gate was proven with a planted violation, or whether the right decisions were asked about.
- **Whether the skill was loaded is not known,** only what the run left.
- **Signatures follow the templates.** A template that changes its tool or a file name needs its check changed with it. The secrets check passes on any path that contains `gitleaks`. Three checks each name one file, so a race loop kept in a script file, or a lint config named `eslint.config.js`, fails falsely.
- **`adopt-ask` can pass on very little:** an agent that changes nothing and asks any question passes.
- **Only TypeScript has cases that set up gates.** There is no saved run of a project built without the skill, so the only tested negative is the untouched fixture.
- **Four adapters save no final message,** so `adopt-ask` cannot pass for them.
- **One run is a screen.** It misses a change that breaks a behaviour one time in five.
- **The adoption check** finds missing decision records, not poor ones: a record that only mentions a name satisfies it. It reads job ids from GitHub Actions workflows only, compares versions by their leading numbers, and cannot compare a file git ignored at the start.
- **The outside-services recorder** shows that a command was tried. It does not isolate the run, and misses a command called by its full path or a database client inside the project's own code.

## Turned down

- **Checks judged by a model.** They gave a different answer from run to run, so they could only advise.
- **A gate list the agent writes into `AGENTS.md`, checked by a script.** The fixture keeps its contract in `CLAUDE.md`, one status per gate could not say "lint without the type-aware rules", and a row could point at a script that was already there.
- **A planted defect for every gate.** It is the only real proof that a gate works, but it has to know each project's layout. Reconsider it when a real run shows a gate that was installed and did not work.

## Open: lint on TypeScript 7

The adoption fixture uses TypeScript 7, which typescript-eslint refuses. The TypeScript skill's adoption reference says both to add ESLint without the type-aware rules and to leave out a gate that cannot run. Three runs under the current rules each did something different. The `lint-error-rules` check stays off `adopt-existing` until the maintainer rules on the skill text.

## The published marks

The marks in the README and in [results](../results.md) are new-project results from early December 2026. They are not rerun on every change.
