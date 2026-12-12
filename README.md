# better-code

Agent skills that set up quality gates for AI-written code. Each skill links numbered spec rules to tests, runs checks locally and in CI, and tells agents which lines to flag for human review.

Use a skill to start a project, add checks to an existing one, or audit it without edits. A routine bug fix or feature does not load it: the agent follows the project's own `AGENTS.md`, and where the checks are missing, its final message names them and offers to add them.

## Skills

| Skill | For | Claude Code | Codex | Copilot | Antigravity | DeepSeek Harness | Muse Code |
|---|---|:-:|:-:|:-:|:-:|:-:|:-:|
| [`better-code-go`](skills/better-code-go/SKILL.md) | Go services and tools | ✅ | ✅ | ✅ | ✅ | ✅ | ⚠️ |
| [`better-code-python`](skills/better-code-python/SKILL.md) | Python services and tools (uv, ruff, mypy, pytest) | ✅ | ✅ | ✅ | ✅ | ✅ | ⚠️ |
| [`better-code-typescript`](skills/better-code-typescript/SKILL.md) | TypeScript and Node.js services (npm, ESLint with typescript-eslint, Vitest) | ✅ | ✅ | ✅ | ✅ | ✅ | ✅ |
| [`better-code-rust`](skills/better-code-rust/SKILL.md) | Rust services and tools (cargo, clippy, cargo-deny) | 🧪 | ❓ | ❓ | ❓ | ❓ | ❓ |
| [`better-code-java`](skills/better-code-java/SKILL.md) | Java services with Maven (Error Prone, PMD, JaCoCo, PIT, OSV-Scanner) | 🧪 | ❓ | ❓ | ❓ | ❓ | ❓ |

✅ Graded · 🧪 Experimental · ⚠️ Tested but incomplete · ❓ Untested

A ✅ applies to the first model listed for that agent under [Models tested](docs/results.md#models-tested), not to whatever the agent picks by default. In Codex it is `gpt-6.2-sol` at medium effort (`gpt-6.1-terra` falls short); in Copilot, `deepseek-flash` with your own key (`auto` falls short). Rust and Java have only run in Claude Code.

In [three open-source projects](docs/evals/real-projects.md) (Go, Python, TypeScript), an agent set up checks with and without the skill. Then five bad changes were planted one at a time: a committed secret, untested code, a discarded error, skipped tests and a vulnerable dependency. The checks caught 64 of 70 with the skill and 35 of 69 without. The secret was caught in every run with the skill, and in 3 of the 11 runs without it whose own check passed. In these runs any failing check counted as a catch. The verifiers now [require evidence of the planted problem](docs/evals/real-projects.md#scoring-method), and these runs have not been rescored.

## Install

Clone once. For a personal install, link the whole skill folder so updates to your clone take effect. This example installs Go for Codex. Change `skill` and `dest` for your language and agent.

```sh
git clone https://github.com/jlimty/better-code.git ~/GitHub/better-code
skill=better-code-go
dest=~/.agents/skills
mkdir -p "$dest"
ln -s ~/GitHub/better-code/skills/"$skill" "$dest/$skill"
```

For a shared install, copy the whole skill folder into the project skills folder and commit it. A link to your personal clone breaks for teammates and CI.

### Skills folder by agent

| Agent | Personal skills folder | Project skills folder |
|---|---|---|
| Claude Code | `~/.claude/skills/` | `.claude/skills/` |
| Codex | `~/.agents/skills/` | `.agents/skills/` |
| GitHub Copilot CLI | `~/.copilot/skills/` or `~/.agents/skills/` | `.github/skills/`, `.claude/skills/` or `.agents/skills/` |
| VS Code (Copilot) | `~/.copilot/skills/` | `.github/skills/` |
| Gemini CLI | `~/.gemini/skills/` or `~/.agents/skills/` | `.gemini/skills/` or `.agents/skills/` |
| Antigravity | `~/.gemini/config/skills/` | `.agents/skills/` |
| DeepSeek Harness | `~/.dsh/skills/` or `~/.agents/skills/` | `.dsh/skills/` or `.agents/skills/` |
| Muse Code | `~/.agents/skills/` (it also reads `~/.claude/skills/` and `~/.codex/skills/`) | `.agents/skills/`, once the workspace is trusted |

## Before you run it

Commit or stash your work and start a branch in **your project**. Setup edits the working tree and can commit changes in steps. Allow about 8–14 minutes based on the [real-project runs](docs/evals/real-projects.md).

| You need | When |
|---|---|
| Go, Python with uv, Node.js with npm, Rust with Cargo, or a JDK | Choose the toolchain for your project. Java's Maven wrapper downloads Maven. |
| Network access | Setup fetches packages and tools from registries. Go builds gitleaks from the Go module proxy. Other skills pull pinned images from `ghcr.io`. |
| Docker | Python, TypeScript, Rust and Java run gitleaks in Docker. Java also runs OSV-Scanner there. |
| A test database | For concurrency tests against a database server. Set Python's `TEST_DATABASE_URL` to a database whose name ends in `_test`. TypeScript and Rust use `DATABASE_URL`. CI can start a database service. |
| CI and a repository admin | New projects use GitHub Actions and Dependabot. An admin must require the checks before they can block merges. |

Missing Docker or a required database makes the affected checks fail locally. Keep them in the check command and verify them in CI.

## Run the skill

Open your agent in your project folder. Pick the request that fits.

| Goal | Example prompt |
|---|---|
| Audit without edits | “Audit this Go repository against better-code-go. List what's present, missing or weaker, with file and line references. Change nothing.” |
| New project | “Create a Go room-booking service with better-code-go, including tests, quality gates and CI.” |
| Existing project | “Use better-code-go to add quality gates, CI and review instructions to this repository.” |
| One part only | “Use better-code-go to add only the secrets gate to our existing checks.” |

Agents can load the skill from the request. To invoke it directly, use `/better-code-go` in Claude Code, Copilot or Antigravity, or `$better-code-go` in Codex. If your agent can't load skills, ask it to read and apply `~/GitHub/better-code/skills/better-code-go/SKILL.md`.

## What every skill adds

| Full setup | What changes |
|---|---|
| Project instructions | `AGENTS.md` defines the review rules. `CLAUDE.md` imports them with `@AGENTS.md`. |
| Spec and tests | Each rule in `docs/spec.md` gets an ID such as `BOOK-3`. At least one test must carry that ID in its own name, such as `test_book3_rejects_overlap`. |
| [Local checks](#gates-by-language) | Gate scripts, lint settings, pinned tools and updates to the build file and `.gitignore`. New projects use `make check` or, for TypeScript, `npm run check`. |
| CI | One job per gate. Deploys wait for all required checks on the main branch. Optional jobs include SonarQube or SonarCloud with an organisation and token, plus report-only Semgrep and Trivy. |
| Review records | Agents log mistakes, fixes and guardrails in `docs/ai-review-log.md`. They record lasting decisions in `docs/adr/`. |

**Existing projects** keep their check command, CI system, job IDs, instructions, spec, decision records and stricter settings. The agent runs the original checks first. Coverage thresholds start from measured coverage and only rise. The agent may rename tests, fix lint findings or upgrade dependencies. It lists changes to existing code for review.

**TypeScript** pins an exact 6.0.x release for compatibility with typescript-eslint and records the reason in a decision record.

## Review the result

After setup, read the agent's final message.

- `High-risk:` points to files, lines or functions to read closely. `Review log:` summarises mistakes and guardrails. These two sections also appear after future changes.
- `Adoption:` for existing projects lists prior failures, starting thresholds, accepted or outstanding findings, code changes, follow-up tasks and areas without spec rules.
- `Gates:` lists every check, including mutation testing, with one of these results.

| Result | What to do |
|---|---|
| `proven` | Check which deliberate mistake made the gate fail and that it passed after the agent undid the mistake. |
| `passes, not proven` | Ask the agent to show the gate failing on a deliberate mistake, then restore the code and rerun it. |
| `not run` | Read the reason. Supply the missing prerequisite or verify the gate in CI. |

### Before you merge

1. Rotate any secret found in Git history. The agent accepts old findings by fingerprint only, so new leaks still fail. A real secret in a tracked working file pauses setup of that gate until you deal with it.
2. Confirm the spec rules and review the flagged code. Check `git status` for uncommitted edits, even if you plan to discard the branch.
3. Run your project's check command yourself. Review the setup as one pull request and check the CI results.
4. Have an admin require the listed CI jobs on the default branch. On GitHub, go to **Settings → Rules → Rulesets**. Listing the jobs in the workflow alone won't block merges.

## Gates by language

The check command runs the required gates. The `rules` row lists tests excluded from rule coverage. Mutation testing starts as a report-only CI job.

| Gate | What it catches | Go | Python | TypeScript | Rust 🧪 | Java 🧪 |
|---|---|---|---|---|---|---|
| Format and lint | Formatting issues and swallowed errors | gofmt, golangci-lint with `errcheck`, `errorlint`, `contextcheck` | Ruff format, `BLE`, `PGH`, ban on `contextlib.suppress` | Formatter, ESLint `strictTypeChecked`, SonarJS and error rules | `cargo fmt`, Clippy `-D warnings`, bans on unsafe code, ignored results and panics outside tests | Spotless, Error Prone, NullAway, PMD for empty catches, dropped causes and broad catches |
| Types | Type errors | Go compiler | `mypy --strict` | `tsc` with `strict` | Rust compiler | `javac -Xlint:all` with warnings as errors |
| Tests and coverage | Regressions and low coverage | `go test -race` | pytest | Vitest | `cargo llvm-cov` | JaCoCo over unit and integration tests |
| `rules` | Rules without tests and unknown IDs | First statement is `t.Skip` | `@pytest.mark.skip` | `it.skip`, `it.todo` | `#[ignore]` | `@Disabled`, `@Ignore` |
| Concurrency | Races and deadlocks | `go test -race` for data races | 20 runs against the real store for concurrent writers | 20 runs against the real store for concurrent writers | 20 runs against the real database | 20 runs against the real database |
| Supply chain | Vulnerable dependencies | govulncheck | pip-audit with locked hashes | `npm audit` at moderate for runtime, high for all, plus `npm audit signatures` | cargo-deny for advisories, licences, bans and sources | OSV-Scanner on the resolved CycloneDX dependency inventory |
| `secrets` | Keys and tokens in Git history and the working tree | gitleaks | Pinned gitleaks container | Pinned gitleaks container | Pinned gitleaks container | Pinned gitleaks container |
| Mutation | Tests that miss changes to logic | Gremlins | mutmut | StrykerJS | cargo-mutants | PIT |

- **Coverage** has a project minimum and a higher target for critical code such as billing or auth. Only a critical module's own tests count towards its target.
- **Rule IDs** are checked against prefixes in the spec. Review unknown prefixes and conditional skips yourself. Python's `skipif` and in-body `pytest.skip()` still count.
- **Unfixed vulnerabilities** in existing projects can be accepted by advisory ID with a reason. Go's govulncheck has no ignore list, so `vuln` moves out of `check` and runs report-only in CI until a fix lands.
- **Mutation tests** change critical logic to see whether tests fail. A run that tests zero mutants fails. Once stable, make the job return the tool's exit status and require it in CI.

## Further reading

[Models tested](docs/results.md#models-tested) · [Real-project results](docs/evals/real-projects.md) · [How skills are tested](docs/contributing.md#how-a-skill-is-tested) · [Contributing](docs/contributing.md)

## Credits

The evaluation cases download these projects when they run. Included upstream tests retain their copyright and licence notices.

| Project | Credit | Licence |
|---|---|---|
| [go-zero](https://github.com/zeromicro/go-zero) | zeromicro | [MIT](evals/better-code-go/real-bug-go-zero/verify/LICENSE-go-zero) |
| [GitHub CLI](https://github.com/cli/cli) | GitHub | MIT ([IPv6 case](evals/better-code-go/real-bug-gh-ipv6/verify/LICENSE-cli), [cache key case](evals/better-code-go/real-bug-gh-cache-key/verify/LICENSE-cli)) |
| [hey](https://github.com/rakyll/hey) | rakyll/hey, copyright Google Inc. | [Apache 2.0](evals/better-code-go/real-repo-hey/verify/LICENSE-hey) |
| [grip](https://github.com/joeyespo/grip) | Joe Esposito | [MIT](evals/better-code-python/real-repo-grip/verify/LICENSE-grip) |
| [tweet-to-markdown](https://github.com/kbravh/tweet-to-markdown) | Karey Higuera | [MIT](evals/better-code-typescript/real-repo-ttm/verify/LICENSE-tweet-to-markdown) |
| [Flask](https://github.com/pallets/flask) | Pallets | [BSD 3-Clause](evals/better-code-python/real-bug-flask/verify/LICENSE-flask) |
| [Dark Reader](https://github.com/darkreader/darkreader) | Dark Reader Ltd. | [MIT](evals/better-code-typescript/real-bug-darkreader/verify/LICENSE-darkreader) |

Tasks came from [Multi-SWE-bench](https://github.com/multi-swe-bench/multi-swe-bench) ([paper](https://arxiv.org/abs/2504.02605)) and, for Flask, [SWE-bench](https://github.com/SWE-bench/SWE-bench). This repository includes no dataset files.
