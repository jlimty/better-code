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
- **The JUnit console launcher** for `rules` is a Maven artifact at the project's JUnit version, fetched by `maven-dependency-plugin` (see "Makefile targets"), never a release download.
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
check: verify coverage-critical test-race deps secrets rules ## Every blocking gate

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

# Every spec rule needs a test whose own name carries its ID. The tests are
# compiled, then listed (not run) by JUnit's console launcher. The listing is
# captured first, so its exit status is kept (a pipe would lose it).
# RULES_CLASSES: surefire's and failsafe's default includes (so *IT is listed),
# and like them no static nested class (a $ in the name). The launcher runs on
# the JDK Maven runs on, which `mvn -v` names.
RULES_CLASSES := ^([^$$]*\.)?(Test[^$$.]*|[^$$.]*Tests?|[^$$.]*TestCase|IT[^$$.]*|[^$$.]*IT|[^$$.]*ITCase)$$
RULES_CP = target/test-classes:target/classes:$$(cat target/rules/classpath.txt)
rules: ## Every rule in docs/spec.md has a test named after it, and no test names a missing rule
	@jdk=$$($(MVN) -v | sed -n 's/^Java version.*, runtime: //p'); \
	out=$$($(MVN) -q test-compile dependency:copy@junit-console dependency:build-classpath@test-classpath 2>&1 && \
		"$$jdk/bin/java" -jar target/rules/junit-console.jar discover --disable-banner --disable-ansi-colors --details=flat \
			-cp "$(RULES_CP)" \
			--scan-classpath target/test-classes --include-classname '$(RULES_CLASSES)' 2>&1) \
		|| { printf '%s\n' "$$out" >&2; echo "rules: junit discover listing failed" >&2; exit 1; }; \
	kept=$$(printf '%s\n' "$$out" | "$$jdk/bin/java" -cp "$(RULES_CP)" scripts/DisabledTests.java) \
		|| { echo "rules: disabled-tests failed" >&2; exit 1; }; \
	printf '%s\n' "$$kept" | sed -n -E 's/^.* \(\[engine:.*\/\[(method|test-template|test-factory|test|property):([^(]*)\([^]]*\]\)$$/\2/p' \
		| sed -e 's/.*#//' -e 's/%5B.*//' | sh scripts/rule-coverage.sh docs/spec.md

# Report only, not part of check. See "Mutation testing".
mutation: ## PIT over the critical classes in pom.xml
	sh scripts/mutation-report.sh
```

The launcher and the test classpath come from the pom, so the launcher is pinned and checksum-verified (`--strict-checksums`) like every other artifact, and Dependabot bumps it with JUnit. `phase none` keeps both out of the normal build; only `make rules` runs them, by execution id:

```xml
<properties>
  <!-- JUnit 6: the junit-bom import and the console launcher, one version for both.
       Under a Spring Boot 4 parent leave this out: Boot 4 sets the same property.
       Spring Boot 3 is on JUnit 5: see the launcher bullet below. -->
  <junit-jupiter.version>6.1.3</junit-jupiter.version>
</properties>

<dependencyManagement>
  <dependencies>
    <dependency>
      <groupId>org.junit</groupId>
      <artifactId>junit-bom</artifactId>
      <version>${junit-jupiter.version}</version>
      <type>pom</type>
      <scope>import</scope>
    </dependency>
  </dependencies>
</dependencyManagement>

<plugin>
  <groupId>org.apache.maven.plugins</groupId>
  <artifactId>maven-dependency-plugin</artifactId>
  <version>3.11.0</version>
  <executions>
    <execution>
      <id>junit-console</id>
      <phase>none</phase>
      <goals><goal>copy</goal></goals>
      <configuration>
        <artifactItems>
          <artifactItem>
            <groupId>org.junit.platform</groupId>
            <artifactId>junit-platform-console-standalone</artifactId>
            <version>${junit-jupiter.version}</version>  <!-- junit-bom does not manage this artifact -->
            <destFileName>junit-console.jar</destFileName>
          </artifactItem>
        </artifactItems>
        <outputDirectory>${project.build.directory}/rules</outputDirectory>
      </configuration>
    </execution>
    <execution>
      <id>test-classpath</id>
      <phase>none</phase>
      <goals><goal>build-classpath</goal></goals>
      <configuration>
        <outputFile>${project.build.directory}/rules/classpath.txt</outputFile>
      </configuration>
    </execution>
  </executions>
</plugin>
```

Add `rules` to the `check` target. Why each detail is there:

- Maven has no listing command, and the surefire and failsafe reports are not used: `coverage-critical` and `test-race` rerun `verify` with narrower selections into the same report directories without `clean`, so reports from deleted or renamed tests would linger and count. `discover` lists the tests without running them, so `rules` needs no database and no earlier job's files.
- The launcher's version is the JUnit version the project uses. The launcher needs its own `<version>`: `junit-bom` does not manage `junit-platform-console-standalone`. From JUnit 6 the platform and Jupiter share one version (`junit-bom` 6.1.3, launcher 6.1.3), so `${junit-jupiter.version}` serves both; Spring Boot 4's parent sets that property itself. Do not name it `junit.version`: in Spring Boot that is the JUnit 4 version (4.13.2), and overriding it breaks every build that pulls `junit:junit`. On JUnit 5 (Spring Boot 3) the launcher is the platform's `1.x` (Jupiter 5.14.x, launcher 1.14.x), which no property holds: write that version into the launcher's `<version>`. The standalone jar carries its own Jupiter engine, so a launcher from another JUnit version may list differently.
- `--scan-classpath target/test-classes` finds every compiled test class; `-cp` adds the classes under test and every dependency, from `dependency:build-classpath`. The launcher's own default class pattern leaves out `*IT`; `--include-classname '$(RULES_CLASSES)'` uses surefire's and failsafe's default includes instead, so a rule tested only by an integration test is covered, and a class the check never runs is not listed. Like surefire's and failsafe's default excludes (`**/*$*`), it rejects a static nested class such as `Outer$InnerTest`, which Jupiter would otherwise list on its own though the check never runs it. Each part matches the class's simple name only (`[^$.]`), so a package such as `com.testutil` or `com.Itools` does not let every class in it through. If the pom changes surefire's or failsafe's `<includes>` or `<excludes>`, change `RULES_CLASSES` to match. `@Nested` classes are still listed, through their enclosing class: Jupiter applies the class-name filter only to top-level and static nested classes, not to `@Nested` ones.
- `--details=flat` prints one line per container and per test, `<display name> (<unique ID>)`:
  `book1_rejectsOverlap() ([engine:junit-jupiter]/[class:com.example.BookingTest]/[method:book1_rejectsOverlap()])`.
  `DisabledTests.java` then drops the lines of disabled tests (below). The first `sed` keeps lines whose unique ID ends in a `method`, `test-template` (`@ParameterizedTest`, `@RepeatedTest`) or `test-factory` segment, and prints the method name without `()` or parameter types; class and `@Nested` lines are dropped. It also reads the other engines a project may run on the platform: JUnit Vintage (JUnit 4, `[test:book3_x(com.example.BookingTest)]`) and jqwik (`[property:book3_x(int)]`, for `@Property` and `@Example`). The second `sed` drops the `com.example.BaseTest#` that JUnit puts before a package-private test method inherited from another package, and the `%5B0%5D` (`[0]`) that Vintage adds to each run of a JUnit 4 `Parameterized` test. Another engine's tests are not read and show as uncovered. `--disable-banner --disable-ansi-colors` keep the banner and colour codes out of the listing.
- `scripts/DisabledTests.java` (`templates/DisabledTests.java`) drops a test that is `@Disabled` (Jupiter or jqwik) or `@Ignore` (JUnit 4 through Vintage), on the method, its class or a `@Nested` class around it, directly or through an annotation of the project's own that carries one, so a disabled test covers no rule. A condition still counts: `@EnabledIfEnvironmentVariable`, `@DisabledOnOs` and the other `@EnabledIf…`/`@DisabledIf…` annotations gate a test on where it runs, and `Assumptions.assumeTrue` in the body is invisible to the gate, so the reviewer checks those. It is a single-file program the JDK runs from source, on the test classpath, with no compile step and no JUnit classes of its own: it matches annotations by type name. It loads each test class without initializing it, so no static initializer runs. A test that overrides a `@Disabled` method of a superclass runs under Jupiter, but the helper drops it (it checks any method of that name up the hierarchy and its interfaces, as it does for overloads), so the rule shows uncovered: rename the override or drop the base method's `@Disabled`. A class it cannot load fails the gate with `rules: disabled-tests failed`, as does any other error.
- The ID starts the method name: `book6_rejectsOverlap`. `shouldRejectBook6` does not count, because the `t` before `Book` is a letter, so the ID does not start a word. A `@Nested class Book3` or a class `Book3Test` around the test does not cover BOOK-3: only the method name is kept. A `@DisplayName` does not count either: generated display names (`@DisplayNameGeneration(IndicativeSentences.class)`) carry the enclosing class names.
- Discovery lists a `@ParameterizedTest` or `@RepeatedTest` once, by its method; its invocations, and the dynamic tests of a `@TestFactory`, are made at run time. The method name is what counts. Test methods inside a `@ParameterizedClass` are not listed at all (they too are made at run time), so a rule tested only there shows as uncovered: test it in a plain class as well.
- The compile and the listing run first and their status is checked. A test file that does not compile then fails the gate with `rules: junit discover listing failed`, instead of a pipe hiding the error and the gate reporting missing tests. The launcher runs on the JDK that Maven reports in `mvn -v`, not on the first `java` on `PATH`, which may be another version or, on macOS, a stub with no runtime behind it. `.mvn/jvm.config` is for Maven's compiler and is not needed here.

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

`scripts/mutation-report.sh` (from `templates/mutation-report.sh`) runs it and reads `target/pit-reports/mutations.csv`. PIT itself fails when the suite is red without mutation and when it generates no mutants (`failWhenNoMutations`, on by default: keep it); the script treats both, and a missing report, as a failure, not a score. It counts a mutant as tested only when a test ran against it (`KILLED`, `SURVIVED` or `TIMED_OUT`); `NO_COVERAGE` and the error statuses are listed separately, and a report with no tested mutant is a failure too. A malformed row or a status PIT does not write fails the report with a diagnostic. The job stays report-only: the CI step records that status and ends with `exit 0`. Keep one thread when tests share a database, or parallel runs break each other's tests and those mutants count as killed. A surviving mutant means a change to the code left every test green: add the test that catches it, or record it as equivalent (no behaviour change) in the AI review log. Record the first score in the log as a baseline.
