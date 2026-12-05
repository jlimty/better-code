# CI/CD details for better-code-python

Your usual workflow is a good base: `make` targets per job, actions pinned to commit SHAs, `permissions: contents: read`, `persist-credentials: false`, job timeouts, a weekly schedule. Add the pieces below.

## Required checks

Put a comment at the top of the workflow naming the required checks, and keep their job ids stable (a job id is its check name when the job has no `name:`):

```yaml
# Required checks on main (branch protection and the deploy wait on these):
# lint, typecheck, test, test-race, audit, secrets, rules. Do not rename them or add `name:` to them.
# Report-only jobs (never block): mutation, sbom, e2e.
```

## A gate job

Every gate job has the same setup; only the `make` target changes. Jobs that need a database get a `services:` block.

```yaml
  lint:
    runs-on: ubuntu-24.04
    timeout-minutes: 10
    steps:
      - uses: actions/checkout@<sha> # vX.Y.Z
        with:
          persist-credentials: false
      - uses: astral-sh/setup-uv@<sha> # vX.Y.Z
        with:
          version: "0.11.32"        # the same as required-version in pyproject.toml
          enable-cache: true
      - run: make install           # uv sync --locked: every file checked against uv.lock
      - run: make lint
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
      # gitleaks runs as the image pinned by digest in tools/gitleaks/Dockerfile:
      # no release download, and the digest is the checksum.
      - run: make secrets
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
      - uses: astral-sh/setup-uv@<sha> # vX.Y.Z
        with:
          version: "0.11.32"
          enable-cache: true
      - run: make install
      - run: make rules
```

Add `rules` to the deploy or publish job's `needs:` list.

## Report-only job pattern

<!-- shared:report-only-principle -->
<!-- generated from shared/blocks/report-only-principle.md: edit it there, then run scripts/sync-shared.sh -->
A report-only job must end as success whatever happens inside it, or it blocks merges and deploys like a required gate. Each step that can fail gets `continue-on-error`, and a final step writes the outcome to the step summary and exits 0. Never report a failed run as a score.
<!-- /shared:report-only-principle -->

```yaml
  mutation:
    runs-on: ubuntu-24.04
    timeout-minutes: 30
    steps:
      - uses: actions/checkout@<sha> # vX.Y.Z
        with:
          persist-credentials: false
      - uses: astral-sh/setup-uv@<sha> # vX.Y.Z
        with:
          version: "0.11.32"
      - run: make install
      - name: Mutation report
        run: |
          status=0
          make mutation > "$RUNNER_TEMP/mutation.txt" 2>&1 || status=$?
          cat "$RUNNER_TEMP/mutation.txt"
          {
            echo "## Mutation report (report-only)"
            if [ "$status" -eq 0 ] && grep -qE '^ +[0-9]+ (killed|survived)' "$RUNNER_TEMP/mutation.txt"; then
              echo '```'
              grep -E '^ +[0-9]+ [a-z ]+$|: survived$' "$RUNNER_TEMP/mutation.txt"
              echo '```'
            else
              echo "**The mutation run failed (exit $status), so there is no score.**"
              echo '```'; tail -n 20 "$RUNNER_TEMP/mutation.txt"; echo '```'
              echo "::warning::mutation run failed"
            fi
          } >> "$GITHUB_STEP_SUMMARY"
          exit 0   # report only: never fail the job
```

Give it the same `services:` block as `test` if the tests need a database. Only a setup failure (checkout, setup-uv), a cancellation or the timeout can then fail it. Promote a report-only job to a required check once it has been stable, and say so in the workflow header.

## Deploy gating

<!-- shared:deploy-gating -->
<!-- generated from shared/blocks/deploy-gating.md: edit it there, then run scripts/sync-shared.sh -->
Deploy only from `main` and only after every required check has passed:

- **A platform that watches the repo** (Render, Railway, Fly with GitHub integration): turn on its "wait for checks" setting, for example Render's `autoDeployTrigger: checksPass` in `render.yaml`. Report-only jobs must exit 0 for this to work.
- **A deploy job in the same workflow**: `needs:` every required job, `if: github.ref == 'refs/heads/main' && github.event_name == 'push'`, and a GitHub `environment:` with protection rules for production.
- Secrets for the deploy live in the platform or the GitHub environment, declared without values in the repo (for example `sync: false` in `render.yaml`).
<!-- /shared:deploy-gating -->

Publishing an image to a registry counts as a deploy: the publish job `needs:` every required job, not only the tests.

## Dependabot

```yaml
version: 2
updates:
  - package-ecosystem: uv
    directory: /
    schedule: { interval: weekly }
  - package-ecosystem: docker
    directory: /tools/gitleaks     # the pinned gitleaks digest
    schedule: { interval: weekly }
  - package-ecosystem: github-actions
    directory: /
    schedule: { interval: weekly }
```

Add a `docker` entry for the service's own Dockerfile and a `docker-compose` entry for a compose file if the project has them.

## Optional jobs

- **SonarQube/SonarCloud** (needs an organisation and a `SONAR_TOKEN` secret): a job that `needs: test`, downloads `coverage.xml` as an artifact (`pytest --cov-report=xml`), checks out with `fetch-depth: 0`, and runs the scan action pinned to a SHA. It overlaps with ruff, so add it when the organisation already uses Sonar.
- **Trivy and an SBOM** (report-only): run the Trivy image pinned by digest, generate a CycloneDX SBOM as an artifact, and scan for vulnerabilities and licences into the step summary. pip-audit stays the blocking vulnerability gate.
- **Browser tests** (report-only until stable): same report-only pattern; install the browser through the test library's own CLI (`uv run playwright install --with-deps chromium`) so the driver matches the package version.
