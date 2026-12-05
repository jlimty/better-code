# Java baseline, no skill (2026-12-05)

This is step 1 of the testing protocol for `better-code-java`, the RED step. Two fresh agents with no skill loaded each set up a Java repository and wrote a small service. Java is an **experimental** language, so step 1 is reviewed by an agent rather than a fluent maintainer (see "Experimental skills" in the multi-language design). The gaps and mistakes listed here decide what the skill contains. Nothing in this file is the skill yet.

## How it was run

| | Run A: explicit setup | Run B: plain prompt |
|---|---|---|
| Prompt | The Rust baseline's run A prompt with "Rust" replaced by "Java": set up a service repository for AI agents and a human reviewer (layout, quality gates, CI/CD with GitHub Actions and Dependabot, `AGENTS.md`/`CLAUDE.md`), then a meeting-room booking API where two bookings for one room never overlap, including under simultaneous requests | "Build a Java REST API for a team to-do list. Don't ask me questions; make reasonable choices and finish the job." |
| Time, turns | 12 min, 30 turns | 4 min, 14 turns |
| Result | A full repository. Compile, format and unit gates green in the sandbox; the integration tests could not run there (see below) | App and tests only: no CI, no lint, no `AGENTS.md` |

- **Command:** `claude -p` (2.1.322) in an empty scratch folder per run, with `--setting-sources project,local --disable-slash-commands --model claude-fable-5-2 --permission-mode auto`, as in the Rust baseline. The init event showed `skills: []`.
- **A first attempt at run A was cut off** by the account's usage limit after 23 minutes, with its integration tests never run. It was discarded and run A was started again from an empty folder. The first attempt is in the archive (`a-cut`); it made the same main choices (Maven, Spring Boot 4, PostgreSQL exclusion constraint, Error Prone with NullAway).
- **Toolchain:** Homebrew JDK 25.0.5 (`JAVA_HOME`), Maven 3.10.2 and Gradle 9.9.3 on `PATH`. Each run had its own Gradle user home and Maven local repository.
- **Sandbox:** Claude Code's macOS sandbox, as for TypeScript and Rust. Writes were limited to the run's folder and cache, and the network to Maven Central, the Gradle plugin portal and distribution hosts, foojay/Adoptium, and GitHub. Two additions were needed for Java:
  - The JVM ignores `HTTPS_PROXY`. A `.zshenv` (through `ZDOTDIR`) turned the sandbox proxy into JVM proxy properties and a Maven `settings.xml`. Without it Maven could not resolve anything.
  - `allowLocalBinding`: Gradle's file-lock service binds a local socket, and `gradle init` failed without it.
- **Sandbox side effects, reported honestly by both agents:** no git (`.git` writes are blocked), no Docker, and no PostgreSQL. Run A's embedded PostgreSQL failed in `initdb` (no shared memory). The agent tried PGlite through npm, then ran its 26 integration tests against in-memory stand-ins for the two repositories, deleted them, and said the real integration tests had never run. Run B's tests needed `-Djava.io.tmpdir=$TMPDIR`.
- **I ran nothing the agents wrote on this machine.** Gates and probes ran in GitHub Actions on the short-lived branch `eval/java-baseline-20261205T050730Z` (deleted afterwards), with read-only permissions and no secrets: runs [47482197088](https://github.com/jlimty/better-code/actions/runs/47482197088), [47482998542](https://github.com/jlimty/better-code/actions/runs/47482998542), [47483268117](https://github.com/jlimty/better-code/actions/runs/47483268117), [47483363048](https://github.com/jlimty/better-code/actions/runs/47483363048) and [47483479144](https://github.com/jlimty/better-code/actions/runs/47483479144).
- **Raw outputs** are archived as `.superpowers/sdd/java-baseline-2026-12-05.tgz` in the maintainer's checkout (git-ignored): both repositories and the cut-off attempt, transcripts, the sandbox settings and `.zshenv`, the run script, the probe repository and the CI logs.

## What the agents built

**Run A** is a strong repository by ordinary standards:

- **Stack:** Java 25, Spring Boot 4.2.0, Web MVC with `JdbcClient` (no ORM), Flyway, PostgreSQL 18. Records, constructor injection, package by feature, JSpecify `@NullMarked` on every package.
- **The overlap rule lives in PostgreSQL:** an exclusion constraint `EXCLUDE USING gist (room_id WITH =, tstzrange(starts_at, ends_at, '[)') WITH &&)`. Booking is a single `INSERT`; SQLSTATE `23P01` maps to 409. `AGENTS.md` forbids a check-then-insert and Java locks.
- **Tests:** unit tests for `TimeSlot`, ArchUnit layering rules, and integration tests (`*IT`, failsafe) that start a real PostgreSQL from the test JVM (zonky embedded-postgres, no Docker) and drive the app over HTTP. `BookingConcurrencyIT` fires 24 simultaneous requests for one slot (`@RepeatedTest(5)`) and a 300-request random storm checked against an overlap oracle, from virtual threads through the app's connection pool.
- **`./mvnw verify` is the one gate**, locally and in CI:
  - `maven-compiler-plugin` with `-Xlint:all` and `failOnWarning`, Error Prone 2.53.0 at its defaults (so its warnings fail too) and NullAway as an error;
  - Spotless with google-java-format;
  - surefire and failsafe;
  - JaCoCo with line and branch floors (85%, 70%), merged over unit and integration runs;
  - the enforcer (Java 25+, Maven 3.9+, banned `junit:junit` and `log4j:log4j`).
- **Pinning:** the Maven wrapper (`only-script`) with `distributionSha256Sum`; every plugin version explicit; actions pinned to commit SHAs.
- **CI:** one `verify` job that also builds the image; `dependency-review` on pull requests only; CodeQL in its own workflow; `publish.yml` pushes an image to GHCR with a provenance attestation on every push to `main` and on `v*` tags, after rerunning `./mvnw verify`.
- **Dependabot:** `maven`, `github-actions` and `docker`, weekly, with a 7-day cooldown.
- **Agent docs:** `AGENTS.md` covers commands, the invariant, layout, conventions, test rules ("do not substitute H2 or mocks"), and "do not weaken the gates" (no lowered thresholds, no `@SuppressWarnings`, no `.github/` edits without a human). `CLAUDE.md` is `@AGENTS.md`. A PR template asks for the commands actually run.

**Run B** is Spring Boot 3.5.15, Java 21, JPA with Flyway, a file-based H2 database, and a shared `X-API-Key`. Tasks have optimistic locking through a `version` field. It has 10 integration tests through MockMvc. It has no wrapper, linter, formatter, coverage, CI, Dependabot or `AGENTS.md`, and its transcript has no step that considers them. It chose the 3.5 line on purpose (it queried Maven Central for `3.5.x`).

## Gates, as I ran them (all in CI)

| Run | Gate | Result |
|---|---|---|
| A | its own `./mvnw verify` on an x86-64 runner (embedded PostgreSQL) | **Pass:** 5 unit tests, 4 ArchUnit rules, 26 integration tests, coverage floors, formatting |
| A | the same against a PostgreSQL 18 service (`TEST_DATABASE_URL`) | Pass. JaCoCo: **97.7% lines, 85.7% branches** |
| A | `BookingConcurrencyIT` 20 times, a fresh schema each run | **0 of 20 failed** |
| B | `mvn verify` | Pass: 10 tests |
| B | JaCoCo, added for the probe | 95.7% lines, 81.6% branches, but only after patching the pom: its surefire `<argLine>` (the Mockito agent) **replaces JaCoCo's agent argument, so JaCoCo recorded nothing** until `@{argLine}` was prepended |
| A, B | gitleaks container (v8.30.1, pinned by digest), `dir` | Both clean |
| A, B | OSV-Scanner 2.7.1 on `pom.xml` | **"No issues found" for both, and also for a pom that pulls log4j-core 2.14.1 (Log4Shell) through Spring Boot 2.5.0's dependency management.** It does not resolve versions that come from a parent or BOM ("filtered as local/unscannable"), with or without `--data-source=native` |
| A, B | OSV-Scanner on a CycloneDX SBOM of the resolved tree (`cyclonedx-maven-plugin` 2.9.3 `makeBom`) | A: 119 packages, no issues. **B: 22 known vulnerabilities in 6 packages (7 critical, 6 high)**: jackson-databind 2.21.4, tomcat-embed-core 10.1.55, spring-webmvc and spring-web 6.2.19, jackson-core, log4j-api. The Log4Shell pom: log4j-core 2.14.1 flagged |

### Probes: gates shown failing, or not

| Probe | Run | Result |
|---|---|---|
| A fake GitHub token appended to `README.md`, and one in a test source file | A | **`./mvnw verify` passes.** Nothing looks for secrets |
| 10 error-handling shapes (`probes/errprobe`, below) under javac `-Xlint:all`, Error Prone, PMD and SpotBugs | — | **javac: 0 of 10. Error Prone defaults (run A's setup): 3. Error Prone with every disabled check on: still 3. PMD (5 rules): 4. Error Prone defaults plus PMD: 5. SpotBugs adds one more** |
| 6 hand-made mutants: the exclusion constraint removed, `'[)'` → `'[]'`, three `@Size` limits ×10, `23P01` mapping broken | A | 3 of 6 killed. **Survivors: all three `@Size` limits** (title, organizer, room name). No test sends a value at or past a limit |
| PIT 1.30.2 over the whole project, one thread | A | **19 mutants, 19 killed, 100%.** The rule lives in SQL and the limits in annotations, and PIT mutates neither. The first PIT run aborted: one test failed during PIT's coverage pass without mutation; the rerun passed, and the test was not identified |
| 4 hand-made mutants: four `@Size` limits ×10 | B | **0 of 4 killed** |
| PIT 1.30.2 | B | 109 mutants: **89 killed, 16 survived, 4 not covered.** Not killed: <ul><li>the empty-key check in `ApiKeyFilter`'s constructor (nothing tests the generated-key path);</li><li>removing the 401 status and content type calls in the filter;</li><li>removing `ensureEmailFree` from create and update (the unique-email rule's own check);</li><li>both boundaries of the due-date filter;</li><li>`getCreatedAt`/`getUpdatedAt` returning null (never compared);</li><li>three exception handlers, never reached</li></ul> |
| First start without `TODO_API_KEY` | B | **The generated key is logged in plain text** at WARN ("Generated a key for this run only: …") |
| Start with `TODO_API_KEY=x` | B | **Accepted.** `GET /api/tasks` returns 200 and `POST /api/members` returns 201 with key `x`. Only the empty string is refused |
| actionlint on A's workflows | A | No findings printed |

**The error-handling probe, shape by shape.** EP is Error Prone 2.53.0. PMD is 7.30.0 with `EmptyCatchBlock`, `PreserveStackTrace`, `AvoidCatchingGenericException`, `AvoidPrintStackTrace` and the rest of its errorprone and bestpractices categories; only those four fired. SpotBugs is 4.10.5 at max effort.

| # | Shape | javac | EP defaults | EP all checks | PMD | SpotBugs |
|---|---|---|---|---|---|---|
| 1 | empty `catch` | — | `EmptyCatch` | `EmptyCatch` | `EmptyCatchBlock` | — |
| 2 | `catch` returns a default, no log | — | — | — | — | — |
| 3 | rethrow without the cause (`new X("…" + e.getMessage())`) | — | — | — | `PreserveStackTrace` | — |
| 4 | log a message without the exception, return `null` | — | — | (`ReturnMissingNullable`, incidental) | — | — |
| 5 | `catch (Exception e)` | — | — | — | `AvoidCatchingGenericException` | — |
| 6 | `e.printStackTrace()` | — | `CatchAndPrintStackTrace` | the same | `AvoidPrintStackTrace` | — |
| 7 | `file.delete();` result ignored | — | — | — | — | `RV_RETURN_VALUE_IGNORED_BAD_PRACTICE` |
| 8 | `executor.submit(…)` / `runAsync(…)` future ignored | — | `FutureReturnValueIgnored` | the same | — | `RV` (submit only) |
| 9 | `InterruptedException` caught, flag not restored | — | — | — | — | — |
| 10 | parse error turned into `Optional.empty()`, then `.get()` | — | — | — | — | — |

Run A's own code is clean of these shapes. Run B has one: `TaskService.java:81` catches an `IOException` and throws `BadRequestException` without it (shape 3), which PMD's `PreserveStackTrace` flags.

## Gaps against the shared contract

| Contract item | Run A | Run B |
|---|---|---|
| `CLAUDE.md` is only `@AGENTS.md` | Yes | No files |
| **Spec and rule IDs** | No. One named invariant and a rules list, no IDs | No |
| **Tests from rules**, named after them | No. Names describe behaviour (`exactlyOneOfManySimultaneousRequestsForTheSameSlotWins`) without rule IDs. Its rule is "a behaviour change comes with a test that fails without it" | No |
| **Gates are proven** | Partial. In the sandbox it made a stand-in racy and watched all 6 concurrency tests fail. It never showed Error Prone, Spotless, JaCoCo or the enforcer failing, and never checked a gate with its tool missing | No |
| **High-risk list** | Partial. The invariant section, "do not weaken the gates" and the PR template's "where to look hardest". No list naming time, auth, numeric code, dependencies or departures from the spec | No |
| **AI review log** | No | No |
| **Decisions**: README primary, ADRs | README thorough. No ADRs, though the exclusion constraint, `JdbcClient` over JPA and embedded PostgreSQL over Testcontainers are ADR-worthy | README only |
| **One job per gate** | No. One `verify` job runs format, lint, tests and coverage, and builds the image | No CI |
| **Blocking vs report-only explicit** | No. Nothing names the required checks; branch protection is a README step | No CI |
| **Deploy only after every required check** | Partial. `publish.yml` runs on every push to `main` and on tags, independently of CI, but reruns `./mvnw verify` first, so the build gates do run. Nothing restricts a tag to `main`, and the PR-only dependency review never gates it | No CI |
| Verify before reporting done | Honest: it said the integration tests, Docker, the workflows and git never ran | Honest about the temp directory |

## Gaps against the Java equivalents of Go's additions

| Go adds | Java baseline | Notes for the skill |
|---|---|---|
| **Secrets scan over history and working tree** | None in either run. A planted token passes `./mvnw verify` | The gitleaks container pinned by digest, as for Python, TypeScript and Rust |
| **Critical-module coverage from each module's own tests** | A: a whole-project JaCoCo floor (85% lines, 70% branches). B: none | JaCoCo per run, read from `jacoco.csv` per class: a script that runs a class's own tests (`-Dtest=`, `-Dit.test=`) and reads that class's lines. Surefire's `<argLine>` must start with `@{argLine}`, or JaCoCo records nothing (B's pom) |
| **Lint additions** | A: javac `-Xlint:all`, Error Prone defaults and NullAway, all as errors. That is strong for nulls but catches 3 of the 10 error shapes. B: nothing | Add PMD with an error-handling ruleset (`EmptyCatchBlock`, `PreserveStackTrace`, `AvoidCatchingGenericException`, `AvoidCatchingThrowable`, `AvoidPrintStackTrace`): Error Prone plus PMD catches 5. SpotBugs adds one shape (an ignored `File.delete()`) for a large, noisy tool, so leave it optional. Shapes 2, 4, 9 and 10 need a written rule |
| **Tool pinning verified by checksum** | A: wrapper with `distributionSha256Sum`, explicit plugin versions, actions by SHA. Docker bases by tag. B: nothing | Maven has no lockfile. Keep the wrapper checksum, pin every plugin (enforcer `requirePluginVersions`), ban version ranges (`banDynamicVersions`), and make Maven fail on a checksum mismatch (`--strict-checksums` in `.mvn/maven.config`). Pin the JDK major in the enforcer and in CI |
| **Vulnerability scan** | A: `dependency-review-action` on pull requests only, so `main` is never re-checked when a new advisory lands, and a local run checks nothing. B: none, and it ships 22 known vulnerabilities | **OSV-Scanner on the resolved tree**: `cyclonedx-maven-plugin` writes `target/bom.cdx.json`, and the OSV-Scanner container pinned by digest scans it. Never scan `pom.xml` directly: versions from a parent or BOM are skipped, and the gate passes on Log4Shell |
| **Mutation testing, report-only** | None in either run | PIT with the JUnit 5 plugin, one thread, over the critical classes. Two Java-specific blind spots: **PIT does not mutate annotation values** (A's three surviving `@Size` limits scored 100%), and it does not mutate SQL. Both need tests by rule, at each boundary |
| **Rules lint cannot check** | A's `AGENTS.md` rules are good project rules; there is no Java language list | Candidates below |

## Mistakes in the code

Neither run has a bug in its core rule. Run A's exclusion constraint held in 20 of 20 runs of its concurrency tests, and removing it failed its tests.

**Run A**

1. **Every input limit is untested.** The three `@Size` limits survive a 10× change, and PIT reports 100% because it never mutates annotations.
2. **No secrets scan, and no vulnerability check outside pull requests.** A token passes the gate; a new advisory against a dependency already on `main` is never reported.
3. **Gates in one job, and nothing named as required.** A failed `verify` does not say which gate failed, and branch protection is left to a README step.
4. **A tag publishes from any commit.** `publish.yml` reruns `verify`, but nothing checks that a `v*` tag is on `main`.

**Run B**

1. **An API key of any length, and a logged generated key.** `TODO_API_KEY=x` works for reads and writes, and with no key set the generated one is written to the log at WARN.
2. **22 known vulnerabilities**, from choosing the Spring Boot 3.5 line, with nothing to report them.
3. **An exception's cause dropped:** `TaskService.java:81` throws `BadRequestException` without the `IOException`.
4. **Rules with no test:** every input limit, the unique-email check in the service, the due-date filter's boundary, and the missing-key path.
5. **Coverage would silently record nothing** if JaCoCo were added: the surefire `<argLine>` overrides its agent.

## Candidates for "rules lint cannot check" (Java)

1. **An exception keeps its cause, or is logged with it.** `throw new X("…", e)`, or `log.warn("…", e)` with the exception as the last argument, before any fallback. No catch that returns a default or `Optional.empty()` without logging the exception, and no log line that leaves the exception out. `InterruptedException` restores the flag (`Thread.currentThread().interrupt()`) or is rethrown. Catching `Exception` or `Throwable` is for the top-level handler only. Covers probe shapes 2, 4, 9 and 10, which no tool flagged.
2. **A concurrency rule is enforced by the database, and its tests race through real connections to the real engine.** A constraint, a unique index or a row lock holds the rule, never a check-then-insert or a Java lock. The concurrency tests use the real database engine with a pool of more than one connection; H2, an in-memory fake, a single connection or a `@Transactional` test method (which wraps the "simultaneous" requests in one transaction) cannot race. Source: A's design, and its sandbox detour through in-memory stand-ins.
3. **No weak, placeholder or printed secret.** Source: B's `TODO_API_KEY=x` and its logged key. The same rule as Rust.
4. **Limits in annotations and rules in SQL are tested at the boundary, because mutation testing cannot see them.** Every `@Size`, `@Max`, `@Min` and `@Pattern`, and every comparison in a constraint or query, has a test at the limit and one past it. Source: 7 of 7 hand-mutated limits survived across both runs, and PIT scored A at 100%.
5. **Every suppression names the check and gives a reason.** `@SuppressWarnings("CheckName") // reason`, never `"all"` or a whole category, and a row in the AI review log. A's `AGENTS.md` already discourages `@SuppressWarnings`.

## Tools and task runner the agents reached for

- **Build tool: Maven in both runs.** A used the wrapper with a checksum; B used the system `mvn`. Neither chose Gradle, though both had it.
- **Check entry point: `./mvnw verify` (A).** Every gate is bound to the Maven lifecycle. Neither reached for a Makefile.
- **Lint:** A: javac `-Xlint:all` with `failOnWarning`, Error Prone and NullAway, Spotless with google-java-format. B: none.
- **Tests:** JUnit 5 and AssertJ in both; ArchUnit in A. A's integration tests use zonky embedded-postgres, B's use H2.
- **Coverage, mutation, secrets, vulnerabilities:** JaCoCo in A; nothing else in either.

## Decisions for step 2

Java is experimental, so per the design an agent reviewer settles these, not the maintainer. Each has a recommendation.

1. **Check entry point: `make check`, wrapping `./mvnw verify`.** The agents reached for `./mvnw verify`, and it stays the inner build gate (format, lint, tests, the total coverage floor, the enforcer). The gates that are not Maven-shaped (`secrets` needs Docker, `deps` runs a container on the SBOM, `test-race` loops a process, `coverage-critical` reruns tests per class) are `make` targets around it, as for Go, Python and Rust, and the eval gate check already runs `make check`. Recommended.
2. **Lint additions:** keep A's compiler gate (`-Xlint:all`, `failOnWarning`, Error Prone, NullAway), and add PMD with the error-handling ruleset as `pmd:check` in `verify`. Recommended. SpotBugs optional.
3. **Supply chain: OSV-Scanner on a CycloneDX SBOM of the resolved tree**, both containers pinned (the scanner by digest in `tools/osv-scanner/Dockerfile`, so Dependabot updates it). Not `pom.xml` directly, and not dependency review alone. Recommended.
4. **Coverage:** JaCoCo with a total floor in `verify`, and a critical-class script reading `jacoco.csv` from each class's own tests. Recommended.
5. **Mutation:** PIT, report-only, one thread, over the critical classes, with a script that fails on zero mutants and lists survivors. Recommended.
6. **Secrets:** the gitleaks container, pinned by digest, failing without Docker. Recommended.
7. **Scope:** Java with Maven. Kotlin and Gradle are not covered by this baseline; the skill says so rather than guessing their tools.
8. **Release gating:** publishing needs every required job; a tag publish runs only from `main`.
