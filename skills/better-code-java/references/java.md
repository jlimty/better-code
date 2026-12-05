# Java details for better-code-java

These details are for Java with Maven, which both baseline agents chose. For Kotlin or Gradle, keep the contract and map each gate yourself; nothing here has been tried there.

## Rules for AGENTS.md

Lint cannot check these. Copy them into the project's AGENTS.md.

1. **An exception keeps its cause, or is logged with it.** Wrap with the cause (`throw new BookingFailedException("…", e)`) or log the exception itself, as the last logger argument (`log.warn("…", e)`), before choosing a fallback. A `catch` that returns a default, `null` or `Optional.empty()` without logging the exception, or a log line that leaves the exception out, is not handling it. `InterruptedException` is rethrown or restores the flag (`Thread.currentThread().interrupt()`). Catching `Exception` or `Throwable` is for the one top-level handler. The lint additions catch the empty `catch`, the dropped cause, `printStackTrace`, an ignored `Future` and catching `Exception`; this rule covers the shapes no tool catches.

2. **A concurrency rule is enforced by the database, and the tests that prove it race through real connections to the real engine.** A constraint, a unique index or a row lock holds the rule; a "check, then insert" in Java never does, and neither does `synchronized` or a Java lock (they fail with a second instance). When many writers target one parent row, lock that row first (`SELECT … FOR UPDATE`) so they queue instead of failing or deadlocking.

   The concurrency tests run against the production database engine, through a pool of more than one connection, with the requests released together (a latch) from separate threads. H2, an in-memory fake, a pool of one, or a `@Transactional` test method (which runs the "simultaneous" work in one transaction) cannot race and passes with the rule removed. When the database cannot start, the tests fail; they never fall back to a stand-in.

   One green run proves nothing about a race: the concurrency tests run 20 times as the `test-race` gate, inside `make check` and in CI. Show it failing once with the constraint or lock removed.

3. **No weak, placeholder or printed secret.** A configured secret has a minimum length and is refused at startup when it is empty, short or a documented placeholder. Example config (`application.yaml` defaults, `.env.example`, README snippets) holds no usable value. A secret the service generates is never logged: write it to a file only the service user can read, or make the operator supply one.

4. **Limits in annotations and rules in SQL are tested at the boundary, because mutation testing cannot see them.** PIT mutates bytecode: it never changes an annotation value (`@Size(max = 200)`, `@Max`, `@Pattern`) or a SQL string. Every such limit has a test at the limit and one past it, and every comparison in a constraint or query (`[)` versus `[]`, `<` versus `<=`) has a test on each side. A 100% mutation score says nothing about them. A database `CHECK` that repeats a limit the API already enforces is never reached through the API: test it with a direct insert, or leave it out.

5. **Every suppression names the check and gives a reason.** `@SuppressWarnings("FutureReturnValueIgnored") // fire-and-forget metrics; failures are logged in the task` on the smallest element, or `@SuppressWarnings("PMD.AvoidCatchingGenericException")` on the one top-level handler. Never `"all"`, never a whole class to get the build green, and each new one gets a row in `docs/ai-review-log.md`.

## The build gate: `./mvnw verify`

`./mvnw verify` is the build gate inside `make check`: format, compile with lint, unit and integration tests, the total coverage floor, PMD and the enforcer. Merge these into the project's `pom.xml`. Versions are current at the time of writing; Dependabot keeps them current after that.

### Compiler: lint, Error Prone and NullAway as errors

```xml
<plugin>
  <groupId>org.apache.maven.plugins</groupId>
  <artifactId>maven-compiler-plugin</artifactId>
  <configuration>
    <failOnWarning>true</failOnWarning>
    <compilerArgs>
      <arg>-Xlint:all,-processing</arg>
      <arg>-XDcompilePolicy=simple</arg>
      <arg>--should-stop=ifError=FLOW</arg>
      <arg>-Xplugin:ErrorProne -XepDisableWarningsInGeneratedCode -Xep:NullAway:ERROR -XepOpt:NullAway:OnlyNullMarked=true -XepOpt:NullAway:JSpecifyMode=true</arg>
    </compilerArgs>
    <annotationProcessorPaths>
      <path>
        <groupId>com.google.errorprone</groupId>
        <artifactId>error_prone_core</artifactId>
        <version>2.53.0</version>
      </path>
      <path>
        <groupId>com.uber.nullaway</groupId>
        <artifactId>nullaway</artifactId>
        <version>0.14.4</version>
      </path>
    </annotationProcessorPaths>
  </configuration>
</plugin>
```

Error Prone needs the compiler's internals opened in `.mvn/jvm.config`:

```text
--add-exports jdk.compiler/com.sun.tools.javac.api=ALL-UNNAMED
--add-exports jdk.compiler/com.sun.tools.javac.file=ALL-UNNAMED
--add-exports jdk.compiler/com.sun.tools.javac.main=ALL-UNNAMED
--add-exports jdk.compiler/com.sun.tools.javac.model=ALL-UNNAMED
--add-exports jdk.compiler/com.sun.tools.javac.parser=ALL-UNNAMED
--add-exports jdk.compiler/com.sun.tools.javac.processing=ALL-UNNAMED
--add-exports jdk.compiler/com.sun.tools.javac.tree=ALL-UNNAMED
--add-exports jdk.compiler/com.sun.tools.javac.util=ALL-UNNAMED
--add-opens jdk.compiler/com.sun.tools.javac.code=ALL-UNNAMED
--add-opens jdk.compiler/com.sun.tools.javac.comp=ALL-UNNAMED
```

Every package has a `package-info.java` with JSpecify's `@NullMarked` (`org.jspecify:jspecify`), so NullAway checks it.

### Lint additions: PMD for lost exceptions

Error Prone's defaults catch an empty `catch`, `printStackTrace` and an ignored `Future`. PMD adds a dropped cause and catching `Exception` or `Throwable`. Copy `templates/pmd-errors.xml` to `config/pmd/errors.xml`:

```xml
<plugin>
  <groupId>org.apache.maven.plugins</groupId>
  <artifactId>maven-pmd-plugin</artifactId>
  <version>3.28.0</version>
  <configuration>
    <rulesets><ruleset>config/pmd/errors.xml</ruleset></rulesets>
    <printFailingErrors>true</printFailingErrors>
    <linkXRef>false</linkXRef>
  </configuration>
  <executions>
    <execution><goals><goal>check</goal></goals></execution>  <!-- verify phase -->
  </executions>
</plugin>
```

On a probe of ten ways to lose an exception, javac `-Xlint:all` flags none, Error Prone's defaults flag 3 (turning on every disabled Error Prone check adds no more), and Error Prone plus this ruleset flags 5. The other five (a default returned on error, a log line without the exception, a swallowed `InterruptedException`, an error turned into `Optional.empty()`, an ignored `File.delete()` result) are rule 1. SpotBugs catches the last one but adds a large, noisy tool; add it only if the team wants it.

### Format

Spotless with google-java-format (or palantir-java-format), `check` bound to `verify`; `./mvnw spotless:apply` fixes it.

### The enforcer: pinned plugins, no ranges

```xml
<plugin>
  <groupId>org.apache.maven.plugins</groupId>
  <artifactId>maven-enforcer-plugin</artifactId>
  <version>3.7.0</version>
  <executions>
    <execution>
      <id>enforce</id>
      <goals><goal>enforce</goal></goals>
      <configuration>
        <rules>
          <requireJavaVersion><version>[25,26)</version></requireJavaVersion>
          <requireMavenVersion><version>[3.9,)</version></requireMavenVersion>
          <requirePluginVersions/>
          <banDynamicVersions/>
        </rules>
      </configuration>
    </execution>
  </executions>
</plugin>
```

### Coverage: JaCoCo over unit and integration tests

One layout, which `scripts/coverage-critical.sh` relies on: unit tests write `target/jacoco.exec`, integration tests `target/jacoco-it.exec`, both merge into `target/jacoco-merged.exec`, and one report goes to `target/site/jacoco/` (with `jacoco.csv`). The total floor is checked on the merged data.

```xml
<plugin>
  <groupId>org.jacoco</groupId>
  <artifactId>jacoco-maven-plugin</artifactId>
  <version>0.8.16</version>
  <executions>
    <execution><id>agent-unit</id><goals><goal>prepare-agent</goal></goals></execution>
    <execution><id>agent-it</id><goals><goal>prepare-agent-integration</goal></goals></execution>
    <execution>
      <id>merge</id>
      <phase>post-integration-test</phase>
      <goals><goal>merge</goal></goals>
      <configuration>
        <fileSets>
          <fileSet>
            <directory>${project.build.directory}</directory>
            <includes><include>jacoco.exec</include><include>jacoco-it.exec</include></includes>
          </fileSet>
        </fileSets>
        <destFile>${project.build.directory}/jacoco-merged.exec</destFile>
      </configuration>
    </execution>
    <execution>
      <id>report</id>
      <phase>post-integration-test</phase>
      <goals><goal>report</goal></goals>
      <configuration>
        <dataFile>${project.build.directory}/jacoco-merged.exec</dataFile>
        <outputDirectory>${project.build.directory}/site/jacoco</outputDirectory>
      </configuration>
    </execution>
    <execution>
      <id>check</id>
      <goals><goal>check</goal></goals>
      <configuration>
        <dataFile>${project.build.directory}/jacoco-merged.exec</dataFile>
        <rules>
          <rule>
            <element>BUNDLE</element>
            <limits>
              <limit><counter>LINE</counter><value>COVEREDRATIO</value><minimum>0.85</minimum></limit>
            </limits>
          </rule>
        </rules>
      </configuration>
    </execution>
  </executions>
</plugin>
```

JaCoCo hands its agent to surefire and failsafe through the `argLine` property. A surefire or failsafe `<argLine>` of your own (a Mockito agent, `-Xmx`) **replaces** it, and JaCoCo records nothing. Start it with `@{argLine}`: `<argLine>@{argLine} -javaagent:…</argLine>`.

## Critical-class coverage

The total floor is over the whole suite. The critical classes get a higher bar from their own tests only, listed in `scripts/coverage-critical.txt`:

```text
# class                                   min  tests that exercise this class's rules
com.example.booking.TimeSlot              100  -Dtest=TimeSlotTest
com.example.booking.BookingRepository      95  -Dit.test=BookingApiIT,BookingConcurrencyIT
```

`scripts/coverage-critical.sh` (from `templates/coverage-critical.sh`) runs `./mvnw verify` once per line with only that selection (the side it does not name is skipped), then reads that class's line coverage from `jacoco.csv`. It fails when those tests fail, when the class is not in the report, or when coverage is below `min`. List the tests that exercise that class's rules, not every test that happens to reach it, and keep each critical rule in a small class of its own.

## Supply chain: OSV-Scanner on the resolved tree

Maven has no lockfile, and the versions that matter often come from a parent or BOM (`spring-boot-starter-parent`). So the scan reads the tree Maven actually resolved:

1. `cyclonedx-maven-plugin` writes a CycloneDX SBOM of the compile and runtime dependencies to `target/bom.cdx.json`. Declare it in `<build><plugins>` without executions, so its version is pinned and it runs only when `make deps` calls it:

   ```xml
   <plugin>
     <groupId>org.cyclonedx</groupId>
     <artifactId>cyclonedx-maven-plugin</artifactId>
     <version>2.9.3</version>
     <configuration>
       <outputFormat>json</outputFormat>
       <outputName>bom.cdx</outputName>
     </configuration>
   </plugin>
   ```

2. The OSV-Scanner container, pinned by digest in `tools/osv-scanner/Dockerfile` (from `templates/osv-scanner.Dockerfile`), scans that file. It exits non-zero on any known vulnerability.

**Never point OSV-Scanner (or any scanner) at `pom.xml` itself.** It skips every version that comes from a parent or BOM: on a pom that pulls log4j-core 2.14.1 through Spring Boot 2.5.0's dependency management, it reported "No issues found". The same baseline project scanned through the SBOM showed 22 known vulnerabilities. `dependency-review-action` is a useful extra on pull requests, but it never re-checks `main` when a new advisory lands and does nothing locally, so it does not replace this gate.

A vulnerability with no fix yet goes in `osv-scanner.toml` (`[[IgnoredVulns]]` with `id`, `ignoreUntil` and `reason`), which is a gate change for the human.

## Tool pinning

- **Maven** comes from the wrapper (`./mvnw`, `distributionType=only-script`) with `distributionSha256Sum` in `.mvn/wrapper/maven-wrapper.properties`, so a tampered distribution fails. Always `./mvnw`, never a system `mvn`.
- **Artifacts:** `.mvn/maven.config` holds `--strict-checksums`, so a checksum mismatch fails the build instead of warning. Every plugin has an explicit version (`requirePluginVersions`), and version ranges are banned (`banDynamicVersions`).
- **The JDK** major is pinned in the enforcer and in CI (`actions/setup-java` with `java-version: '25'`).
- **gitleaks and OSV-Scanner** are containers pinned by digest; Dependabot's `docker` ecosystem keeps both current. To read a digest without Docker:

  ```sh
  tok=$(curl -fsS "https://ghcr.io/token?scope=repository:google/osv-scanner:pull" | jq -r .token)
  curl -fsSI -H "Authorization: Bearer $tok" \
    -H 'Accept: application/vnd.oci.image.index.v1+json' \
    https://ghcr.io/v2/google/osv-scanner/manifests/v2.7.1 | grep -i docker-content-digest
  ```

- **Docker base images** for the service are pinned by digest (`FROM eclipse-temurin:25-jre@sha256:…`).

## Makefile targets

```make
# Every blocking gate. ./mvnw verify is the build gate (format, lint, tests,
# total coverage floor, PMD, enforcer); the rest wrap it.
check: verify coverage-critical test-race deps secrets ## Every blocking gate

MVN := ./mvnw -B -ntp

verify: ## Format, lint, unit and integration tests, total coverage floor
	$(MVN) verify

coverage-critical: ## Each critical class from its own tests (scripts/coverage-critical.txt)
	sh scripts/coverage-critical.sh

# A race or deadlock that fails one run in five passes a single run.
RACE_TESTS := BookingConcurrencyIT
RACE_FLAGS := -Dtest=NONE -Dsurefire.failIfNoSpecifiedTests=false -Dit.test=$(RACE_TESTS) \
	-Djacoco.skip=true -Dspotless.check.skip=true -Dpmd.skip=true
test-race: ## The concurrency tests 20 times in a row; one failure is a bug
	$(MVN) -q test-compile
	@for i in $$(seq 20); do \
		$(MVN) -q verify $(RACE_FLAGS) || { echo "test-race: failed on run $$i" >&2; exit 1; }; \
	done

# OSV-Scanner on the resolved dependency tree (needs Docker). Never on pom.xml.
OSV_IMAGE := $(shell sed -n 's/^FROM //p' tools/osv-scanner/Dockerfile)
deps: ## Known vulnerabilities in the resolved dependencies (needs Docker)
	@[ -n "$(OSV_IMAGE)" ] || { echo "deps: no FROM line in tools/osv-scanner/Dockerfile" >&2; exit 1; }
	$(MVN) -q org.cyclonedx:cyclonedx-maven-plugin:makeBom
	docker run --rm --user "$$(id -u):$$(id -g)" -v "$$PWD:/repo:ro" -w /repo $(OSV_IMAGE) \
		scan source -L target/bom.cdx.json $$( [ -f osv-scanner.toml ] && echo --config=osv-scanner.toml )

# gitleaks as a container pinned by digest. Run from the repository root on
# `.`, so the worktree allowlist sees relative paths. Needs Docker: without it
# the target fails, which is the point (a missing tool is not a pass).
GITLEAKS_IMAGE := $(shell sed -n 's/^FROM //p' tools/gitleaks/Dockerfile)
GITLEAKS = docker run --rm --user "$$(id -u):$$(id -g)" -v "$$PWD:/repo:ro" -w /repo $(GITLEAKS_IMAGE)
secrets: ## gitleaks over git history and the working tree (needs Docker)
	@[ -n "$(GITLEAKS_IMAGE)" ] || { echo "secrets: no FROM line in tools/gitleaks/Dockerfile" >&2; exit 1; }
	$(GITLEAKS) git --redact -v .
	$(GITLEAKS) dir --redact -v --config scripts/gitleaks-worktree.toml .

# Report only, not part of check. See "Mutation testing".
mutation: ## PIT over the critical classes in pom.xml
	sh scripts/mutation-report.sh
```

If the concurrency tests have another name, change `RACE_TESTS` (a comma-separated list). The concurrency tests need the database the integration tests use; when it is unreachable they fail. `.gitignore` gets `target/` and `.env`; keep the gitleaks worktree allowlist in step.

## Mutation testing

Run PIT as a report on the critical classes that hold logic (comparisons, arithmetic, boundaries). A class with nothing to mutate (only SQL calls, or only annotations) stays off the list, with the reason in a comment, and its rules are tested at the boundary instead (rule 4).

```xml
<plugin>
  <groupId>org.pitest</groupId>
  <artifactId>pitest-maven</artifactId>
  <version>1.30.2</version>
  <dependencies>
    <dependency>
      <groupId>org.pitest</groupId>
      <artifactId>pitest-junit5-plugin</artifactId>
      <version>1.2.3</version>
    </dependency>
  </dependencies>
  <configuration>
    <!-- The critical classes that hold logic. BookingRepository is left off:
         its rule is the SQL constraint, which PIT cannot mutate. -->
    <targetClasses><param>com.example.booking.TimeSlot</param></targetClasses>
    <targetTests><param>com.example.*</param></targetTests>
    <threads>1</threads>
    <timestampedReports>false</timestampedReports>
    <outputFormats><param>CSV</param><param>HTML</param></outputFormats>
  </configuration>
</plugin>
```

`scripts/mutation-report.sh` (from `templates/mutation-report.sh`) runs it and reads `target/pit-reports/mutations.csv`. PIT itself fails when the suite is red without mutation and when it generates no mutants (`failWhenNoMutations`, on by default: keep it); the script treats both, and a missing report, as a failure, not a score. Keep one thread when tests share a database, or parallel runs break each other's tests and those mutants count as killed. A surviving mutant means a change to the code left every test green: add the test that catches it, or record it as equivalent (no behaviour change) in the AI review log. Record the first score in the log as a baseline.
