# CI/CD details for better-code-go

Your usual workflow is a good base: `make` targets per job, actions pinned to commit SHAs, `permissions: contents: read`, `persist-credentials: false`, job timeouts, a weekly schedule. Add the pieces below.

## Required checks

Put a comment at the top of the workflow naming the required checks, and keep their job ids stable (a job id is its check name when the job has no `name:`):

```yaml
# Required checks on main (branch protection and the deploy wait on these):
# fmt, lint, test, vuln, secrets, rules. Do not rename them or add `name:` to them.
# Report-only jobs (never block): mutation, sbom, e2e.
```

## Secrets job

```yaml
  secrets:
    runs-on: ubuntu-24.04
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
    runs-on: ubuntu-24.04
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
A report-only job ends as success whatever its tool finds. The step that runs the tool keeps the exit status in a variable instead of failing, writes the outcome to the step summary and ends with `exit 0`; a step that is an action gets `continue-on-error: true`. Setup steps (checkout, installing the toolchain) can still fail the job: that is a broken workflow, not a report. Never report a failed run as a score.
<!-- /shared:report-only-principle -->

```yaml
  mutation:
    runs-on: ubuntu-24.04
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
              failed=1
              echo "**The mutation run failed (exit $status), so there is no score.**"
              echo '```'; tail -n 20 "$RUNNER_TEMP/mutation.txt"; echo '```'
            fi
          } >> "$GITHUB_STEP_SUMMARY"
          # Workflow commands are read from stdout, not from the summary file.
          [ -z "${failed:-}" ] || echo "::warning::mutation run failed"
          exit 0   # report only: never fail the job
```

Only a setup failure (checkout, setup-go), a cancellation or the timeout can then fail it. Promote a report-only job to a required check once it has been stable: say so in the workflow header, and end the step with the recorded status (`exit 1` when `failed` is set, otherwise `exit "$status"`) instead of `exit 0`.

## Deploy gating

<!-- shared:deploy-gating -->
<!-- generated from shared/blocks/deploy-gating.md: edit it there, then run scripts/sync-shared.sh -->
Deploy only from `main` and only after every required check has passed:

- **A platform that watches the repo** (Render, Railway, Fly with GitHub integration): turn on its "wait for checks" setting, for example Render's `autoDeployTrigger: checksPass` in `render.yaml`. Report-only jobs must exit 0 for this to work.
- **A deploy job in the same workflow**: `needs:` every required job, `if: github.ref == 'refs/heads/main' && github.event_name == 'push'`, and a GitHub `environment:` with protection rules for production.
- **No deploy yet, or only a stub script**: no deploy job. A comment in the workflow says so, and that a future deploy job must `needs:` every required job and run only on pushes to `main`.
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

Dependabot's support for Go `tool` dependencies is an open request (dependabot-core issue 12050, open on 14 December 2026), and `go get -tool` marks every line of a tool module `// indirect`. If no update pull request arrives for a `tools/` module, update it by hand: `go get -tool <path>@latest` in that module, then `make check`.
