# CI/CD details for better-code-java

Your usual workflow is a good base: `make` targets per job, actions pinned to commit SHAs, `permissions: contents: read`, `persist-credentials: false`, job timeouts, a weekly schedule. Add the pieces below.

## Required checks

Put a comment at the top of the workflow naming the required checks, and keep their job ids stable (a job id is its check name when the job has no `name:`):

```yaml
# Required checks on main (branch protection and the deploy wait on these):
# verify, coverage-critical, test-race, deps, secrets, rules. Do not rename them or add `name:` to them.
# Report-only jobs (never block): mutation, sbom, e2e.
```

A single aggregate job ("ci-ok") that `needs:` the others is fine as an extra, but it does not replace one job per gate: the required check has to say which gate failed.

## A gate job

Every gate job has the same setup; only the `make` target changes. Jobs whose tests need a database get it the same way local runs do (an embedded server started by the tests, or a `services:` block and the variables the tests read).

```yaml
  verify:
    runs-on: ubuntu-24.04
    timeout-minutes: 20
    steps:
      - uses: actions/checkout@<sha> # vX.Y.Z
        with:
          persist-credentials: false
      - uses: actions/setup-java@<sha> # vX.Y.Z
        with:
          distribution: temurin
          java-version: '25'          # the major the enforcer requires
          cache: maven
      - run: make verify
```

Maven always comes from `./mvnw` (the wrapper checks the distribution's sha256); never install Maven from an action. One job per gate: a single job that runs `./mvnw verify` and everything else does not say which gate failed.

## Secrets job

```yaml
  secrets:
    runs-on: ubuntu-24.04
    timeout-minutes: 10
    steps:
      - uses: actions/checkout@<sha> # vX.Y.Z
        with:
          fetch-depth: 0            # the whole history, which gitleaks scans
          persist-credentials: false
      # gitleaks runs as the image pinned by digest in tools/gitleaks/Dockerfile:
      # no release download, and the digest is the checksum.
      - run: make secrets
```

## Rules job

```yaml
  rules:                          # no `needs:`: it uses nothing another job made
    runs-on: ubuntu-24.04
    timeout-minutes: 15
    steps:
      - uses: actions/checkout@<sha> # vX.Y.Z
        with:
          persist-credentials: false
      - uses: actions/setup-java@<sha> # vX.Y.Z
        with: { distribution: temurin, java-version: '25', cache: maven }
      - run: make rules              # compiles and lists the tests; no database
```

Add `rules` to the deploy or publish job's `needs:` list.

## Report-only job pattern

<!-- shared:report-only-principle -->
<!-- generated from shared/blocks/report-only-principle.md: edit it there, then run scripts/sync-shared.sh -->
A report-only job must end as success whatever its tool finds, or it blocks merges and deploys like a required gate. The step that runs the tool keeps the exit status in a variable instead of failing, writes the outcome to the step summary and ends with `exit 0`; a step that is an action gets `continue-on-error: true`. Setup steps (checkout, installing the toolchain) can still fail the job: that is a broken workflow, not a report. Never report a failed run as a score.
<!-- /shared:report-only-principle -->

```yaml
  mutation:
    runs-on: ubuntu-24.04
    timeout-minutes: 45
    steps:
      - uses: actions/checkout@<sha> # vX.Y.Z
        with:
          persist-credentials: false
      - uses: actions/setup-java@<sha> # vX.Y.Z
        with: { distribution: temurin, java-version: '25', cache: maven }
      - name: Mutation report
        run: |
          status=0
          make mutation > "$RUNNER_TEMP/mutation.txt" 2>&1 || status=$?
          cat "$RUNNER_TEMP/mutation.txt"
          {
            echo "## Mutation report (report-only)"
            if [ "$status" -eq 0 ]; then
              echo '```'
              grep -E '^mutation: |^  (SURVIVED|NO_COVERAGE) ' "$RUNNER_TEMP/mutation.txt"
              echo '```'
            else
              echo "**The mutation run failed (exit $status), so there is no score.**"
              echo '```'; tail -n 20 "$RUNNER_TEMP/mutation.txt"; echo '```'
              echo "::warning::mutation run failed"
            fi
          } >> "$GITHUB_STEP_SUMMARY"
          exit 0   # report only: never fail the job
```

Give it the same `services:` block as `test` if the tests need a database. Only a setup failure (checkout, the JDK), a cancellation or the timeout can then fail it. Promote a report-only job to a required check once it has been stable, and say so in the workflow header.

## Deploy gating

<!-- shared:deploy-gating -->
<!-- generated from shared/blocks/deploy-gating.md: edit it there, then run scripts/sync-shared.sh -->
Deploy only from `main` and only after every required check has passed:

- **A platform that watches the repo** (Render, Railway, Fly with GitHub integration): turn on its "wait for checks" setting, for example Render's `autoDeployTrigger: checksPass` in `render.yaml`. Report-only jobs must exit 0 for this to work.
- **A deploy job in the same workflow**: `needs:` every required job, `if: github.ref == 'refs/heads/main' && github.event_name == 'push'`, and a GitHub `environment:` with protection rules for production.
- **No deploy yet, or only a stub script**: no deploy job. A comment in the workflow says so, and that a future deploy job must `needs:` every required job and run only on pushes to `main`.
- Secrets for the deploy live in the platform or the GitHub environment, declared without values in the repo (for example `sync: false` in `render.yaml`).
<!-- /shared:deploy-gating -->

Publishing an image or a jar counts as a deploy: the publish job `needs:` every required job, not only the build. A release triggered by a tag is no exception. A publish workflow that reruns `./mvnw verify` and pushes skips `deps`, `secrets` and `test-race`, and a tag can point at any commit. Either publish from the `main` workflow after every required job, or make the tag workflow call the CI workflow (`uses: ./.github/workflows/ci.yml`, with `on: workflow_call` added there) and `needs:` it.

## Dependabot

```yaml
version: 2
updates:
  - package-ecosystem: maven             # dependencies, plugins and the wrapper's Maven
    directory: /
    schedule: { interval: weekly }
  - package-ecosystem: docker
    directories: [/tools/gitleaks, /tools/osv-scanner]   # the pinned digests
    schedule: { interval: weekly }
  - package-ecosystem: github-actions
    directory: /
    schedule: { interval: weekly }
```

Add the service's own Dockerfile directory to the `docker` entry and a `docker-compose` entry for a compose file if the project has them. Dependabot's `maven` ecosystem also bumps plugin versions and the Maven version in the wrapper properties.

## Optional jobs

- **SonarQube/SonarCloud** (needs an organisation and a `SONAR_TOKEN` secret): a job that `needs: verify`, takes `target/site/jacoco/jacoco.xml` as an artifact, checks out with `fetch-depth: 0`, and runs the scan with the Sonar Maven plugin pinned in the pom. It overlaps with Error Prone and PMD, so add it when the organisation already uses Sonar.
<!-- shared:semgrep-job -->
<!-- generated from shared/blocks/semgrep-job.md: edit it there, then run scripts/sync-shared.sh -->
- **Semgrep** (report-only; the free Community Edition, no account or token): a job that runs Semgrep from an image pinned by digest in `tools/semgrep/Dockerfile` (add a Dependabot `docker` entry for `/tools/semgrep`), with `semgrep scan --metrics=off --error --config p/default --config .semgrep/`. The step records the exit status and ends with `exit 0`, like any report-only job. Registry packs such as `p/default` are fetched at run time and change without a commit, so a finding can appear on an unchanged branch: that is why it starts report-only. What it adds over the linters in `check` is framework-aware security patterns (injection, SSRF, unsafe deserialisation) and custom rules: a rule from AGENTS.md's "rules lint cannot check" that has a clear code shape becomes a YAML rule in `.semgrep/`, shown failing on a deliberate violation like any gate. Community Edition checks one file at a time; following data across files is in Semgrep's paid platform. A project with no Sonar organisation, or past SonarCloud's free lines-of-code limit on a private repository, gets most of that value from this job and its linters.
<!-- /shared:semgrep-job -->
- **Dependency review** (`actions/dependency-review-action`, pinned by SHA) on pull requests: a useful extra that comments on new dependencies, never a replacement for `deps`, which also re-checks `main` and runs locally.
- **CodeQL** for Java, report-only or required as the team chooses.
- **Trivy** (report-only): the built image's OS packages, from the Trivy image pinned by digest. `deps` stays the blocking gate for Maven dependencies.
- **A Docker image** for the service: its own `image` job that builds it, on every PR, and a publish job gated as above.

## The secrets and deps jobs

`deps` needs no `fetch-depth`; like `secrets` it runs a container pinned by digest, so it needs only Docker, which the runner has, plus the JDK for the SBOM:

```yaml
  deps:
    runs-on: ubuntu-24.04
    timeout-minutes: 15
    steps:
      - uses: actions/checkout@<sha> # vX.Y.Z
        with:
          persist-credentials: false
      - uses: actions/setup-java@<sha> # vX.Y.Z
        with: { distribution: temurin, java-version: '25', cache: maven }
      - run: make deps
```

Run `deps` on a schedule too (`on: schedule`, weekly), so a new advisory against a dependency already on `main` is reported without a code change.
