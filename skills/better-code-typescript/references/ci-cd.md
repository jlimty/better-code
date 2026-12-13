# CI/CD details for better-code-typescript

Your usual workflow is a good base: `npm run` scripts per job, actions pinned to commit SHAs, `permissions: contents: read`, `persist-credentials: false`, job timeouts, a weekly schedule. Add the pieces below.

## Required checks

Put a comment at the top of the workflow naming the required checks, and keep their job ids stable (a job id is its check name when the job has no `name:`):

```yaml
# Required checks on main (branch protection and the deploy wait on these):
# format, lint, typecheck, test, test-race, audit, secrets, rules. Do not rename them or add `name:` to them.
# (test-race only when the project has the gate: see SKILL.md.)
# Report-only jobs (never block): mutation, sbom, e2e.
```

A single aggregate job ("CI OK") that `needs:` the others is fine as an extra, but it does not replace one job per gate: the required check has to say which gate failed.

## A gate job

Every gate job has the same setup; only the script changes. Jobs that need a database get a `services:` block.

```yaml
  lint:
    runs-on: ubuntu-24.04
    timeout-minutes: 10
    steps:
      - uses: actions/checkout@<sha> # vX.Y.Z
        with:
          persist-credentials: false
      - uses: actions/setup-node@<sha> # vX.Y.Z
        with:
          node-version-file: .nvmrc   # the same Node as local and the image
          cache: npm
      - run: npm ci                   # every package checked against package-lock.json
      - run: npm run lint
```

## Database jobs

`test`, `test-race` and `mutation` run against the real engine:

```yaml
  test-race:
    runs-on: ubuntu-24.04
    timeout-minutes: 15
    services:
      postgres:
        image: postgres:18@sha256:<digest>
        env:
          POSTGRES_PASSWORD: postgres
        ports:
          - 5432:5432
        options: >-
          --health-cmd "pg_isready --username postgres"
          --health-interval 2s
          --health-timeout 2s
          --health-retries 30
    env:
      DATABASE_URL: postgres://postgres:postgres@localhost:5432/postgres
    steps:
      # checkout, setup-node, npm ci as above
      - run: npm run test:race
```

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
      # scripts/secrets.sh downloads the gitleaks release pinned in
      # tools/gitleaks/checksums.txt and checks its SHA-256. No Docker, no npm ci.
      - run: npm run secrets
```

## Rules job

```yaml
  rules:                          # no `needs:`: it uses nothing another job made
    runs-on: ubuntu-24.04
    timeout-minutes: 10
    steps:
      - uses: actions/checkout@<sha> # vX.Y.Z
        with:
          persist-credentials: false
      - uses: actions/setup-node@<sha> # vX.Y.Z
        with:
          node-version-file: .nvmrc
          cache: npm
      - run: npm ci
      - run: npm run rules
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
    timeout-minutes: 30
    steps:
      - uses: actions/checkout@<sha> # vX.Y.Z
        with:
          persist-credentials: false
      - uses: actions/setup-node@<sha> # vX.Y.Z
        with:
          node-version-file: .nvmrc
          cache: npm
      - run: npm ci
      - name: Mutation report
        run: |
          status=0
          npm run mutation > "$RUNNER_TEMP/mutation.txt" 2>&1 || status=$?
          cat "$RUNNER_TEMP/mutation.txt"
          {
            echo "## Mutation report (report-only)"
            if [ "$status" -eq 0 ] && grep -q '^score: ' "$RUNNER_TEMP/mutation.txt"; then
              echo '```'
              sed -n '/^ *[0-9][0-9]* [A-Z]/p; /^score: /,$p' "$RUNNER_TEMP/mutation.txt"
              echo '```'
            else
              failed=1
              echo "**The mutation run failed (exit $status), so there is no score.**"
              echo '```'; tail -n 20 "$RUNNER_TEMP/mutation.txt"; echo '```'
            fi
          } >> "$GITHUB_STEP_SUMMARY"
          # Workflow commands are read from stdout, not from the summary file.
          [ -z "${failed:-}" ] || echo "::warning::mutation run failed"
          exit 0   # report only: never fail the job
```

Give it the same `services:` block and `DATABASE_URL` as `test` if the tests need a database. Only a setup failure (checkout, setup-node, `npm ci`), a cancellation or the timeout can then fail it. Promote a report-only job to a required check once it has been stable: say so in the workflow header, and end the step with the recorded status (`exit 1` when `failed` is set, otherwise `exit "$status"`) instead of `exit 0`.

## Deploy gating

<!-- shared:deploy-gating -->
<!-- generated from shared/blocks/deploy-gating.md: edit it there, then run scripts/sync-shared.sh -->
Deploy only from `main` and only after every required check has passed:

- **A platform that watches the repo** (Render, Railway, Fly with GitHub integration): turn on its "wait for checks" setting, for example Render's `autoDeployTrigger: checksPass` in `render.yaml`. Report-only jobs must exit 0 for this to work.
- **A deploy job in the same workflow**: `needs:` every required job, `if: github.ref == 'refs/heads/main' && github.event_name == 'push'`, and a GitHub `environment:` with protection rules for production.
- **No deploy yet, or only a stub script**: no deploy job. A comment in the workflow says so, and that a future deploy job must `needs:` every required job and run only on pushes to `main`.
- Secrets for the deploy live in the platform or the GitHub environment, declared without values in the repo (for example `sync: false` in `render.yaml`).
<!-- /shared:deploy-gating -->

Publishing an image to a registry counts as a deploy: the publish job `needs:` every required job, not only the tests. A release workflow that calls the CI workflow (`workflow_call`) and `needs:` it gates on every job in it, which works as long as every gate is a job there.

## Dependabot

```yaml
version: 2
updates:
  - package-ecosystem: npm
    directory: /
    schedule: { interval: weekly }
    cooldown: { default-days: 7 }
    ignore:
      # TypeScript 7 drops typescript-eslint's type-aware rules (8.58.0 and later support <6.1).
      # Remove this once typescript-eslint supports 7; see docs/adr.
      - dependency-name: typescript
        update-types: ["version-update:semver-major"]
  - package-ecosystem: github-actions
    directory: /
    schedule: { interval: weekly }
```

Add a `docker` entry for the service's own Dockerfile and a `docker-compose` entry for a compose file if the project has them. Pin their base images by digest too (`node:24-slim@sha256:…`), so Dependabot updates the digest with the tag.

## Optional jobs

- **SonarQube/SonarCloud** (needs an organisation and a `SONAR_TOKEN` secret): a job that `needs: test`, downloads `coverage/lcov.info` as an artifact (add `lcov` to Vitest's coverage reporters), checks out with `fetch-depth: 0`, and runs the scan action pinned to a SHA. `eslint-plugin-sonarjs` already runs most of its rules in `lint`, so add it when the organisation already uses Sonar.
<!-- shared:semgrep-job -->
<!-- generated from shared/blocks/semgrep-job.md: edit it there, then run scripts/sync-shared.sh -->
- **Semgrep** (report-only; the free Community Edition, no account or token): a job that installs Semgrep on the runner, with no image to build or pull: `tools/semgrep/requirements.txt` holds one line, `semgrep==<version>` (read the current one from [PyPI](https://pypi.org/project/semgrep/); it needs Python 3.10 or later), the job sets up Python with `actions/setup-python` pinned to a SHA and runs `python3 -m pip install -r tools/semgrep/requirements.txt`, and a Dependabot `pip` entry for `/tools/semgrep` keeps the version current. The pin is a version, not a checksum, which is one more reason the job stays report-only. It runs `semgrep scan --metrics=off --error --config p/default --config .semgrep/`. The step records the exit status and ends with `exit 0`, like any report-only job. Registry packs such as `p/default` are fetched at run time and change without a commit, so a finding can appear on an unchanged branch: that is why it starts report-only. What it adds over the linters in `check` is framework-aware security patterns (injection, SSRF, unsafe deserialisation) and custom rules: a rule from AGENTS.md's "rules lint cannot check" that has a clear code shape becomes a YAML rule in `.semgrep/`, shown failing on a deliberate violation like any gate. Community Edition checks one file at a time; following data across files is in Semgrep's paid platform. A project with no Sonar organisation, or past SonarCloud's free lines-of-code limit on a private repository, gets most of that value from this job and its linters.
<!-- /shared:semgrep-job -->
- **Trivy and an SBOM** (report-only): install the Trivy release binary with `aquasecurity/setup-trivy`, pinned to a commit SHA and given an exact `version:` (no image to pull), generate a CycloneDX SBOM as an artifact (`npm sbom --sbom-format cyclonedx`), and scan for vulnerabilities and licences into the step summary (`trivy fs --scanners vuln,license .`). `npm audit` stays the blocking vulnerability gate.
- **Browser tests** (report-only until stable): same report-only pattern; install the browser through the test library's own CLI (`npx playwright install --with-deps chromium`) so the driver matches the package version.
