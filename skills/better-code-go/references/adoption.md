# Adopting better-code-go in an existing repository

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

## Go specifics

- **Lint additions on new code only.** Set `issues.new-from-rev` in `.golangci.yml` to the commit you started from (`git rev-parse HEAD` before your first change), with a comment giving the date and the number of old findings. golangci-lint then reports only findings in lines changed since that commit. It needs the history, so the CI lint job checks out with `fetch-depth: 0`. Show it working both ways: the old findings no longer fail, and `_ = os.Remove("x")` in a scratch file still does. Remove the setting once the old findings are fixed.

  ```yaml
  issues:
    # Adopted 2026-12-10 with 214 findings in older code. Remove when they are fixed.
    new-from-rev: 3f2a9c1e
  ```

- **Linting for another platform.** `GOOS=windows go tool -modfile=tools/golangci-lint/go.mod golangci-lint run ./...` builds the linter itself for Windows, which a Linux or macOS host cannot run. Build the pinned linter for the host (naming `GOHOSTOS`/`GOHOSTARCH` explicitly also overrides any `go env -w GOOS=...`), then give the target only to the analysis. Keep `make lint` for the host as the required gate and run this from a single recipe or script:

  ```sh
  set -eu
  bin=$(mktemp -d "${TMPDIR:-/tmp}/golangci-lint.XXXXXX")
  trap 'rm -rf "$bin"' EXIT
  trap 'exit 1' HUP INT TERM
  GOOS=$(go env GOHOSTOS) GOARCH=$(go env GOHOSTARCH) \
    go build -modfile=tools/golangci-lint/go.mod -o "$bin/golangci-lint" \
    github.com/golangci/golangci-lint/v2/cmd/golangci-lint
  GOOS="${LINT_GOOS:-windows}" GOARCH="${LINT_GOARCH:-amd64}" "$bin/golangci-lint" run ./...
  ```

- **Old secrets in history.** `gitleaks git --redact -v` prints a `Fingerprint:` line for each finding (`<commit>:<file>:<rule>:<line>`). Put each accepted fingerprint on its own line in `.gitleaksignore` at the repository root, under a `#` comment; `gitleaks git` reads that file by itself.
- **Coverage starting points** go in the Makefile where the defaults would, with the default bars in a comment:

  ```make
  # Measured 2026-12-10. Raise as coverage rises; the bars to reach are 80 and 95.
  COVERAGE_MIN ?= 46
  CRITICAL ?= internal/billing:71
  ```

- **New code is held to the default bar.** A floor measured on a large codebase barely moves when a new untested file arrives, so the gate also checks each file against a per-file baseline. It reads `coverage.out`, so `-coverpkg` must take in every package with code (`./...` where code sits outside `internal/`), and it needs no git history. Set it up in this order:
  1. With the `-coverpkg` above and the measured floors, run `make test` so its tests pass and it writes a fresh `coverage.out` for the whole module. Where a measured critical floor is at or under the total floor, the gate at the end of `make test` fails here; that is expected until step 3, and the tests passing with `coverage.out` written is all step 2 needs. A run with a failing test also writes `coverage.out`; never write the baseline from one.
  2. Write the baseline from that profile: `COVERAGE_BASELINE=scripts/coverage-baseline.txt sh scripts/coverage-gate.sh --write-baseline`. With no baseline yet it records every file as it stands, legacy files below 80% included; an empty or malformed profile writes nothing.
  3. Only then add `COVERAGE_BASELINE ?= scripts/coverage-baseline.txt` to the Makefile (export it with the others), run `make check`, and commit the baseline with it. From then on a missing baseline fails the gate.

  The gate fails a file the baseline lacks below 80% (`NEW_CODE_MIN`) and a listed file whose uncovered statement count rose, while the measured floors stay as they are. Accept a file that cannot be tested (generated code) with an `exempt <file> <reason>` line, listed in your report. Rewrite the baseline only with `--write-baseline`, which refuses while new code fails, so counts only go down. Never delete the baseline to write it afresh: that records untested new code as accepted. The gate refuses when the committed file is merely missing from the working tree, but it cannot tell once the deletion is committed or where there is no git, so a reviewer reads every change to that file. The one hand edit: when a listed file is renamed or moved, change the path on its line and keep its counts, or the gate holds it to 80% as a new file. Report its limits: a listed file is held to its uncovered count, not a percentage, so an edit that also tests old code in the same file can add untested statements unnoticed; only a new file gets the 80% floor. Show it failing once on a new untested file in a critical package.

- **An existing spec.** Pass its path to the gate in place of `docs/spec.md` (`sh scripts/rule-coverage.sh docs/requirements.md`), and name that file in `AGENTS.md`. Where the rules live in several documents, pass each current one (`sh scripts/rule-coverage.sh docs/design/rates.md docs/design/holds.md`).
- **Renaming a test** to carry a rule ID keeps its body: `TestGreetRejectsLong` becomes `TestGreet_GREET3_RejectsLong`.
- **govulncheck has no ignore list.** It reports only vulnerabilities in code the program calls. Run every gate in `check` even after one fails ([go.md](go.md#makefile-targets)): a dependency change can also fail lint, and that must not hide the vulnerability. When an upgrade cannot fix one yet, `vuln` leaves `check` and its CI job becomes report-only, as the table above says.
- **A linter already installed another way** (a binary on PATH, golangci-lint's own action) is the weaker case: move it to the pinned `go tool` form in [go.md](go.md) and say so.
