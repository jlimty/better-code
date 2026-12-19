# CI/CD details for better-code-typescript

Start from your usual workflow: `npm run` scripts per job, actions pinned to commit SHAs, `permissions: contents: read`, `persist-credentials: false`, job timeouts, a weekly schedule. Add the pieces below.

## Required checks

Put a comment at the top of the workflow naming the required checks, and keep their job ids stable (a job id is its check name when the job has no `name:`):

```yaml
# Required checks on main (branch protection and the deploy wait on these):
# format, lint, typecheck, test, test-race, test-server, audit, secrets, rules. Do not rename them or add `name:` to them.
# (test-race and test-server only when the project has the gate: see SKILL.md.)
# Report-only jobs (never block): mutation, sbom, e2e.
```

A single aggregate job ("CI OK") that `needs:` the others is fine as an extra, but it does not replace one job per gate: the required check has to say which gate failed.

## A gate job

Every gate job has the same setup; only the script changes. Jobs that need a database get a `services:` block ([database.md](database.md#the-ci-job)).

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

The `rules` job is the same with no `needs:`, since it uses nothing another job made. Add it to the deploy or publish job's `needs:` list like every other gate.

## Diff coverage on adoption

When [adoption adds diff coverage](adoption.md#coverage-on-changed-code), keep it in the existing required `test` job. Set `fetch-depth: 0` alongside `persist-credentials: false` on **that job's** checkout. A full checkout in `secrets` alone does not fetch the base for `test`.

On a GitHub pull request the script compares the merge base of `origin/$GITHUB_BASE_REF` and `HEAD` to the tested commit, and ignores `COVERAGE_DIFF_BASE`. Missing history fails the job. Check that the job runs on pull requests. Where it does not, adding a `pull_request` trigger is a [decision that is the user's](adoption.md#decisions-that-are-the-users). Until it is made, the diff check never runs in CI. On another CI system, fetch the target branch and history, and set `COVERAGE_DIFF_BASE` to its ref or SHA on merge requests. With `CI=true` and no PR base, pushes and schedules skip the diff check. The full suite, global floors and critical-module checks still run.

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

## Report-only job pattern

<!-- shared:report-only-principle -->
A report-only job ends as success whatever its tool finds. The step that runs the tool keeps the exit status in a variable instead of failing, writes the outcome to the step summary and ends with `exit 0`; a step that is an action gets `continue-on-error: true`. Setup steps (checkout, installing the toolchain) can still fail the job: that is a broken workflow, not a report. Never report a failed run as a score.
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

Add a `docker` entry for the service's own Dockerfile and a `docker-compose` entry for a compose file if the project has them. Pin their base images by digest too (`node:26-slim@sha256:…`), so Dependabot updates the digest with the tag.
