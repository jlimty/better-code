# Adopting better-code-typescript in an existing repository

<!-- shared:adoption -->
The contract is the same as in a new repository. What changes is where each gate starts: a gate that fails on the day it is added gets switched off, so each one starts from what the repository is today and only tightens from there.

**Adoption adds controls. It does not change what the existing code does.** Where a gate forces a change to existing code (an ignored error now handled), list that change under `High-risk:`.

### Before you change anything

1. Run the existing check command as it is and keep the result. A failure that was there before you started goes in your final message. Do not skip, weaken or delete a check to get a clean run.
2. Measure what each gate would find today: secrets in history and in the working tree, findings from each lint addition, total coverage and the coverage of each package or module you would name critical.
3. Find what the repository already has for each contract item (a check command, CI, instruction files, a spec or requirements document, decision records), so you add to those instead of placing a second one beside them.

### Keep what is there

- **One of each.** The existing check command stays the entry point and gains the gates. Where a command with that name already does something else (it validates data, say, or needs output that is not committed), leave it as it is: give the gates another name, such as `gates`, use that name in CI, and name it in AGENTS.md as the command to run before saying a change is done. An existing spec or requirements document gains the rule IDs, and the `rules` gate reads that file. Where the rules live in several documents (dated design notes, say), each current one gains its IDs in place, and the gate names each of those files, not their folder, so a note that is no longer current can be left off. List the files in `AGENTS.md`, and say there that a new note goes on the gate's list. Decision records go where the repository already keeps them, in its format, with a `Decided by:` line (as in `templates/adr.md`) so the record states whether the user or the agent decided.
- **CI stays in the system the repository uses.** Apply the same rules there (one job per gate, required against report-only, deploy after every required check); do not add a GitHub Actions workflow beside another CI system. Keep the id of every existing job: a branch ruleset may require it by name, and a renamed job drops out of the required checks without any error.
- **Instruction files keep their content, and must work on a fresh clone.** Add the sections they lack. Where an existing rule contradicts one of these, the existing rule stays and you report the conflict. If `.gitignore` ignores `AGENTS.md` and you are keeping that ignore rule, do not create an untracked `AGENTS.md` or add `@AGENTS.md` to a tracked `CLAUDE.md` (that pointer breaks on a fresh clone): put the committed rules directly in the tracked instruction file instead, note that `AGENTS.md` is ignored, and list un-ignoring `AGENTS.md` as a waiting decision. If every instruction file is ignored, report that no tracked instruction file holds the rules until the user decides.
- **Stricter stays.** Where the repository already does what a contract item asks in another way that is as strict, keep its way. Where its version is weaker (an unpinned tool, one coverage figure with no critical bar), bring it up to the contract and say what changed.
- **The toolchain stays.** The package manager and the language, runtime and framework versions are the project's. Where this skill names one (a package manager, a pinned language version), that is its choice for a new repository, not a requirement here: use the project's and adapt the commands. A gate the project's versions cannot run is left out. List it under `Gates:` as `not available`, with what would make it available and what goes unchecked without it. Do not install a second copy of a language, compiler or runtime beside the project's so that the gate can run: that is a version decision, below.
- **Stay inside the repository.** Do not use a database server, a container runtime or any other service on the machine unless the user has said you may. A gate that needs one is built to run in CI and listed as `not run` here.

### Decisions that are the user's

Some changes are not yours to make silently:

- a language, runtime, framework or package manager version, beyond a patch release that fixes an advisory, and a second version of one installed beside the project's;
- any other dependency's version, beyond a patch release that fixes an advisory;
- reversing something the repository does on purpose (a path it ignores, a rule its instruction files state);
- changing existing deploy configuration or triggers (such as `render.yaml`, `fly.toml`, auto-deploy settings, or an existing deploy job's behaviour); where the repository already deploys without waiting for checks, keep it and report the gap;
- which documents hold the current rules, where there are several, or where the one in use is not committed;
- accepting an advisory instead of fixing it;
- a fix to existing code that no gate forces (a bug you found, a missing constraint, a refactor). The project's choice is the code as it is: report the problem.

A request that names a control without mentioning the project's choice, such as "set up AGENTS.md" in a repository that ignores it, does not make that decision. Nor is what this skill would like (a gate, a file under the name it uses) a reason for the change. Both hold in every case below.

When the user says they are there to answer ("check with me", "ask me if anything comes up"), ask first: once you have read the repository, put each of these decisions to them and stop until they answer, even where you cannot tell whether an answer will come. **The option you recommend is the one that keeps the project's choice.** Say how the contract is met with it, and give the change as the alternative, with what it costs and what goes unchecked without it. This holds even where you would choose the change: the project's reasons may not be in the repository.

When they have told you not to ask, or you know nobody will read your messages before you finish (a scheduled job, say), **keep the project's choice every time. Do not make the change**, and do not write a decision record in its place: a record does not make the decision yours. (Decision records are still for the choices that are yours, such as the name of the gate command.) For an advisory, the project's choice is the version it has: accept the advisory for now and list the upgrade as waiting. List each one under `Adoption:` as a decision waiting for the user: what you kept, the change you would offer, and what goes unchecked until they decide. Where a gate cannot work with the project's choice kept, list it as `not available`, as for the toolchain. Where there is no choice of the project's to keep (several documents could hold the rules), use the ones the repository's own files point to. Where they point to none, use every one the repository does not mark as replaced. Say which you used, so the user can change it.

In every other case, such as a bare request to set up the gates, even where you cannot tell whether anyone is reading, follow the paragraph above, and say so early: once you have read the repository, and before you change anything, write a short message naming the choices you will keep and saying the user can take any of them over. Then go on without waiting.

### Where each gate starts

| Gate | Starts from | Never |
|---|---|---|
| `secrets`, history | List every finding for the user: file, commit and rule, with the value redacted. A secret that was ever committed is leaked, so the user must rotate it; rewriting history is their decision, not yours. Accept each old finding by its fingerprint in `.gitleaksignore`, one line each under a comment saying what it is, so a new secret still fails. | An allowlist by path or rule; scanning only recent commits |
| `secrets`, working tree | A real secret in a tracked file: report it and stop work on this gate until the user has dealt with it. A test value that only looks like a secret: replace it with a low-entropy one. | Allowlisting test files |
| Lint additions | Few findings (a diff the reviewer can read in one sitting): fix them, each fix listed under `High-risk:`. Many: turn the rules on for new and changed code only, through the linter's own setting for that (named after this block, where this skill has tried one), and report how many old findings remain. | Turning a rule off; excluding directories; suppression comments added in bulk |
| Coverage | The total minimum is the figure measured today, rounded down, not the default. A critical package or module below the default bar starts at its own figure. Each minimum only moves up: raise it when coverage rises. Report the distance to the default bars. | Tests written only to execute lines; a minimum below today's figure |
| `rules` | Write rules for the behaviour the documentation states and the existing tests check, the critical modules first. Give each an ID, and rename the test that checks it so its name carries the ID; add a test where none exists. The gate asks only that every rule in the spec has a test, so the spec can grow module by module: say which parts of the code have no rules yet. | A rule copied from the code and passed off as a requirement |
| Concurrency tests | Where they pass on today's code, the gate starts in the check command and in CI. Where they fail because the existing code has a race, the gate does not force the fix: that is the user's decision. Until it is fixed, the tests run report-only and stay out of the check command. Report the race with the rule it breaks, and say so beside the required-checks list. | Weakening a test until it passes; a stand-in store that cannot race |
| Vulnerability or supply-chain check | Fix by upgrading where the fix is a patch release and the tests pass, and list the upgrade under `High-risk:`. A fix that needs more than a patch release is the user's decision, as above: when you ask, recommend accepting the advisory for now; otherwise accept it for now and list the upgrade as a decision waiting for the user. Accept what cannot be fixed yet in the tool's own ignore list, by advisory ID with the reason. Where the tool has no such list, the gate runs report-only and stays out of the check command until the findings are fixed: say so beside the required-checks list. | Report-only for lint, coverage, `rules` or `secrets`: each of those can start from today's state |

A behaviour you find only in the code, with no documentation and no test, may be a bug. Either leave it out of the spec, or write the rule and mark it unconfirmed. In both cases name it in your final message for the user to confirm.

The AI review log starts empty. Record every notable AI mistake from then on. Keep pre-existing problems out of the log and report them in your final message.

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

- **TypeScript version.** The 6.0 pin in SKILL.md is for a new repository. Here, keep the version the project has. When you ask the user, that is your recommendation, and pinning 6.0 is the alternative you offer. Where typescript-eslint supports that version, use the ESLint template. Where it does not (7.0 or later), ESLint cannot be added at all: use oxlint, as [typescript-7.md](typescript-7.md) says.
- **Another linter is already there** (Biome, or oxlint with the project's own config). Keep it, and do not put a second linter beside it. Turn on the rule it has for each row of the lint table and show each row failing. List the rows it cannot flag under `Gates:` as unchecked, with the linter and its version. Replacing the linter is the user's decision.
- **Old lint findings.** No ESLint baseline setting tried yet. With ESLint, Biome or another linter, use the linter's own baseline or new-code setting, show it failing on a new violation, and say in your final message which setting you used. With oxlint, the project's own or the one this skill adds, use `scripts/lint-baseline.mjs` ([typescript-7.md](typescript-7.md#findings-in-existing-code)).
- **A check command that is a chain of `&&`.** Keep its steps and report that a failure hides the later ones. Move it to `scripts/check.sh` only as a decision of the user's.
- **Package manager.** Keep pnpm, Yarn or Bun where the project uses one, with its lockfile. Each `npm` command in this skill becomes that tool's own (`pnpm run check`, `pnpm install --frozen-lockfile`, `pnpm audit`).
- **Signatures without npm.** Do not copy `scripts/audit-signatures.sh`: it calls npm. On pnpm the signature half is `pnpm audit signatures`, last in the `audit` script. Run it once and read its output before you list it. A pnpm that has the command (11.1 or later) ends with a count, such as `1 package has a verified registry signature`. An older pnpm does not refuse the word: it runs a plain `pnpm audit`, prints `No known vulnerabilities found` and exits 0, so the script would pass and check nothing. Where the output shows no count, leave the command out and list the signature half as `not available`, with the pnpm version; a newer pnpm is the user's decision. It checks registry signatures, not attestations. `yarn npm audit` and `bun audit` document no signature check, so it is `not available` there too.

### Coverage on changed code

Measure total coverage over **all production sources**, including files no test imports, and use that figure for the total minimum as well. A source the project leaves out of coverage on purpose, with a reason in its config or docs, stays out: bringing it in is a [decision that is the user's](#decisions-that-are-the-users), and until it is made the source goes unchecked. Give its exclusion the logged disable of rule 5 in [typescript.md](typescript.md), with the project's reason. Take the figure before you edit any config: pass the sources on the command line, for example `vitest run --coverage --coverage.include='src/**'` (repeat the flag for each pattern). When you edit the config, set `coverage.include` to the same sources.

**If that total is below 80% for either lines or branches**, add diff coverage to the required `test` script. Keep reporting the total against the measured floors, and keep the critical-module checks. A low total floor can hide a new module with no tests.

1. Copy `templates/coverage-diff.mjs` to `scripts/`. Add `"lcov"` to the full Vitest run's `coverage.reporter` (for example, `["text", "lcov"]`). Keep existing reporters. Match the template's `expectsCoverage` to the paths and extensions `coverage.include` covers, leaving out any source kept out above. It fails when a changed source is missing from LCOV. It never limits which reported files count.
2. Use this form of the [test script](typescript.md) with the project's own commands and report path. Clear the old report first. Run the diff check when Vitest succeeds, or fails but still writes a fresh report. Run the critical checks even if either failed. Keep any failure. Where `needs-env.sh` guards `test` ([database.md](database.md#the-guard)), keep it in front and pass it this whole command inside `sh -c '…'`.

   ```json
   "test": "rm -f coverage/lcov.info && vitest run --coverage; s=$?; if [ \"$s\" -eq 0 ] || [ -f coverage/lcov.info ]; then node scripts/coverage-diff.mjs || s=1; fi; node scripts/coverage-critical.mjs || s=1; exit $s"
   ```

3. Fetch the [PR base in the test job](ci-cd.md#diff-coverage-on-adoption). Prove the gate with an [unimported source file](verify.md). Tell maintainers in the project instructions how to run it and which base it uses.

Count only added or modified executable lines and branch outcomes reported on those lines. Report against **80% line coverage and 80% branch coverage** for both the whole diff and each eligible file. A miss is printed, not enforced.

- **Whole diff.** Skip the thresholds below five changed executable lines in total.
- **Each file.** Apply the same thresholds independently to every new or existing file with at least five changed executable lines. Smaller edits still count toward the whole diff.

There is no minimum branch count. When a check applies, one missed outcome out of two is reported as BELOW. No outcomes means branch coverage is inapplicable. A missing production file in LCOV still fails, even on a tiny diff. When the report says BELOW, review the totals, file results and uncovered locations. Keep the separate critical checks.

Locally it compares the working tree, including staged edits and untracked files, to the merge base with the default branch (`origin/HEAD`, then `main` or `master` on origin or locally). With no known base it uses `HEAD`. For a different target or a committed change on a local default branch, set `COVERAGE_DIFF_BASE` explicitly, for example `COVERAGE_DIFF_BASE=HEAD^ npm test`.
