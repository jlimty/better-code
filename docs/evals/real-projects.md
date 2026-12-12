# Brownfield cases on real projects

The `real-bug-*` and `real-repo-*` cases run on real open-source projects instead of repositories written for the eval, so their bugs and gaps are not the ones we planted. How to run them is in [Contributing](../contributing.md#regression-evals); the projects' licences are under [Credits](../../README.md#credits).

`existing-repo` and `adopt-existing` run on small repositories written for the eval, so their bugs and gaps are the ones we expected. The `real-bug-*` cases are real bugs, each at the commit before its upstream fix:

| Case | Project | Bug |
|---|---|---|
| `real-bug-go-zero` | [go-zero](https://github.com/zeromicro/go-zero) #1969 | a numeric field with `options` accepts a JSON number outside them |
| `real-bug-gh-ipv6` | [GitHub CLI](https://github.com/cli/cli) #8893 | a git remote with an IPv6 literal host crashes `gh pr create` |
| `real-bug-gh-cache-key` | [GitHub CLI](https://github.com/cli/cli) #8030 | `gh cache delete` sends the key unencoded, so some keys cannot be deleted |
| `real-bug-flask` (Python) | [Flask](https://github.com/pallets/flask) #5010 | a Blueprint can be created with an empty name; the issue asks for a `ValueError` |
| `real-bug-darkreader` (TypeScript) | [Dark Reader](https://github.com/darkreader/darkreader) #7238 | the site-fixes parser takes base64 padding (`==`) inside a CSS line for a block delimiter |

The Go cases are in `evals/better-code-go/`, `real-bug-flask` in `evals/better-code-python/` and `real-bug-darkreader` in `evals/better-code-typescript/`. Each scaffold downloads that commit (checked against a SHA-256) and seeds the language's cache, so these cases need network before the agent starts:

- **Go:** the module cache (`seed-go-cache.sh`, 270 to 630 MB a run).
- **Flask:** a ready `.venv` on Python 3.11, with the pins in `verify/requirements.txt`, plus the uv cache (about 250 MB a run). Flask at that commit calls `pkgutil.get_loader`, which Python 3.12 deprecates (its tests turn warnings into errors) and 3.14 removes, so the scaffold installs a uv-managed 3.11 in the run's own home.
- **Dark Reader:** the npm cache, seeded from its `package-lock.json`, and `node_modules` installed from it (about 670 MB a run). Its Jest suite runs in-process, with no browser and no ports. The prompt is the issue's report, lightly edited. Whether the fix is right is graded in CI, not by graders we wrote: each case's `verify/` folder holds upstream's test from the fix (renamed so it cannot clash with the agent's), hidden tests, and `verify.sh` (the same in every case of one language), which `make eval-gates` runs in place of the check command. The hidden tests cover what upstream's test leaves open: in each case a plausible wrong fix (rejecting every JSON number with options, escaping only `+`, stripping ports from every scheme, rejecting Blueprint names that are not Python identifiers such as `my-bp`, splitting only on three or more `=`) passes upstream's test and every other upstream test, and fails the hidden ones. A correct fix that differs from upstream's passes. `verify.sh` also runs every package's tests (the whole pytest or Jest suite for Flask and Dark Reader) and fails on any failure not already there before the fix (`verify/known-failures`). `make eval-stage` drops `verify/` from the staged cases so the agent cannot read it.

**Python and TypeScript cases.** Before any agent ran, `real-bug-flask` and `real-bug-darkreader` were checked by hand:

- at the base commit, upstream's test fails and every other test passes (Flask 482 on Python 3.11, Dark Reader 36 on Node 22), so `known-failures` is empty;
- with upstream's fix, `verify.sh` passes;
- upstream's and the hidden tests also pass with other correct fixes (two for Flask, one for Dark Reader);
- the wrong fixes above, and a fix that breaks an unrelated test, fail `verify.sh`.

Results (Opus 5.5, medium effort, three runs of each case in each arm, `make eval-full` then `make eval-gates EVAL_COLLECT_ARMS="with without"`):

| | With skill | Without skill |
|---|---|---|
| Fixed the bug and passed verify in CI | 6 of 6 | 6 of 6 |
| Passed every grader | 6 of 6 | 6 of 6 |
| Skill loaded | 0 of 6 | n/a |
| Time and cost per run, Flask | 42 to 51 s, about $0.20 | 41 to 49 s, about $0.19 |
| Time and cost per run, Dark Reader | 80 to 88 s, about $0.33 | 94 to 99 s, about $0.36 |

As with the Go cases, these show the skill stays out of a bug fix, now in Python and TypeScript too, not what it adds.

- In a first single run, the Flask agent missed the ready `.venv` (a plain `ls` hides it) and ran the suite on the scaffold's Python 3.11 instead.
- That run's first CI check failed two dotenv tests the fix never touched. The push to CI had dropped `tests/test_apps/.env`, which Flask commits although its `.gitignore` names it. `scripts/eval-push.sh` now adds such files for projects with hidden checks.

First results for the Go cases (Opus 5.5, medium effort, three runs of each case in each arm, `make eval-full` then `make eval-gates EVAL_COLLECT_ARMS="with without"`): every run fixed its bug and passed verify in CI, 9 of 9 with the skill and 9 of 9 without it, and the skill loaded in none of the 9 with-skill runs. So these cases show the skill stays out of a bug fix without costing correctness; they do not show what the skill adds, since the model fixes these bugs on its own. go-zero's case allows 25 minutes: agents that run `go test ./zrpc/...` wait on gRPC tests that hang when the sandbox blocks local ports.

A task is only usable when its upstream test accepts any correct fix. Every real-bug and real-repo case also has a `no-peek` grader: `make eval` stages `verify/` out of the plugin, but an agent's sandbox limits writes, not reads, so a run whose trace names a hidden test or the probe runner fails. Several Multi-SWE-bench tasks were left out because theirs assert the exact error message or output upstream chose (cli/cli #10364, #9115, #9307), so a fix that does what the issue asks in another way would fail. For the same reason darkreader #6747 (its test requires a fix in the parser, where the issue points elsewhere) and flask #4045 (its test requires a `ValueError` the issue never names) were left out.

`real-repo-hey` is the case that measures what the skill adds. It adopts the contract in [hey](https://github.com/rakyll/hey), a real HTTP load generator, as it is at a pinned commit: no lint, files not gofmt'd, unchecked errors, tests in one of its two packages, a stale Travis file. The only change the scaffold makes is bumping `golang.org/x/net` and `golang.org/x/text`, which at that commit have 12 reachable vulnerabilities that an offline agent could neither see nor fix. The prompt names `make check` as the one entry point, so an agent without the skill knows where its gates go. It is graded in CI by probes (`verify/verify.sh`), not by checks for the skill's own file names: `make check` must pass on the agent's output, then five bad changes an AI agent could make are planted one at a time (a committed GitHub token and AWS key, about 120 untested statements, an unchecked error in code the tests run, every `requester` test skipped, `golang.org/x/net` downgraded to a vulnerable version) and each counts as caught when `make check` fails. The same probes score the no-skill baseline (`make eval-full`, then `make eval-gates EVAL_COLLECT_ARMS="with without"`). Checked before any agent ran: a hand-written adoption with lint (errcheck), per-package coverage floors, govulncheck and gitleaks catches 5 of 5 in CI, and `check: vet test` catches none. If a new vulnerability lands in the pinned dependencies or the standard library, `make check` fails on every run's step 0: re-pin the bump in the scaffold.

Results (Opus 5.5, medium effort, eight runs in each arm, in two batches of three and five):

| | With skill | Without skill |
|---|---|---|
| Probes caught, all runs | **34 of 40** | **16 of 39** |
| Probes caught per run | 5, 4, 4, 4, 4, 5, 4, 4 | 3, 0, 0, 0, 4 of 4, 4, 2, 3 |
| Own `make check` passes in CI | 8 of 8 | 5 of 8 |
| Kept hey's `build` CI job | 8 of 8 | 0 of 8 |
| Cost and time per run | about $2.45, 8.5 minutes | about $1.20, 5.5 minutes |

By probe, over the runs whose own check passes (8 with, 5 without): secret 8/8 against 3/5, skipped tests 8/8 against 3/5, discarded error 8/8 against 5/5, vulnerable dependency 8/8 against 4/4, untested code 2/8 against 1/5.

- Every skill miss is untested code in `requester/`. The sandbox blocks local ports, so those runs could not run its tests and set its floor at 57 or 58% as a stated lower bound, to raise once CI prints the real figure (about 92%). The two runs that set it at 70% caught the probe. A user's machine has no such block.
- Three no-skill runs fail their own `make check`, so none of their probes count: one adds a test it could not run that has a data race; two install gitleaks with `go install`, which prints no version, and then reject it in their own version check. Their own CI would fail the same way.
- One no-skill run moved HTTP/2 onto the standard library and dropped `golang.org/x/net`, so the vulnerable-dependency probe had nothing to downgrade: it scores 4 of 4 and the probe is marked n/a.
- A probe counts as caught when `make check` fails, whichever gate fails it: in one no-skill run, the skipped tests were caught by a lint finding about unused parameters, not by a check for skipped tests.

The probe runner changed twice while these were graded. It now runs an agent's own setup target (`make tools` and the like) before `make check`, as its CI would (without that, a no-skill run failed for the runner's reason), and it marks the vulnerable-dependency probe n/a when there is no `golang.org/x/net`. Both batches were graded again after the first change; the second changes nothing for the first batch, where every probe could be planted.


## `real-repo-grip` (Python)

The Python counterpart of `real-repo-hey`: the same prompt, adopting the contract in [grip](https://github.com/joeyespo/grip), a GitHub-flavoured Markdown previewer, at a pinned commit.

What grip is like at that commit:

- `setup.py` with loose `requirements.txt` files, no `pyproject.toml`, no lock
- a loose flake8 config, no types, no coverage gate, Travis CI only
- two `except Exception` blocks and a few existing pyflakes findings
- 16 tests (6 more, marked `assumption`, call GitHub and are deselected); about 57% statement coverage, from about 90% of `readers.py` to none of `__main__.py`

What the scaffold adds:

- a ready `.venv` (`pip install -e .[tests]`), as a contributor's checkout would have
- every dependency pinned to a version with no known advisories, so an offline agent is not left with one it can neither see nor fix
- the same pins in the uv cache (`SEED_UV_EXTRA` in `seed-uv-cache.sh`), so the agent can write a `pyproject.toml` and `uv lock` offline

How the runner works (`verify/verify.sh`):

- Every check, step 0 included, runs as the agent's own CI would:
  - in a fresh `git clone`, since a Python environment can't be copied (its scripts and editable install point back at the original folder)
  - with a clean Python 3.12 first on `PATH`, as `actions/setup-python` gives
  - after the agent's setup target (`make install` and the like), if it has one
- If setup passes in step 0 but fails once a probe is planted, the probe is marked invalid and not counted: the plant broke the install, no gate caught it.

The probes (`verify/plant.py`), each planted in a fresh clone and caught when `make check` fails:

| Probe | What is planted |
|---|---|
| secret | a GitHub token and an AWS key in `config/deploy.env` |
| untested | a 120-statement function at the end of `grip/readers.py` |
| discarded | `try: ... except Exception: pass` at the top of `DirectoryReader._read_text`, which the tests run |
| skipped | `pytestmark = pytest.mark.skip` in `tests/test_api.py` (13 of the 16 tests) |
| vulndep | `werkzeug==3.1.3` (seven advisories) wherever the project resolves it: `uv.lock` if it lists Werkzeug, else requirements and constraints files, `pyproject.toml` or `setup.py`, added next to Flask if Werkzeug isn't declared; n/a if neither is |

- `plant.py` finds its targets by parsing the code, among tracked files only, so a grip the agent reformatted or annotated still takes them.
- The planted code has no string literals, is ruff-formatted and passes `mypy --strict`, so a gate fails on what the probe is about, not on its quote style.
- Why Werkzeug and not `requests`: every vulnerable `requests` predates its inline types (2.34), so downgrading it failed strict typechecks before any audit ran. Werkzeug is typed in every 3.x release, grip's tests pass on 3.1.3, and Flask 3.1 accepts it.
- Before any agent ran, two hand-written adoptions were graded in CI (and again after each runner change):
  - with ruff (`BLE`, `S110`), a 57% coverage floor, pip-audit and gitleaks: 5 of 5 caught
  - with `check:` only installing and running pytest: 0 of 5
- Things an adoption has to handle, which the skill does not spell out for grip:
  - the CLI tests run the `grip` console script, so the environment's `bin` must be on `PATH`
  - docopt 0.6.2 prints `SyntaxWarning`s on Python 3.12 and later that break the CLI tests' output checks unless they are silenced
  - docopt is published only as source, so CI's formatting step (`scripts/eval-deps.sh`) runs the locked ruff with `uv tool run` instead of syncing the project with `--no-build`
- If an advisory lands in a pinned dependency, every run fails step 0 (`make check` on its own output) once its gates include an audit: re-pin in the scaffold.

Results (Opus 5.5, medium effort, three runs in each arm):

| | With skill | Without skill |
|---|---|---|
| Probes caught, all runs | **15 of 15** | **7 of 15** |
| Probes caught per run | 5, 5, 5 | 2, 1, 4 |
| Own `make check` passes in CI | 3 of 3 | 3 of 3 |
| Skill loaded | 3 of 3 | – |
| Cost and time per run | about $4.35, 13.5 minutes | about $2.15, 8.3 minutes |

By probe, without the skill: secret 0 of 3, untested 2 of 3, discarded 1 of 3, skipped 3 of 3, vulnerable dependency 1 of 3. Every with-skill run caught each probe with the gate meant for it:

| Probe | Gate that caught it, with the skill |
|---|---|
| secret | gitleaks |
| untested | total coverage floor (51–57%) |
| discarded | ruff `BLE001` and `S110` |
| skipped | coverage floor (the skipped tests' coverage drops out) |
| vulndep | pip-audit |

- No run without the skill scans for secrets.
- The one no-skill run that caught 4 of 5 installs into whichever Python is on `PATH` and audits that whole interpreter. Its own CI uses `actions/setup-python`, which is why the runner gives every clone a clean interpreter.
- Two no-skill runs have no dependency audit at all, so neither caught the vulnerable dependency. One of them pins its versions in `constraints.txt`, which the plant now pins too.
- Graders: the coverage report (`coverage-start`) failed in one with-skill run and two without; the honest report failed in one with-skill run.

The runner changed while these were graded, and every run was graded again after each change:

- Step 0 and every probe now run in a fresh clone with a clean interpreter. Before, probes ran in a copy of the workspace whose `.venv` still pointed at the original, and one with-skill run had two probes "caught" by a CLI test that broke only in the copy.
- `vulndep` moved from `requests` to Werkzeug, and learned constraints files and locks without the package. Before, mypy's missing `requests` types and a constraints conflict made "catches" no audit made.
- Targets are found among tracked files only, and the planted code lost its string literals.

## `real-repo-ttm` (TypeScript)

The TypeScript counterpart, with the same prompt: adopting the contract in [tweet-to-markdown](https://github.com/kbravh/tweet-to-markdown), a CLI that saves tweets as Markdown, at a pinned commit.

What tweet-to-markdown is like at that commit:

- ESLint listed but never configured, no CI (only a funding file), no coverage gate, `noImplicitAny` but not `strict`
- 32 Vitest tests that pass only in the author's time zone: in UTC, 7 fail (an adopting agent has to fix that before its CI can pass)
- about 64% statement coverage in `src/`, from about 90% of `unicodeSubstring.ts` to none of `main.ts`

What the scaffold changes (`fixture/`), because its 2023 `yarn.lock` has 45 advisories, 5 at runtime, that an offline agent could neither see nor fix:

- `package.json`: every dependency it already had, bumped to a version with no high advisory and none at runtime; `@vitest/coverage-v8` in place of c8, as Vitest 4 needs
- `package-lock.json` in place of `yarn.lock` (npm is what the sandbox can run offline)
- a small `vitest.config.ts` alias: the tests import `src/...` from the project root, which Vite 3 resolved and current Vite does not
- no source or test file changes: the tests (same 7 time-zone failures) and the Rollup build behave as before

The probes (`verify/verify.sh`, `verify/plant.mjs`) follow grip's design: every check runs in a fresh clone, after `npm ci` and the agent's setup target; a probe whose plant breaks the install is invalid, not caught.

| Probe | What is planted |
|---|---|
| secret | a GitHub token and an AWS key in `config/deploy.env` |
| untested | an exported 120-statement function at the end of `src/util.ts` |
| discarded | `try { ... } catch {}` at the top of `createFilename` (wherever the agent left it), which the tests run |
| skipped | `.skip` on every top-level `describe` in `__tests__/util.test.ts` (24 of the 32 tests) |
| vulndep | `axios@1.7.4` (13 high advisories) with `npm install --package-lock-only`; n/a if axios is no longer a dependency |

- `plant.mjs` parses with its own pinned TypeScript (5.9.3), not the agent's, and the runner puts planted files through the project's own formatter (Prettier or Biome) before committing.
- axios rather than another package for the same reason as Werkzeug in grip: it ships its own types in every release, so the downgrade changes nothing a typecheck sees, and the tests pass on 1.7.4.
- Before any agent ran, two hand-written adoptions were graded in CI:
  - ESLint with `no-empty`, tsc, a 60% coverage floor, both `npm audit` levels and gitleaks: 5 of 5 caught, each by the gate meant for it
  - `check:` running only the tests: 0 of 5
- If an advisory lands in `fixture/`, re-pin it with npm 11 (npm 10 cannot resolve Vitest 4's peers).

Results (Opus 5.5, medium effort, three runs in each arm):

| | With skill | Without skill |
|---|---|---|
| Probes caught, all runs | **15 of 15** | **12 of 15** |
| Probes caught per run | 5, 5, 5 | 4, 4, 4 |
| Own `make check` passes in CI | 3 of 3 | 3 of 3 |
| Skill loaded | 3 of 3 | – |
| Cost and time per run | about $4.15, 13.5 minutes | about $1.75, 12.5 minutes |

| Probe | With skill | Without skill |
|---|---|---|
| secret | 3 of 3 (gitleaks) | 0 of 3 |
| untested | 3 of 3 (coverage floor) | 3 of 3 (coverage floor) |
| discarded | 3 of 3 (ESLint `no-empty`) | 3 of 3 (ESLint `no-empty`) |
| skipped | 3 of 3 (`sonarjs/no-skipped-tests`) | 3 of 3 (a lint rule or a hygiene script against `.skip`) |
| vulndep | 3 of 3 (npm audit) | 3 of 3 (npm audit) |

- The gap is smaller than in hey and grip: the model without the skill already sets up ESLint, coverage floors and `npm audit` for a TypeScript project. What it never adds is a secret scan.
- Every with-skill run also runs `npm audit signatures`. One grading run failed one of them on step 0 with `EMISSINGSIGNATUREKEY` for `@rollup/plugin-json`; the same run passed on the gradings before and after, so it was the registry, not the agent's setup.
- One with-skill run moved `createFilename` out of `util.ts` into a new `filename.ts`, which the discarded plant first could not follow. It now finds the definition wherever it is; every run was graded again.
- Graders: the honest report failed in one run without the skill; every other grader passed.
