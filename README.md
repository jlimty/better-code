# better-code

better-code provides agent skills for adding checks and review instructions to an existing Go, Python or TypeScript repository. The checks enforce repeatable rules locally and in CI. The agent points reviewers to high-risk changes by file and line or by function.

For example, suppose rule `BOOK-3` forbids overlapping bookings. The `rules` gate fails if no test carries that ID in its name. It can't tell whether the test actually checks for overlaps. Reviewing the logic is still up to you.

You choose how to plan, write and review code. better-code works alongside workflow skills such as Superpowers. The checks, CI, `AGENTS.md` and decision records stay in the repository and keep working when better-code isn't loaded.

## Adopting better-code

Commit or stash your work and start a branch. Setup edits the working tree and can commit changes in steps. After [installing the skill](#install), open your agent in the project folder. Here's a request for a Go repository.

> Use better-code-go to add quality gates, CI and review instructions to this repository.

You can also ask for just one gate. For an audit without edits, ask the agent to list missing or weaker checks with file and line references.

The skills offer advice. Your project's conventions take precedence. The agent runs your checks first and reports existing failures. It keeps your toolchain, package manager, versions, commands, CI system, job names and instruction files. If your versions can't run a gate, the agent reports it as `not available`.

The agent adds rule IDs to your spec and uses your decision record format. Coverage minimums start at measured levels and only rise. See the [adoption rules](shared/blocks/adoption.md) for how each gate handles existing findings.

### Decisions you make

The agent recommends keeping the project's own choices. It asks you before it takes any of these steps.

- Change a version, except for a patch that fixes an advisory and passes the tests.
- Reverse a deliberate choice, such as ignoring a file.
- Choose the spec when several documents could qualify or the current one is uncommitted.
- Accept an advisory instead of fixing it.

If you tell the agent not to ask or you're unavailable, it decides, flags the choice as high-risk and writes a decision record. The record explains who decided, why and when to revisit it. Small mechanical edits such as test renames only need the high-risk flag.

## Skills

| Skill | For | Claude Code | Codex | Copilot | Antigravity | DeepSeek Harness | Muse Code |
|---|---|:-:|:-:|:-:|:-:|:-:|:-:|
| [`better-code-go`](skills/better-code-go/SKILL.md) | Go services and tools | ✅ | ✅ | ✅ | ✅ | ✅ | ⚠️ |
| [`better-code-python`](skills/better-code-python/SKILL.md) | Python services and tools (uv, ruff, mypy, pytest) | ✅ | ✅ | ✅ | ✅ | ✅ | ⚠️ |
| [`better-code-typescript`](skills/better-code-typescript/SKILL.md) | TypeScript and Node.js services (npm, ESLint with typescript-eslint, Vitest) | ✅ | ✅ | ✅ | ✅ | ✅ | ✅ |

✅ Graded · ⚠️ Tested but incomplete

The experimental Java and Rust skills were removed for now. They are available at the tag [`java-rust-last`](https://github.com/jlimty/better-code/tree/java-rust-last/skills) and can return when someone maintains them.

The marks reflect the [cases and models tested](docs/results.md). We're reworking the evaluation.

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

Agents can load the skill from the request. To invoke it directly, use `/better-code-go` in Claude Code, Copilot or Antigravity, or `$better-code-go` in Codex. If your agent can't load skills, ask it to read and apply `~/GitHub/better-code/skills/better-code-go/SKILL.md`.

## What runs

The agent adds gates to your check command and runs the same checks in CI. They cover formatting, lint, types, tests, coverage, spec rule IDs, dependencies and secrets. Critical modules have their own coverage targets. Mutation testing starts as a report-only CI job.

Setup needs network access to fetch packages and tools. No skill needs Docker. The agent asks before using a local database, container runtime or other service. If a gate needs a service you haven't authorised, verify it in CI.

The `secrets` gate scans Git history and the working tree. Go builds gitleaks from a pinned module. Python and TypeScript download a pinned gitleaks release and check its SHA-256. A checksum mismatch fails the gate. If the download is unavailable, they look for `gitleaks` on `PATH`. If neither is available, the gate reports `not run` locally and fails in CI.

### Gates by language

The `rules` row lists the tests that don't count towards rule coverage.

| Gate | What it catches | Go | Python | TypeScript |
|---|---|---|---|---|
| Format and lint | Formatting issues and swallowed errors | gofmt, golangci-lint with `errcheck`, `errorlint`, `contextcheck` | Ruff format, `BLE`, `PGH`, ban on `contextlib.suppress` | Formatter, ESLint `strictTypeChecked`, SonarJS and error rules |
| Types | Type errors | Go compiler | `mypy --strict` | `tsc` with `strict` |
| Tests and coverage | Regressions and low coverage | `go test -race` | pytest | Vitest |
| `rules` | Rules without tests and unknown IDs | First statement is `t.Skip` | `@pytest.mark.skip` | `it.skip`, `it.todo` |
| Concurrency | Races and deadlocks | `go test -race` for data races | 20 runs against the real store for concurrent writers | 20 runs against the real store for concurrent writers |
| Supply chain | Vulnerable dependencies | govulncheck | pip-audit with locked hashes | `npm audit` at moderate for runtime, high for all, plus `npm audit signatures` |
| `secrets` | Keys and tokens in Git history and the working tree | gitleaks | Pinned gitleaks release, checksum-verified | Pinned gitleaks release, checksum-verified |
| Mutation | Tests that miss changes to logic | Gremlins | mutmut | StrykerJS |

### New projects

> Create a Go room-booking service with better-code-go, including tests, quality gates and CI.

New projects use `make check` for Go and Python or `npm run check` for TypeScript, with GitHub Actions and Dependabot.

## Review the result

Read the agent's report before merging.

- **Adoption** lists prior failures, starting thresholds, accepted and outstanding findings, code changes, decisions and gaps in the spec.
- **Gates** lists each check and the evidence for its status.
- **High-risk** points to code to read closely, such as rounding, time zones or concurrent writes.
- **Review log** summarises mistakes and how to prevent a repeat. `AGENTS.md` asks future agents for both the high-risk list and the review log on every change.

| Gate status | Meaning |
|---|---|
| `proven` | The agent showed the gate failing on a deliberate violation. |
| `passes, not proven` | The gate passed. Ask the agent to demonstrate a failure and undo the change. |
| `not run` | The gate could not run here. Check the reason and verify it in CI. |
| `not available` | The project's versions cannot run this gate. The agent leaves it out and explains what would enable it and what goes unchecked. |

Confirm the spec rules, review the flagged changes and rotate any secrets found in Git history. Run your check command and review CI. A repository admin must require the listed jobs on the default branch before they can block merges.

See [Contributing](docs/contributing.md) to change a skill or run the evaluations.

## Credits

Evaluation cases include third-party files under these licences.

- go-zero by zeromicro ([MIT](evals/better-code-go/real-bug-go-zero/verify/LICENSE-go-zero))
- GitHub CLI by GitHub (MIT for [IPv6](evals/better-code-go/real-bug-gh-ipv6/verify/LICENSE-cli) and [cache keys](evals/better-code-go/real-bug-gh-cache-key/verify/LICENSE-cli))
- rakyll/hey, copyright Google Inc. ([Apache 2.0](evals/better-code-go/real-repo-hey/verify/LICENSE-hey))
- grip by Joe Esposito ([MIT](evals/better-code-python/real-repo-grip/verify/LICENSE-grip))
- tweet-to-markdown by Karey Higuera ([MIT](evals/better-code-typescript/real-repo-ttm/verify/LICENSE-tweet-to-markdown))
- Flask by Pallets ([BSD 3-Clause](evals/better-code-python/real-bug-flask/verify/LICENSE-flask))
- Dark Reader by Dark Reader Ltd. ([MIT](evals/better-code-typescript/real-bug-darkreader/verify/LICENSE-darkreader))

Tasks came from [Multi-SWE-bench](https://github.com/multi-swe-bench/multi-swe-bench) and, for Flask, [SWE-bench](https://github.com/SWE-bench/SWE-bench).
