# Optional CI jobs

Add a job from here only when the user asks for it or the project's situation calls for it (SKILL.md says which). Each report-only job follows the report-only pattern in [ci-cd.md](ci-cd.md#report-only-job-pattern).

- **SonarQube Server or SonarQube Cloud** (needs an organisation and a `SONAR_TOKEN` secret): a job that `needs: test`, downloads `coverage.xml` as an artifact (`pytest --cov-report=xml`), checks out with `fetch-depth: 0`, and runs the scan action pinned to a SHA. It overlaps with ruff, so add it when the organisation already uses Sonar.
<!-- shared:semgrep-job -->
<!-- generated from shared/blocks/semgrep-job.md: edit it there, then run scripts/sync-shared.sh -->
- **Semgrep** (report-only; the free Community Edition, no account or token): framework-aware security patterns (injection, SSRF, unsafe deserialisation) and custom rules. `tools/semgrep/requirements.txt` holds one line, `semgrep==<version>` (read the current one from [PyPI](https://pypi.org/project/semgrep/); it needs Python 3.10 or later). The job sets up Python with `actions/setup-python` pinned to a SHA, runs `python3 -m pip install -r tools/semgrep/requirements.txt`, then `semgrep scan --metrics=off --error --config p/default --config .semgrep/`. A Dependabot `pip` entry for `/tools/semgrep` keeps the version current. It stays report-only because registry packs such as `p/default` change without a commit, so a finding can appear on an unchanged branch, and because the pin is a version, not a checksum. A rule from AGENTS.md's "rules lint cannot check" that has a clear code shape becomes a YAML rule in `.semgrep/`, shown failing on a deliberate violation like any gate. Community Edition checks one file at a time.
<!-- /shared:semgrep-job -->
- **Trivy and an SBOM** (report-only): run the Trivy image pinned by digest, generate a CycloneDX SBOM as an artifact, and scan for vulnerabilities and licences into the step summary. pip-audit stays the blocking vulnerability gate.
- **Browser tests** (report-only until stable): install the browser through the test library's own CLI (`uv run playwright install --with-deps chromium`) so the driver matches the package version.
