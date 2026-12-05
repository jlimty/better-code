# CI/CD details for better-code-go

Your usual workflow is a good base: `make` targets per job, actions pinned to commit SHAs, `permissions: contents: read`, `persist-credentials: false`, job timeouts, a weekly schedule. Add the pieces below.

## Required checks

Put a comment at the top of the workflow naming the required checks, and keep their job ids stable (a job id is its check name when the job has no `name:`):

```yaml
# Required checks on main (branch protection and the deploy wait on these):
# lint, test, vuln, secrets, rules. Do not rename them or add `name:` to them.
# Report-only jobs (never block): mutation, sbom, e2e.
```

## Secrets job

```yaml
  secrets:
    runs-on: ubuntu-latest
    steps:
      - uses: actions/checkout@<sha> # vX.Y.Z
        with:
          fetch-depth: 0            # the whole history, which gitleaks scans
          persist-credentials: false
      # gitleaks is built from tools/gitleaks/go.mod through the module proxy
      # and checked against its go.sum: no release download.
      - uses: actions/setup-go@<sha> # vX.Y.Z
        with:
          go-version-file: go.mod
          cache-dependency-path: tools/gitleaks/go.sum
      - run: make secrets
```

## Rules job

```yaml
  rules:                          # no `needs:`: it uses nothing another job made
    runs-on: ubuntu-latest
    timeout-minutes: 10
    steps:
      - uses: actions/checkout@<sha> # vX.Y.Z
        with:
          persist-credentials: false
      - uses: actions/setup-go@<sha> # vX.Y.Z
        with:
          go-version-file: go.mod
      - run: make rules
```

Add `rules` to the deploy job's `needs:` list.

## Report-only job pattern

<!-- shared:report-only-principle -->
<!-- generated from shared/blocks/report-only-principle.md: edit it there, then run scripts/sync-shared.sh -->
A report-only job must end as success whatever happens inside it, or it blocks merges and deploys like a required gate. Each step that can fail gets `continue-on-error`, and a final step writes the outcome to the step summary and exits 0. Never report a failed run as a score.
<!-- /shared:report-only-principle -->

```yaml
  mutation:
    runs-on: ubuntu-latest
    timeout-minutes: 20
    steps:
      - uses: actions/checkout@<sha> # vX.Y.Z
        with:
          persist-credentials: false
      - uses: actions/setup-go@<sha> # vX.Y.Z
        with:
          go-version-file: go.mod
      - name: Mutation report
        run: |
          status=0
          make mutation > "$RUNNER_TEMP/mutation.txt" 2>&1 || status=$?
          cat "$RUNNER_TEMP/mutation.txt"
          {
            echo "## Mutation report (report-only)"
            if [ "$status" -eq 0 ] && grep -q 'Test efficacy' "$RUNNER_TEMP/mutation.txt"; then
              echo '```'
              grep -E '^(Killed|Timed out|Test efficacy|Mutator coverage)' "$RUNNER_TEMP/mutation.txt"
              echo '```'
            else
              echo "**The mutation run failed (exit $status), so there is no score.**"
              echo '```'; tail -n 20 "$RUNNER_TEMP/mutation.txt"; echo '```'
              echo "::warning::mutation run failed"
            fi
          } >> "$GITHUB_STEP_SUMMARY"
          exit 0   # report only: never fail the job
```

Only a setup failure (checkout, setup-go), a cancellation or the timeout can then fail it. Promote a report-only job to a required check once it has been stable, and say so in the workflow header.

## Deploy gating

<!-- shared:deploy-gating -->
<!-- generated from shared/blocks/deploy-gating.md: edit it there, then run scripts/sync-shared.sh -->
Deploy only from `main` and only after every required check has passed:

- **A platform that watches the repo** (Render, Railway, Fly with GitHub integration): turn on its "wait for checks" setting, for example Render's `autoDeployTrigger: checksPass` in `render.yaml`. Report-only jobs must exit 0 for this to work.
- **A deploy job in the same workflow**: `needs:` every required job, `if: github.ref == 'refs/heads/main' && github.event_name == 'push'`, and a GitHub `environment:` with protection rules for production.
- Secrets for the deploy live in the platform or the GitHub environment, declared without values in the repo (for example `sync: false` in `render.yaml`).
<!-- /shared:deploy-gating -->

## Dependabot

```yaml
version: 2
updates:
  - package-ecosystem: gomod
    directory: /
    schedule: { interval: weekly }
  - package-ecosystem: gomod
    directories: ["/tools/*"]     # every pinned tool module
    schedule: { interval: weekly }
  - package-ecosystem: github-actions
    directory: /
    schedule: { interval: weekly }
```

## Optional jobs

- **SonarQube/SonarCloud** (needs an organisation and a `SONAR_TOKEN` secret): a job that `needs: test`, downloads the coverage profile as an artifact, checks out with `fetch-depth: 0`, and runs the scan action pinned to a SHA. Its quality gate adds coverage on new code and rules for workflow files. It overlaps with golangci-lint, so add it when the organisation already uses Sonar.
- **Trivy and an SBOM** (report-only): build Trivy from its own `tools/trivy/go.mod` (its dependency tree is large), generate a CycloneDX SBOM as an artifact, and scan for vulnerabilities and licences into the step summary. Skip `tools/` in both commands. govulncheck stays the blocking vulnerability gate because it reports only vulnerabilities the code can reach.
- **Browser tests** (report-only until stable): same report-only pattern; install the browser through the test library's own CLI so the driver matches the module version.
