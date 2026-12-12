---
name: better-code-java
description: Use when starting a new Java project or service, or when asked to set up or audit a Java repository's quality gates, CI/CD (GitHub Actions, Dependabot, Maven, Error Prone, JaCoCo), AGENTS.md or review controls for AI-written code. Not for routine feature work or bug fixes in a repository that has not adopted these controls.
---

# Better code: Java

> **Experimental.** A maintainer fluent in Java has not reviewed this skill yet; it was built from a no-skill baseline and checked by an agent. Tell the user it is experimental when you apply it.

## Overview

Set the repository up the way you normally would: Maven with the wrapper, a pinned JDK, Spotless, the compiler with `-Xlint:all` and Error Prone, JUnit 5 with surefire and failsafe, JaCoCo, CI, Dependabot. You already do that well. This skill is the part you leave out by default: the controls that make AI-written code safe for a human to review and keep it safe as the project grows.

**When the whole contract applies (see Scope), the repository is not ready until every item below exists.** Each item is an addition to your usual setup, not a replacement. The check command is `make check`. Its build gate is `./mvnw verify`, and the gates that are not Maven-shaped (Docker containers, a repeated test loop, per-class coverage) are `make` targets around it.

The tool choices are for Java with Maven. For Kotlin or Gradle, keep the contract and map each gate; nothing here has been tried there, so say so to the user.

<!-- shared:scope -->
<!-- generated from shared/blocks/scope.md: edit it there, then run scripts/sync-shared.sh -->
## Scope

How much of this skill applies depends on the task:

| Task | What applies |
|---|---|
| A new repository, or the user asks to adopt these controls in an existing one | The whole contract. In an existing repository, add to what is there: merge into its check command, CI and instruction files, and keep their content. Read [references/adoption.md](references/adoption.md) first: each gate starts from the repository's current state. |
| The user asks for one part (CI, one gate, `AGENTS.md`) | That part only, built on the controls the repository already has, and the verify step for each gate you add or change. |
| The user asks for an audit or a review of the controls | A report: each contract item as present, missing or weaker than described, with the file and line. Change nothing unless asked. |
| Feature work or a bug fix in a repository that already has the contract | The repository's `AGENTS.md`. Add nothing from here again. |
| Feature work or a bug fix in a repository without the contract | Do the task. Add no contract file, gate, CI job or instruction file. In your final message, say in a line or two which controls are missing and offer to add them. |

The user's request and the repository's own instruction files come first, then any other skill that sets how the work is done (planning, test-first, review). This skill adds controls to a repository and replaces none of those.

Paths under `references/` and `templates/` are relative to the folder this file is in, not to the project you are working on. Copy a template file as it is (`cp`, or your file tools where the shell cannot read this folder), then change only what this skill says to change; do not retype it.
<!-- /shared:scope -->

## The contract

### 1. AGENTS.md has these sections

<!-- shared:agents-md-sections -->
<!-- generated from shared/blocks/agents-md-sections.md: edit it there, then run scripts/sync-shared.sh -->
The rules live in `AGENTS.md`, which most agents read directly. A new repository also gets a `CLAUDE.md` containing only `@AGENTS.md`, so Claude Code reads the same file. An existing `CLAUDE.md` keeps everything it says: add an `@AGENTS.md` line to it if it has none, and leave the rest. Besides your usual commands, layout and conventions, `AGENTS.md` contains each of these, worded for the project:

| Section | What it must say |
|---|---|
| **Spec and rule IDs** | Where the spec lives. Behaviour rules carry IDs (`BOOK-1`, `AUTH-3`), and each rule is a list item whose bold label starts with its ID (`- **BOOK-1** …`, `- **BOOK-1 Overlaps:** …`) or a table row whose first cell starts with the ID (`\| BOOK-1 \| … \|`). If there is no spec yet, create it with the first rules before the code: the `rules` gate fails on a spec that defines none. A rule-like line inside a fenced code block is an example, not a rule; close every fence with the same character, at least as many times (the gate fails on a fence left open). |
| **Tests from rules** | Tests are written from the rule IDs, not from the implementation. Every rule has at least one test whose own name carries its ID at the start of a word (`TestCreateBooking_BOOK3_RejectsOverlap`, `test_book3_rejects_overlap`, `'BOOK-3: rejects an overlap'`); a comment, a docstring, or the name of the file, class or `describe` block around the test does not count, and neither does a skipped or `todo` test. The `rules` gate checks the names, and fails on a test name that carries an ID the spec does not define under a prefix the spec still uses (when a prefix's last rule is removed, remove its tests in the same change), and leaves out a test its runner skips unconditionally (`it.skip`, `it.todo`, `@pytest.mark.skip`, `#[ignore]`, `@Disabled`, a Go test whose first statement is `t.Skip`). Whether a skip with a condition counts depends on the test runner (the language reference says), and the gate cannot see a skip inside a test body, so the reviewer checks those. A test that only restates the code proves nothing. |
| **Gates are proven** | A new or changed gate is shown failing on a deliberate violation before it is trusted, including when its own tool is missing or crashes. |
| **High-risk changes** | Agents flag these for the human to read line by line before commit: money or numeric arithmetic (overflow, rounding), time and time zones, concurrency, SQL and transactions, auth and input validation, CI gates and deploy settings, new dependencies, any departure from the spec. |
| **AI review log** | Every AI mistake found goes in `docs/ai-review-log.md`: what went wrong, what caught it, the fix, and a guardrail decision. Prefer the strongest guardrail that fits: a lint rule, then a test, then an AGENTS.md rule, or "none" with a reason. |
| **Handoff** | Every change ends with a final message (and a pull request description, when there is one) that has two labelled parts, even when one is empty. `High-risk:` each high-risk part of the change as a file with a line range, or a named function, constraint or migration, so the reviewer can open it without searching; `none` when the change touched nothing on the list. `Review log:` what was added to `docs/ai-review-log.md` (the mistake and the guardrail decision), or "no mistake of mine to log". |
| **Decisions** | `README.md` is the primary documentation, updated in the same change. A decision whose reasoning must survive goes in `docs/adr/NNNN-title.md` (context, decision, consequences). |
<!-- /shared:agents-md-sections -->

| Section | What it must say |
|---|---|
| **Errors** | Never lose an exception. Wrap it as the cause (`new XException("…", e)`) or log it as the last logger argument (`log.warn("…", e)`) before choosing a fallback. An empty `catch`, `printStackTrace()`, a rethrow built from `e.getMessage()`, an ignored `Future`, a `catch` that returns a default or `Optional.empty()` without logging, and a swallowed `InterruptedException` are not handling it; the lint additions below reject the first four. `catch (Exception e)` and `catch (Throwable t)` are for the one top-level handler. |
| **Java rules lint cannot check** | The rules in [references/java.md](references/java.md) under "Rules for AGENTS.md". Copy them in. |

In Java test names the rule ID starts the method name: `void book3_rejectsAnOverlappingBooking()`.

### 2. `make check` has these gates

On top of `./mvnw verify` with Spotless, the compiler with `-Xlint:all`, Error Prone and NullAway as errors (`failOnWarning`), unit tests (surefire) and integration tests (failsafe):

- **Lint additions**: PMD's `check` in `verify` with `templates/pmd-errors.xml` (empty `catch`, a dropped cause, `printStackTrace`, catching `Exception` or `Throwable`). Error Prone's defaults alone catch 3 of 10 ways to lose an exception; with this ruleset, 5. The enforcer requires plugin versions and bans version ranges.
- **Coverage**: JaCoCo over unit and integration tests merged, with a total floor in `verify`. Then **`coverage-critical`**: a higher bar for the classes where a bug costs most (billing, auth, scheduling rules), each measured from that class's own tests only, with `templates/coverage-critical.sh`. Keep each critical rule in a small class of its own.
- **`test-race`**: the concurrency tests 20 times in a row, inside `check` and as its own CI job. They race through a pool of more than one connection to the real database engine. H2, an in-memory fake, a pool of one or a `@Transactional` test method cannot race, and one green run proves nothing about a race.
- **`rules`**: every spec rule has a test whose own name carries its ID, and no test names an ID the spec lacks under a prefix it uses. Use `templates/rule-coverage.sh` and `templates/DisabledTests.java`. A `@Disabled` or `@Ignore` test does not count. The tests are compiled and listed, not run, by the JUnit console launcher's `discover` (unit and `*IT` classes); only the method name counts.
- **`deps`**: known vulnerabilities in the **resolved** dependency tree: `cyclonedx-maven-plugin` writes an SBOM, and the OSV-Scanner container, pinned by digest in `tools/osv-scanner/Dockerfile`, scans it. Never scan `pom.xml` itself: versions from a parent or BOM are skipped and the gate passes on Log4Shell. It is blocking, and an ignore added to pass it is a gate change.
- **`secrets`**: gitleaks over git history *and* the working tree, so a secret is caught before it is committed. It runs the official gitleaks container image, pinned by digest in `tools/gitleaks/Dockerfile`. **The check command needs Docker locally** (for `deps` and `secrets`); CI runners have it. Without Docker those gates fail; they never skip.
<!-- shared:secrets-fixtures -->
<!-- generated from shared/blocks/secrets-fixtures.md: edit it there, then run scripts/sync-shared.sh -->
- **Test values for secret settings** must not look like real secrets. gitleaks flags a key-like name (`API_KEY`, `token`, `secret`) set to a long random-looking literal, such as 16 mixed hex digits, in tests as well, so `secrets` fails in CI even where you could not run it. Use a low-entropy value such as `"kkkkkkkkkkkkkkkk"`, and do not allowlist test files: a real key pasted into a test must still fail.
<!-- /shared:secrets-fixtures -->
- **`mutation`** (not in `check`; report-only in CI): PIT over the critical classes that hold logic, through `templates/mutation-report.sh`. A run that is red without mutation or generates zero mutants is a failure, not a score. PIT cannot mutate annotation values or SQL, so those rules are tested at their boundaries instead.

Details, the pom snippets, the Makefile, and tool pinning: [references/java.md](references/java.md).

### 3. CI/CD follows these rules

- CI runs the same `make` targets as local, one job per gate.
<!-- shared:ci-rules -->
<!-- generated from shared/blocks/ci-rules.md: edit it there, then run scripts/sync-shared.sh -->
- **Blocking vs report-only is explicit.** AGENTS.md or the workflow header lists which jobs are required checks. The list only documents them: a branch ruleset on `main` that requires those checks is what blocks a merge, and only a repository admin can set it, so say in your final message that it still has to be set. A report-only job (mutation, Trivy, e2e while it stabilises) never fails on what its tool finds: the step that runs the tool records the exit status and ends with `exit 0` (an action step gets `continue-on-error: true`), or it blocks the deploy like a failed gate. Promote it to required once it has been stable, and change its ending when you do: the step exits with the tool's recorded status (non-zero too when the run produced no score), and an action step loses its `continue-on-error`. A required job has to fail when its tool does.
- Job ids are the required check names: keep them stable and do not add `name:` to those jobs.
- **Deploy only after every required check passes on `main`.**
<!-- /shared:ci-rules -->
- Tools are pinned and checksum-verified: Maven comes from the wrapper with `distributionSha256Sum`, `.mvn/maven.config` has `--strict-checksums`, every plugin has an explicit version, version ranges are banned, and the JDK major is pinned in the enforcer and in `actions/setup-java`. gitleaks, OSV-Scanner and Docker base images are pinned by digest. No Maven from an action and no release downloads.
- Dependabot covers `maven`, `github-actions`, and `docker` for `/tools/gitleaks` and `/tools/osv-scanner` (plus any Dockerfile or compose file of your own).
- `deps` also runs on a weekly schedule, so a new advisory against `main` is reported without a code change. Dependency review on pull requests is an extra, not the gate.
- A release from a tag is a deploy: it needs every required check and a tag on `main`, not a rerun of `./mvnw verify` alone.
- Optional, by situation: SonarQube/SonarCloud when an organisation and token exist; Semgrep, report-only, for security patterns and custom rules from AGENTS.md (no account needed); CodeQL; Trivy, report-only, for the built image (`deps` stays the blocking gate for Maven dependencies).

Snippets for the jobs, the report-only mutation job and deploy gating: [references/ci-cd.md](references/ci-cd.md).

### 4. These files exist

| File | From |
|---|---|
| `docs/ai-review-log.md` | `templates/ai-review-log.md` |
| `docs/adr/0001-<first decision>.md` | `templates/adr.md` (a good first ADR: the database choice, or how a concurrency rule is enforced) |
| `mvnw`, `.mvn/wrapper/maven-wrapper.properties` | the Maven wrapper (`only-script`) with `distributionSha256Sum` |
| `.mvn/jvm.config` and `.mvn/maven.config` | as in [references/java.md](references/java.md) (Error Prone's exports; `--strict-checksums`) |
| `config/pmd/errors.xml` | `templates/pmd-errors.xml` |
| `scripts/coverage-critical.sh` and `scripts/coverage-critical.txt` | `templates/coverage-critical.sh`; the list as in [references/java.md](references/java.md) |
| `scripts/mutation-report.sh` | `templates/mutation-report.sh`; PIT's configuration in `pom.xml` as in [references/java.md](references/java.md) |
| `scripts/rule-coverage.sh` | `templates/rule-coverage.sh`; the launcher in `pom.xml` as in [references/java.md](references/java.md) |
| `scripts/DisabledTests.java` | `templates/DisabledTests.java` |
| `scripts/gitleaks-worktree.toml` | `templates/gitleaks-worktree.toml` (keep its allowlist in step with `.gitignore`) |
| `tools/gitleaks/Dockerfile` | `templates/gitleaks.Dockerfile` |
| `tools/osv-scanner/Dockerfile` | `templates/osv-scanner.Dockerfile` |

## Verify before reporting done

Run `make check` and show each new gate failing once, then restore:

| Gate | Deliberate violation |
|---|---|
| `secrets` | a fake token in a common token format in an untracked file such as `.env.example` (delete it afterwards); and `make secrets` with Docker stopped or absent must fail, not pass |
| `rules` | add a rule to `docs/spec.md` with no test; then a test whose name carries a number the spec lacks under a prefix it uses (`BOOK-99` when the spec has `BOOK-1`; an unknown prefix is not checked); then break the listing (a test file that does not compile); then put `@Disabled` on a rule's only test: each must fail `rules`. A rule ID only in a `@Nested` class or test class name around the test must fail too |
| `deps` | add `org.apache.logging.log4j:log4j-core:2.14.1` as a dependency in a scratch copy of the project (or a scratch pom): `make deps` must fail on it (Log4Shell). With Docker absent it must fail too |
| coverage gate | raise a critical class's minimum in `scripts/coverage-critical.txt` above its current figure |
| lint additions | an empty `catch`, a rethrow from `e.getMessage()` and `e.printStackTrace()` in a scratch class: `./mvnw verify` must fail on Error Prone and on PMD |
| `test-race` | remove the constraint, unique index or lock the concurrency tests protect; `make test-race` must fail. With more than one guard, remove each on its own: a guard whose removal fails nothing is untested, so drop it or say in its ADR why it stays. Run it once with the database unreachable too: it must fail, not pass |
| `mutation` | point `targetClasses` at a class that does not exist (`sh scripts/mutation-report.sh -DtargetClasses=com.example.Nope`): it must fail, not report a score |
| report-only job | reason through it: a failing step still ends the job as success |

If Docker or the database is not available where you work, say so and show those gates in CI instead. Do not remove them from `check`.

<!-- shared:verify-report -->
<!-- generated from shared/blocks/verify-report.md: edit it there, then run scripts/sync-shared.sh -->
Report what you ran and what each printed. Then give a `Gates:` list with one line for every gate in `check` and for the mutation target, not only those in the table above, each marked with one of:

- `proven`: you showed it failing on a deliberate violation, and say which;
- `passes, not proven`: it ran clean but you never showed it failing;
- `not run`: it could not run here, and say why.

Leave no gate off the list, so the reviewer can see exactly what still needs checking.
<!-- /shared:verify-report -->

## Common mistakes

| Mistake | Effect | Fix |
|---|---|---|
| A surefire or failsafe `<argLine>` of your own (a Mockito agent, `-Xmx`) | It replaces JaCoCo's agent, so coverage records nothing | Start it with `@{argLine}` |
| OSV-Scanner, Trivy or another scanner pointed at `pom.xml` | Versions from a parent or BOM are skipped: "No issues found" on Log4Shell | Scan the CycloneDX SBOM of the resolved tree (`make deps`) |
| Dependency review on pull requests as the only vulnerability check | `main` is never re-checked when a new advisory lands, and nothing runs locally | `deps` in `check`, as a required job, and weekly |
| A 100% PIT score read as "the rules are tested" | PIT never mutates annotation values or SQL: every `@Size` limit and the overlap constraint can be untested | A test at each limit and one past it; SQL rules tested on both sides |
| Concurrency tests on H2, an in-memory fake, a pool of one or inside `@Transactional` | The "simultaneous" requests cannot race, so removing the constraint still passes | The real engine, a pool of more than one, a latch; `test-race` runs them 20 times |
| PIT with `threads` above 1 against one shared database | Parallel runs break each other's tests, and those mutants count as killed: the score is inflated | One thread, or a database per test |
| A publish workflow on `main` or tags that reruns `./mvnw verify` and pushes | `deps`, `secrets` and `test-race` never gate what ships, and a tag can sit on any commit | The publish job `needs:` every required job and runs only for `main` |
| `@SuppressWarnings("all")`, or one on a whole class, to get the build green | The gate passes and nobody knows why | Name the check, on the smallest element, with a reason; log it |
| A secret the service generates logged "for this run only", or any non-empty value accepted | It lands in the logs, or `API_KEY=x` works | A minimum length and a placeholder check at startup; never log a secret |

<!-- shared:common-mistakes -->
<!-- generated from shared/blocks/common-mistakes.md: edit it there, then run scripts/sync-shared.sh -->
| Mistake | Effect | Fix |
|---|---|---|
| A report-only job exits non-zero | It blocks merges and deploys like a required gate | The step that runs the tool records its exit status and ends with `exit 0`; an action step gets `continue-on-error: true` |
| A rule ID only in a comment, a docstring, or a file, class or `describe` name | The `rules` gate fails, and no one can tell which test checks the rule | The ID at the start of a word in the test's own name |
<!-- /shared:common-mistakes -->
