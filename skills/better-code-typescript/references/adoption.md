# Adopting better-code-typescript in an existing repository

<!-- shared:adoption -->
<!-- generated from shared/blocks/adoption.md: edit it there, then run scripts/sync-shared.sh -->
The contract is the same as in a new repository. What changes is where each gate starts: a gate that fails on the day it is added gets switched off, so each one starts from what the repository is today and only tightens from there.

**Adoption adds controls. It does not change what the existing code does.** Where a gate forces a change to existing code (an ignored error now handled), list that change under `High-risk:`.

### Before you change anything

1. Run the existing check command as it is and keep the result. A failure that was there before you started goes in your final message. Do not skip, weaken or delete a check to get a clean run.
2. Measure what each gate would find today: secrets in history and in the working tree, findings from each lint addition, total coverage and the coverage of each package or module you would name critical.
3. Find what the repository already has for each contract item (a check command, CI, instruction files, a spec or requirements document, decision records), so you add to those instead of placing a second one beside them.

### Keep what is there

- **One of each.** The existing check command stays the entry point and gains the gates. Where a command with that name already does something else (it validates data, say, or needs output that is not committed), leave it as it is: give the gates another name, such as `gates`, use that name in CI, and name it in AGENTS.md as the command to run before saying a change is done. An existing spec or requirements document gains the rule IDs, and the `rules` gate reads that file. Where the rules live in several documents (dated design notes, say), each current one gains its IDs in place, and the gate names each of those files, not their folder, so a note that is no longer current can be left off. List the files in `AGENTS.md`, and say there that a new note goes on the gate's list. Decision records go where the repository already keeps them, in its format.
- **CI stays in the system the repository uses.** Apply the same rules there (one job per gate, required against report-only, deploy after every required check); do not add a GitHub Actions workflow beside another CI system. Keep the id of every existing job: a branch ruleset may require it by name, and a renamed job drops out of the required checks without any error.
- **Instruction files keep their content.** Add the sections they lack. Where an existing rule contradicts one of these, the existing rule stays and you report the conflict.
- **Stricter stays.** Where the repository already does what a contract item asks in another way that is as strict, keep its way. Where its version is weaker (an unpinned tool, one coverage figure with no critical bar), bring it up to the contract and say what changed.
- **The toolchain stays.** The package manager and the language, runtime and framework versions are the project's. Where this skill names one (a package manager, a pinned language version), that is its choice for a new repository, not a requirement here: use the project's and adapt the commands. A gate the project's versions cannot run is left out. List it under `Gates:` as `not available`, with what would make it available and what goes unchecked without it. Do not install a second copy of a language, compiler or runtime beside the project's so that the gate can run: that is a version decision, below.
- **Stay inside the repository.** Do not use a database server, a container runtime or any other service on the machine unless the user has said you may. A gate that needs one is built to run in CI and listed as `not run` here.

### Decisions that are the user's

Some changes are not yours to make silently:

- a language, runtime, framework or package manager version, beyond a patch release that fixes an advisory, and a second version of one installed beside the project's;
- any other dependency's version, beyond a patch release that fixes an advisory;
- reversing something the repository does on purpose (a path it ignores, a rule its instruction files state);
- which documents hold the current rules, where there are several, or where the one in use is not committed;
- accepting an advisory instead of fixing it;
- a fix to existing code that no gate forces (a bug you found, a missing constraint, a refactor). The project's choice is the code as it is: report the problem.

When the user is there to answer, ask before each one. **The option you recommend is the one that keeps the project's choice.** Say how the contract is met with it, and give the change as the alternative, with what it costs and what goes unchecked without it. This holds even where you would choose the change: the project's reasons may not be in the repository. Neither what this skill would like (a gate, a file under the name it uses) nor a request that names a control without mentioning the project's choice is a reason to recommend the change.

When they have told you not to ask, or nobody is there, **keep the project's choice every time. Do not make the change**, and do not write a decision record in its place: a record does not make the decision yours. (Decision records are still for the choices that are yours, such as the name of the gate command.) For an advisory, the project's choice is the version it has: accept the advisory for now and list the upgrade as waiting. List each one under `Adoption:` as a decision waiting for the user: what you kept, the change you would offer, and what goes unchecked until they decide. Where a gate cannot work with the project's choice kept, list it as `not available`, as for the toolchain. Where there is no choice of the project's to keep (several documents could hold the rules), use the ones the repository's own files point to. Where they point to none, use every one the repository does not mark as replaced. Say which you used, so the user can change it.

### Where each gate starts

| Gate | Starts from | Never |
|---|---|---|
| `secrets`, history | List every finding for the user: file, commit and rule, with the value redacted. A secret that was ever committed is leaked, so the user must rotate it; rewriting history is their decision, not yours. Accept each old finding by its fingerprint in `.gitleaksignore`, one line each under a comment saying what it is, so a new secret still fails. | An allowlist by path or rule; scanning only recent commits |
| `secrets`, working tree | A real secret in a tracked file: report it and stop work on this gate until the user has dealt with it. A test value that only looks like a secret: replace it with a low-entropy one. | Allowlisting test files |
| Lint additions | Few findings (a diff the reviewer can read in one sitting): fix them, each fix listed under `High-risk:`. Many: turn the rules on for new and changed code only, through the linter's own setting for that (named after this block, where this skill has tried one), and report how many old findings remain. | Turning a rule off; excluding directories; suppression comments added in bulk |
| Coverage | The total minimum is the figure measured today, rounded down, not the default. A critical package or module below the default bar starts at its own figure. Each minimum only moves up: raise it when coverage rises. Report the distance to the default bars. | Tests written only to execute lines; a minimum below today's figure |
| `rules` | Write rules for the behaviour the documentation states and the existing tests check, the critical modules first. Give each an ID, and rename the test that checks it so its name carries the ID; add a test where none exists. The gate asks only that every rule in the spec has a test, so the spec can grow module by module: say which parts of the code have no rules yet. | A rule copied from the code and passed off as a requirement |
| Concurrency tests | Where they pass on today's code, the gate starts in the check command and in CI. Where they fail because the existing code has a race, the gate does not force the fix: that is the user's decision. Until it is fixed, the tests run report-only and stay out of the check command. Report the race with the rule it breaks, and say so beside the required-checks list. | Weakening a test until it passes; a stand-in store that cannot race |
| Vulnerability or supply-chain check | Fix by upgrading where the fix is a patch release and the tests pass, and list the upgrade under `High-risk:`. A fix that needs more than a patch release is the user's decision, as above: asked, you recommend accepting the advisory for now; unattended, you accept it for now and list the upgrade as a decision waiting for the user. Accept what cannot be fixed yet in the tool's own ignore list, by advisory ID with the reason. Where the tool has no such list, the gate runs report-only and stays out of the check command until the findings are fixed: say so beside the required-checks list. | Report-only for lint, coverage, `rules` or `secrets`: each of those can start from today's state |

A behaviour you find only in the code, with no documentation and no test, may be a bug. Either leave it out of the spec, or write the rule and mark it unconfirmed. In both cases name it in your final message for the user to confirm.

The AI review log starts empty. It records mistakes agents make from now on; problems you find in the existing code go in your final message, not in the log.

### Order

Work in steps that each leave the check command passing, and commit each one separately where you can commit, so the reviewer reads them apart:

1. Instruction files, the spec with its first rules, the review log and the first decision record. No code changes.
2. The gates, each at its starting point, with the verify step for each.
3. CI.

### Report

After the `Gates:` list, add an `Adoption:` list:

- what failed before you started;
- for each gate, what it found and where it starts (the coverage figures set against the default bars, the number of findings accepted or left);
- every change to existing code;
- each decision that is the user's and still waiting: what you kept, the change you would offer, and what goes unchecked until they decide;
- what the user must do: secrets to rotate, rules to confirm, the branch ruleset to set;
- the parts of the code that have no rules yet.
<!-- /shared:adoption -->

## TypeScript specifics

- **TypeScript version.** The 6.0 pin in SKILL.md is for a new repository. Here, keep the version the project has. When you ask the user, that is your recommendation, and pinning 6.0 is the alternative you offer. Where typescript-eslint supports that version, use the ESLint template. Where it does not, ESLint cannot be added at all: the typescript-eslint parser stops before it lints, even with no type-aware rule on, and `eslint-plugin-sonarjs` fails to load (tried on 14 December 2026 with TypeScript 7.0.2, typescript-eslint 8.75.0 and eslint-plugin-sonarjs 4.2.3). Use oxlint there, as the next item says. Do not give lint an older TypeScript beside the project's, by an alias, an override or an install hook: the project would then build with one version and be linted with another, which is the user's decision. When the user is there, offer it as the alternative.
- **Lint on a TypeScript version typescript-eslint does not support: oxlint.** Copy `templates/oxlintrc.json` to `.oxlintrc.json` and `templates/lint-rules.mjs` to `scripts/lint-rules.mjs`. Add `oxlint` and `oxlint-tsgolint` as exact dev dependencies with the project's package manager. The version of `oxlint-tsgolint` names the TypeScript it carries (7.0.x for TypeScript 7.0): take the newest one for the project's TypeScript. The `lint` script is `oxlint`. `oxlint-tsgolint` checks types with its own copy of the TypeScript checker. It is not a second `typescript` package, and the project still builds with its own. Tried on 14 December 2026 with TypeScript 7.0.2, oxlint 1.97.0 and oxlint-tsgolint 7.0.2009: every row of the table under "Lint additions" in [typescript.md](typescript.md) failed, and a clean file passed. Three things differ from the ESLint template, and each goes in your final message:
  - The SonarJS rules are not there, because `eslint-plugin-sonarjs` does not load on TypeScript 7. List cognitive complexity, identical branches and dead stores as unchecked.
  - Three rows come from `scripts/lint-rules.mjs`: `catch` with no variable, a `.catch` handler with no parameter, and `coverage.exclude`. oxlint loads that file through its JS plugins, which its documentation calls alpha. Show those three failing like every other row, and say that they rest on an alpha feature.
  - A disable comment is written the same way: `// eslint-disable-next-line <rule> -- <reason>`.
  - oxlint has no baseline setting (1.97, December 2026). Fix the findings in existing code where one change can hold them. Where it cannot, copy `templates/lint-baseline.mjs` to `scripts/lint-baseline.mjs`, make the `lint` script `node scripts/lint-baseline.mjs`, and run `node scripts/lint-baseline.mjs --init` once to record today's findings in `.oxlint-baseline.json`. Commit that file. The gate then fails on a finding beyond the recorded count for its file and rule, and on fewer than recorded until `--update` lowers the count. Do not write a baseline script of your own. Show it failing on a new finding in a file that already has recorded ones. In your final message give the number recorded, and say that it counts by file and rule and does not track lines.
- **Another linter is already there** (Biome, or oxlint with the project's own config). Keep it, and do not put a second linter beside it. Turn on the rule it has for each row of the lint table and show each row failing. List the rows it cannot flag under `Gates:` as unchecked, with the linter and its version. Replacing the linter is the user's decision.
- **Mutation on TypeScript 7.** StrykerJS 10.1.1 stops with `ts.parseConfigFileTextToJson is not a function` when it reads `tsconfig.json` (stryker-js issue 6111). Set `"tsconfigFile"` in the Stryker config to a file name that does not exist, so that Stryker skips that step; the Vitest runner does not need it. Tried on 14 December 2026 on a one-file project. Say in your final message that you set it, and that it comes out once Stryker supports TypeScript 7.
- **Package manager.** Keep pnpm, Yarn or Bun where the project uses one, with its lockfile. Each `npm` command in this skill becomes that tool's own (`pnpm run check`, `pnpm install --frozen-lockfile`, `pnpm audit`).

No ESLint baseline setting tried yet. With ESLint or the project's own linter, use the linter's own baseline or new-code setting, show it failing on a new violation, and say in your final message which setting you used. With oxlint, use `scripts/lint-baseline.mjs` as described above.
