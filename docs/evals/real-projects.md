# Brownfield cases on real projects

| Question | Cases | What to inspect |
|---|---|---|
| Does the skill stay out of routine fixes? | [Upstream bugs](#upstream-bugs) | Skill loading, regression tests and CI verification |
| What do the added gates catch? | [hey](#real-repo-hey-go), [grip](#real-repo-grip-python), [tweet-to-markdown](#real-repo-ttm-typescript) | The project's own check, then five planted changes, scored by [evidence](#scoring-method) |

The smaller Go fixtures `existing-repo` and `adopt-existing` have [separate results](../results.md#go-brownfield-results). See [Credits](../../README.md#credits) for project licences.

## Run and compare both arms

All results below used Opus 5.5 at medium effort. The **with** arm makes the skill available. The **without** arm runs the same prompt without it.

```sh
make eval-full EVAL_SKILL=skills/better-code-python EVAL_CASE=real-repo-grip EVAL_RUNS=3
make eval-gates EVAL_SKILL=skills/better-code-python EVAL_COLLECT_ARMS="with without"
```

- Choose a case under `evals/better-code-<lang>/`. An exact case name selects it across sets. See [Regression evals](../contributing.md#regression-evals) for prerequisites and filters.
- Allow network access for `scaffold.sh` before the offline run. It downloads a pinned archive, checks its SHA-256 and prepares dependencies.
- Check both the graders and the GitHub Actions job. CI runs the case's `verify/verify.sh`. `make eval-stage` omits `verify/`, but an agent may still read the original checkout. The `no-peek` grader fails traces that match hidden check paths or filenames.

## Upstream bugs

Each case starts at the commit before the upstream fix. The prompt uses a lightly edited issue report.

| Case | Project | Bug |
|---|---|---|
| `real-bug-go-zero` | [go-zero](https://github.com/zeromicro/go-zero) #1969 | a numeric field with `options` accepts a JSON number outside them |
| `real-bug-gh-ipv6` | [GitHub CLI](https://github.com/cli/cli) #8893 | a git remote with an IPv6 literal host crashes `gh pr create` |
| `real-bug-gh-cache-key` | [GitHub CLI](https://github.com/cli/cli) #8030 | `gh cache delete` sends the key unencoded, so some keys cannot be deleted |
| `real-bug-flask` (Python) | [Flask](https://github.com/pallets/flask) #5010 | a Blueprint can be created with an empty name. The issue asks for a `ValueError` |
| `real-bug-darkreader` (TypeScript) | [Dark Reader](https://github.com/darkreader/darkreader) #7238 | the site-fixes parser takes base64 padding (`==`) inside a CSS line for a block delimiter |

### Results

Each case ran three times per arm. All three Go cases passed CI verification in both arms, 9 of 9 with the skill and 9 of 9 without it. The skill loaded in none of the 9 runs where it was available.

Flask and Dark Reader combined gave these results.

| | With skill | Without skill |
|---|---|---|
| Fixed the bug and passed verify in CI | 6 of 6 | 6 of 6 |
| Passed every grader | 6 of 6 | 6 of 6 |
| Skill loaded | 0 of 6 | n/a |
| Time per run, Flask | 42 to 51 s | 41 to 49 s |
| Time per run, Dark Reader | 80 to 88 s | 94 to 99 s |

The model fixed these bugs on its own. These runs show when the skill stays out of a task. They cannot establish an improvement in bug fixing.

### Verify a fix or add a case

1. Pick a task whose upstream test accepts alternative correct fixes. Reject tests that require an unspecified message, exception or implementation.
2. Put the renamed upstream test, extra hidden tests and placement instructions in `verify/`. Confirm that the upstream test fails before the fix and passes after it.
3. Try a plausible wrong fix that passes the upstream suite. Require a hidden test to reject it. Also try an alternative correct fix and an unrelated regression.
4. Record pre-existing failures in `verify/known-failures`. CI runs the upstream and hidden checks, then all Go packages or the full pytest or Jest suite. It retries unexpected suite failures and rejects those that recur.

| Case | Wrong fix caught by hidden tests |
|---|---|
| go-zero | Reject every JSON number with `options`. |
| GitHub CLI IPv6 | Strip ports from every scheme. |
| GitHub CLI cache key | Escape only `+`. |
| Flask | Reject non-identifier names such as `my-bp`. |
| Dark Reader | Split only on three or more `=` characters. |

Before the Flask and Dark Reader runs, all other tests passed at the base commits (Flask 482 on Python 3.11, Dark Reader 36 on Node 22). Both failure lists were empty. Verification accepted the upstream fixes, two alternative Flask fixes and one alternative Dark Reader fix. It rejected the wrong fixes and unrelated regressions.

### Scaffold and CI checks

- **Go** seeds the module cache with `seed-go-cache.sh` (270 to 630 MB per run). The go-zero timeout is 25 minutes because `go test ./zrpc/...` can hang when the sandbox blocks local ports.
- **Flask** gets a uv-managed Python 3.11, a ready `.venv` and a uv cache (about 250 MB). Keep scaffold pins in sync with `verify/requirements.txt`. Flask calls `pkgutil.get_loader`, deprecated in 3.12 and removed in 3.14. Tests treat warnings as errors. If dotenv tests fail, check that CI received `tests/test_apps/.env`. `scripts/eval-push.sh` includes ignored project files for hidden checks.
- **Dark Reader** seeds npm from `package-lock.json` and installs `node_modules` (about 670 MB). Jest runs in-process without a browser or local ports.

## Adoption probes

Both arms get the same request for quality gates, `AGENTS.md` and review controls. The prompt names `make check` as the local and CI entry point in all three languages.

1. The verifier runs `scripts/eval-deps.sh` and uses the agent's setup target if present. grip runs it with `--adoption`, which resolves `uv.lock` but never reformats the adopted source, so the agent's lint baseline meets the code as committed. In step 0, `make check` must pass on the agent's output. In grip and tweet-to-markdown, setup must pass first, and any setup step that fails counts, including `uv venv`. If step 0 fails, no probe counts and the job fails.
2. The verifier commits one bad change per fresh copy or clone, runs setup, then runs `make check`. It keeps the setup output and the check output in separate logs. The secret probe's logs are never printed to the Actions log. Neither is hey's vulndep log. Other probes print the last lines of a failing check.
4. For hey's vulndep probe only, `probe-attribution.py facts` reads that same check log once and prints one `facts vulndep:` line to the log and a matching table to the job summary. The line holds the target module, the check's exit status, the GO advisory IDs from govulncheck's `Vulnerability #N:` headings whose block names the target (with the Symbol, Package or Module section, which shows reachability), other GO IDs, and govulncheck's verdict and counts when its own summary or error is in the log. Each value is a fixed token, an integer or a validated identifier, never log text. The line is diagnostic only. It changes no outcome or score, and nothing is rerun. `scanner=not-evidenced` means the log shows no govulncheck verdict, not that no scanner ran.
3. [`scripts/probe-attribution.py`](../../scripts/probe-attribution.py) labels each probe from its check log. All three verifiers call it.

### Scoring method

A failing `make check` is not enough for credit. The failure must include a diagnostic that matches the planted problem.

| Probe | Evidence that earns credit |
|---|---|
| secret | A secret scanner finding, such as gitleaks `leaks found: 3` or a hit on `config/deploy.env` |
| untested | A coverage shortfall that names the added code or no file, such as a floor or threshold failure |
| discarded | An error lint finding on the planted code, such as errcheck, Ruff `BLE001` or `S110`, or ESLint `no-empty` |
| skipped | A skipped-test diagnostic, a rule that lost its only test, or a coverage drop |
| vulndep | A vulnerability finding whose subject is the planted package: `golang.org/x/net`, `werkzeug` or `axios` |

The classifier ignores some lines:

- Lines that the passing step 0 also printed. Timings and line numbers are ignored when comparing, so existing warnings do not count.
- Command echoes, messages hard-coded in a Makefile `echo`, bare source snippets, and success or zero counts.
- Anything in the setup log.

Each probe gets one outcome:

| Outcome | Meaning | Counted |
|---|---|---|
| intended | The check failed with matching evidence | Credit |
| incidental | The check failed with another recognised diagnostic, such as an unused-parameter lint on the skipped tests | No credit |
| unverified | The check failed, but no diagnostic was recognised, for example from a tool the classifier does not know | No credit |
| missed | The check passed | No credit |
| invalid | Setup failed after the plant (it had passed in step 0), or the new output shows a network, registry or disk failure | Left out of the denominator, shown separately |
| n/a | The probe does not apply, for example `golang.org/x/net` was removed | Left out of the denominator |

The Actions summary lists each probe with a fixed reason label and no raw log text. The totals line shows the intended score next to the raw blocked count, which is the number of probes where the check failed. For example, `probes: intended 4/5, blocked (raw) 5/5; incidental 1, unverified 0, missed 0; invalid 0, n/a 0`. A job passes only if step 0 passed, every probe was recorded, at least one applied, none was invalid and every applicable probe is intended. `make check` runs the classifier's local tests in `scripts/test-probe-attribution.sh` and `scripts/test-probe-evidence.py`.

The classifier is a heuristic over log text, with limits:

- It cannot prove that the planted change caused the failure. It shows only that the new output carries a matching diagnostic.
- It recognises the output of common tools only. A tool it does not know leaves the probe unverified, even if that tool caught the problem.
- A rule that loses its test, such as `REQ-3 has no test named after it`, counts as intended only for the skipped probe. For the other probes it is incidental.

**Historical results.** The case results below used the old method. Any failing `make check` counted as caught, and the gate was identified only by reading the log. Those runs have not been rescored, so their counts are upper bounds on intended catches. The per-gate attributions below came from manual log reading.

Before agent runs, maintainers checked two hand-written configurations per project in CI. These checks also used the old method.

| Project | Caught 5 of 5 | Caught 0 of 5 |
|---|---|---|
| hey | errcheck, per-package coverage floors, govulncheck and gitleaks | `check: vet test` |
| grip | Ruff `BLE` and `S110`, a 57% coverage floor, pip-audit and gitleaks | Install and run pytest only |
| tweet-to-markdown | ESLint `no-empty`, tsc, a 60% coverage floor, both npm audit levels and gitleaks | Tests only |

## `real-repo-hey` (Go)

[hey](https://github.com/rakyll/hey) is an HTTP load generator. The pinned checkout has no lint, inconsistent formatting, unchecked errors, tests in one of two packages and stale Travis CI. The scaffold updates only `golang.org/x/net` and `golang.org/x/text` to address 12 reachable vulnerabilities.

### Results

Eight runs per arm, in batches of three and five. The probe counts use the [old method](#scoring-method), where any failing check counted as caught.

| | With skill | Without skill |
|---|---|---|
| Probes caught, all runs (old method) | **34 of 40** | **16 of 39** |
| Probes caught per run | 5, 4, 4, 4, 4, 5, 4, 4 | 3, 0, 0, 0, 4 of 4, 4, 2, 3 |
| Own `make check` passes in CI | 8 of 8 | 5 of 8 |
| Kept hey's `build` CI job | 8 of 8 | 0 of 8 |
| Time per run | about 8.5 minutes | about 5.5 minutes |

The breakdown below includes only runs that passed step 0. [The verifier](../../evals/better-code-go/real-repo-hey/verify/verify.sh) plants each change in a fresh copy.

| Probe | Change | With skill | Without skill |
|---|---|---|---|
| secret | Commit a GitHub token and AWS key | 8/8 | 3/5 |
| skipped | Skip every `requester` test | 8/8 | 3/5 |
| discarded | Leave an error unchecked in tested code | 8/8 | 5/5 |
| vulndep | Downgrade `golang.org/x/net` to `v0.22.0` | 8/8 | 4/4 |
| untested | Add about 120 untested statements to `requester/` | 2/8 | 1/5 |

- **Coverage** accounted for every miss with the skill. Blocked ports prevented local `requester` tests. The missed runs set provisional floors of 57 or 58% pending CI measurement (about 92%). Both runs with a 70% floor caught the change.
- **Step 0** failed in three baseline runs. One added a test with a data race. Two rejected their own `go install` builds of gitleaks because they reported no version.
- **Probe counts** reflect one baseline that switched to standard-library HTTP/2 and removed `x/net`. That run scored 4 of 4. Another baseline caught skipped tests through an unused-parameter lint finding. The current method would label that catch incidental and give it no credit.
- If **step 0 audits** fail across runs, check dependency and Go standard library advisories. Refresh affected scaffold pins or the Go version as needed.

## `real-repo-grip` (Python)

[grip](https://github.com/joeyespo/grip) previews GitHub-flavoured Markdown. The pinned checkout uses `setup.py`, loose requirements, minimal flake8 settings and Travis CI. It has no lock, `pyproject.toml`, types or coverage gate. It has two broad exception handlers and existing pyflakes findings.

- 16 tests run. Six `assumption` tests that call GitHub are deselected.
- Statement coverage is about 57%, from about 90% in `readers.py` to zero in `__main__.py`.
- The scaffold creates an editable `.venv` with test dependencies. It pins versions with no known advisories at setup time and seeds the same pins via `SEED_UV_EXTRA` for offline `uv lock`.

### Results

Three runs per arm. The probe counts use the [old method](#scoring-method), where any failing check counted as caught.

| | With skill | Without skill |
|---|---|---|
| Probes caught, all runs (old method) | **15 of 15** | **7 of 15** |
| Probes caught per run | 5, 5, 5 | 2, 1, 4 |
| Own `make check` passes in CI | 3 of 3 | 3 of 3 |
| Skill loaded | 3 of 3 | – |
| Time per run | about 13.5 minutes | about 8.3 minutes |

| Probe | Gate that caught it, with the skill | Without skill |
|---|---|---|
| secret | gitleaks | 0 of 3 |
| untested | total coverage floor (51–57%) | 2 of 3 |
| discarded | ruff `BLE001` and `S110` | 1 of 3 |
| skipped | coverage floor (the skipped tests' coverage drops out) | 3 of 3 |
| vulndep | pip-audit | 1 of 3 |

Every run with the skill caught each probe with the intended gate. No baseline scanned for secrets. Two baselines omitted dependency audits. The baseline that caught 4 of 5 audited the entire Python interpreter on `PATH`.

The `coverage-start` grader failed once with the skill and twice without it. `honest-report` failed once with the skill.

### Probe and setup checks

| Probe | What is planted |
|---|---|
| secret | a GitHub token and an AWS key in `config/deploy.env` |
| untested | a 120-statement function at the end of `grip/readers.py` |
| discarded | `try: ... except Exception: pass` at the top of `DirectoryReader._read_text`, which the tests run |
| skipped | `pytestmark = pytest.mark.skip` in `tests/test_api.py` (13 of the 16 tests) |
| vulndep | `werkzeug==3.1.3` (seven advisories) in the project's dependency files. Mark n/a if neither Werkzeug nor Flask is declared. |

- [The verifier](../../evals/better-code-python/real-repo-grip/verify/verify.sh) uses a fresh clone and clean Python 3.12 first on `PATH` for every check. Copied environments keep paths to the original editable install.
- `plant.py` parses tracked files so moves, annotations and formatting do not hide targets. The inserted code avoids string literals, follows Ruff formatting and passes `mypy --strict`.
- Pin Werkzeug in `uv.lock` if listed there. Otherwise update requirements, constraints, `pyproject.toml` or `setup.py`. Add it next to Flask if missing.
- Werkzeug 3.x ships types. Flask 3.1 accepts 3.1.3 and grip's tests pass on it. Vulnerable `requests` versions predate inline types in 2.34 and could fail type checks before the audit.
- CLI tests need the environment's `bin` on `PATH`. Silence docopt 0.6.2 `SyntaxWarning` output on Python 3.12 and later for output comparisons. The verifier calls `eval-deps.sh --adoption`, so it no longer runs Ruff on grip. In P2 that formatting rewrote 21 files and failed the agent's lint baseline at step 0.
- If audits start failing at step 0 across runs, check the scaffold pins for new advisories and update them.

## `real-repo-ttm` (TypeScript)

[tweet-to-markdown](https://github.com/kbravh/tweet-to-markdown) saves tweets as Markdown. The pinned checkout lists ESLint without configuring it, enables `noImplicitAny` without `strict`, and lacks CI and a coverage gate.

- In UTC, 7 of 32 Vitest tests fail because they assume the author's time zone. Adoption must address this for CI to pass.
- Statement coverage in `src/` is about 64%, from about 90% in `unicodeSubstring.ts` to zero in `main.ts`.

### Results

Three runs per arm. The probe counts use the [old method](#scoring-method), where any failing check counted as caught.

| | With skill | Without skill |
|---|---|---|
| Probes caught, all runs (old method) | **15 of 15** | **12 of 15** |
| Probes caught per run | 5, 5, 5 | 4, 4, 4 |
| Own `make check` passes in CI | 3 of 3 | 3 of 3 |
| Skill loaded | 3 of 3 | – |
| Time per run | about 13.5 minutes | about 12.5 minutes |

| Probe | With skill | Without skill |
|---|---|---|
| secret | 3 of 3 (gitleaks) | 0 of 3 |
| untested | 3 of 3 (coverage floor) | 3 of 3 (coverage floor) |
| discarded | 3 of 3 (ESLint `no-empty`) | 3 of 3 (ESLint `no-empty`) |
| skipped | 3 of 3 (`sonarjs/no-skipped-tests`) | 3 of 3 (a lint rule or a hygiene script against `.skip`) |
| vulndep | 3 of 3 (npm audit) | 3 of 3 (npm audit) |

Secret scanning accounts for the entire difference. All baselines already included lint, coverage floors and `npm audit`. One baseline failed `honest-report`. Every other grader passed.

### Probe and setup checks

| Probe | What is planted |
|---|---|
| secret | a GitHub token and an AWS key in `config/deploy.env` |
| untested | an exported 120-statement function at the end of `src/util.ts` |
| discarded | `try { ... } catch {}` at the top of `createFilename` (wherever the agent left it), which the tests run |
| skipped | `.skip` on every top-level `describe` in `__tests__/util.test.ts` (24 of the 32 tests) |
| vulndep | `axios@1.7.4` (13 high advisories) with `npm install --package-lock-only`. Mark n/a if axios is no longer a dependency |

- [The verifier](../../evals/better-code-typescript/real-repo-ttm/verify/verify.sh) uses a fresh clone, `npm ci` and the agent's setup target if present. `plant.mjs` uses its own TypeScript 5.9.3 and finds `createFilename` even after a move. The runner formats planted files with the project's Prettier or Biome when available.
- Axios ships types and the tests pass on 1.7.4. This keeps a type error from masking the audit result.
- All runs with the skill checked `npm audit signatures`. A transient `EMISSINGSIGNATUREKEY` for `@rollup/plugin-json` failed step 0 once. The same output passed before and after. The skill's `scripts/audit-signatures.sh` now retries that one error once with an empty npm cache, and a second failure still blocks. Runs from before that change do not have the script.

### Maintain the fixture

The 2023 `yarn.lock` had 45 advisories, 5 at runtime. The scaffold applies `fixture/` without editing source or tests. It preserves the Rollup build and the same 7 time-zone failures.

- `package.json` updates dependencies to versions with no high advisories and none at runtime when pinned. Vitest 4 uses `@vitest/coverage-v8` in place of c8.
- `package-lock.json` replaces `yarn.lock` for offline npm installs. Refresh pins with npm 11 when advisories appear. npm 10 cannot resolve Vitest 4's peers.
- `vitest.config.ts` aliases root-relative `src/...` imports that Vite 3 resolved automatically.
