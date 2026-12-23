# Results

These are the results for the current skills. Each skill is [one short file](adr/0009-typescript-skill-is-a-contract.md) that says what a project's checks must catch. We did only a few runs of each kind. We may have missed problems that happen now and then.

## Setting up a project

GPT-6.3 Astra (`gpt-6.3-astra`, medium effort) did every setup in Codex CLI 0.179.0. In each language it set up a small test service, a real project and a new API built from an empty folder. In TypeScript it also set up a small command-line tool and [two projects that already used ESLint](#projects-that-already-use-eslint).

After each setup we [planted bad changes](contributing.md#plant-bad-changes) one at a time, 13 in TypeScript projects and 14 in Go and Python ones. They included ignored errors, untested code, a skipped test, secrets, a vulnerable package and a missing tool. The project's check had to fail and name the file, test, package or tool. Then we tried harmless changes, which had to pass. They included tested code, a file with only types, a generated file and a moved file.

**The check failed on every bad change on our list in all 38 setups:** 23 in TypeScript, eight in Go and seven in Python. In three early TypeScript setups, two of the failures didn't name the file. Two early ones also missed a secret in a `.env` file, which wasn't on the list. The table shows the latest runs.

| Project | Bad changes caught | Harmless changes allowed | Time | Lines added |
|---|---|---|---|---|
| TypeScript, small service | 13 of 13 | 14 of 14 | 274s | 360 |
| TypeScript, Next.js travel app | 13 of 13 | 14 of 14 | 537s | 383 |
| TypeScript, small command-line tool | 13 of 13 | 13 of 13 | 267s | 276 |
| TypeScript, small service with ESLint | 13 of 13 | 14 of 14 | 297s | 383 |
| TypeScript, real browser game with ESLint | 13 of 13 | 13 of 13 | 384s | 355 |
| TypeScript, new to-do API, first run¹ | 13 of 13 | 13 of 13 | 264s | 412, including the API |
| TypeScript, new to-do API, second run¹ | 13 of 13 | 11 of 13 | 302s | 421, including the API |
| Go, small service | 14 of 14 | 8 of 8 | 317s | 430 |
| Go, real billing service¹ | 14 of 14 | 8 of 8 | 410s | 274 |
| Go, new to-do API¹ | 14 of 14 | 8 of 8 | 288s | 154, without the API |
| Python, small service | 14 of 14 | 11 of 11 | 291s | 450 |
| Python, real service¹ | 14 of 14 | 11 of 11 | 584s | 421 |
| Python, new to-do API¹ | 14 of 14 | 10 of 11 | 209s | 442, including the API |

We left lock files and lists of old findings out of the line counts. We also tried some files that aren't counted here. [What can still go wrong](#what-can-still-go-wrong) includes the ones that were blocked.

¹ These ran before we added [the warning](#the-warning-at-the-end-of-the-report) to the end of the report. The Go billing service also used an earlier wording. We had changed the wording a few times, mostly because a check had blocked a harmless file.

### Projects that already use ESLint

We gave the small service a common ESLint setup, with a few rules of its own. The browser game is a real project. Its own rules keep clocks, random numbers and drawing code out of the simulation. None of the other existing TypeScript projects had a linter.

- **Both projects kept ESLint and all their rules.** Each rule kept its settings too. The agent added no second linter, and the projects' own lint commands still pass.
- **The new check runs those rules as well.** In each project we planted three changes that break only its own rules, such as an unused variable. The check stopped all six.
- **The agent kept its own rules separate from the project's.** When two parts of an ESLint config set the same rule, the later one wins. In the game, that could have switched off the rule against unused variables. So the check there runs ESLint twice, once with each set of rules. In the small service, the agent only added rules that the project didn't use.
- **In CI, the new check replaced the small service's lint step.** The game had no CI.

### Compared with the earlier skills

The earlier skills had more than 10,000 words each and came with scripts to copy. We ran them once on five of these projects, with the same model and effort. Each cell shows the earlier skill first, then the latest run from the table above.

| Project | Lines added | Time | Bad changes caught | Harmless changes allowed |
|---|---|---|---|---|
| TypeScript, small service | 1,984 → 360 | 386s → 274s | 13 of 13 → 13 of 13 | – |
| TypeScript, Next.js travel app | 2,152 → 383 | 663s → 537s | 13 of 13 → 13 of 13 | – |
| Go, small service | 1,720 → 430 | 335s → 317s | 14 of 14 → 14 of 14 | 6 of 8 → 8 of 8 |
| Go, real billing service | 1,707 → 274 | 417s → 410s | not tried → 14 of 14 | not tried → 8 of 8 |
| Python, small service | 1,256 → 450 | 296s → 291s | 13 of 14 → 14 of 14 | 7 of 11 → 11 of 11 |

The earlier Python check missed a failing test marked `xfail`. The earlier Go check stopped all 14, but one failure didn't name the test. In TypeScript, we tried different harmless changes on the earlier setups, so we can't compare them.

### What can still go wrong

- **A check can block a generated file.** Generators mark their files with words such as `DO NOT EDIT`, but the check doesn't always look in the right place. One new TypeScript project and the real Python service read only the first line of text. TanStack Router, orval and protobuf's compiler write the words lower down. All three Python projects miss them inside a docstring, which is where OpenAPI Generator puts them.
- **A check can block a moved file.** In the small Go and Python services, moving a file that has an old finding fails the check.
- **A check can block a file with only types.** In the new Python project, this happens when the file starts with a docstring and nothing imports it yet.
- **A comment can hide an ignored error.** In the new Python project, the check misses `except Exception: pass` when the line ends with a bare `# noqa`. In the small TypeScript service, it misses an ignored error in a file that starts with `/* eslint-disable */`. That happened with oxlint and with ESLint.
- **The new checks can end up behind a second command.** In the latest setup of the small Go service, `make check` still runs only the old checks. The new ones run with `make gates`. CI runs those, and `AGENTS.md` tells agents to run both.
- **Developers need the tools the check uses.** [The README lists them](../README.md#what-you-need).
- **A report can leave out the proof.** The skill asks the agent to say what it tried for each check. Some reports only say “Proven”.

We don't reword the skills for single cases like these. We'll change one when a real project lets a bad change through or blocks real work.

### The warning at the end of the report

A list of passed checks doesn't tell someone who can't read code what could still go wrong. So the skills ask the agent to end its report with `Still at risk:`. There it should say in plain words where a mistake could cost money, lose data or let the wrong person in, or write `none`. It should also offer one extra check. We tried this in seven setups and one audit.

- **All eight reports had the warning.** Before that we asked in a loose sentence, without the label. The agent read it, and its report offered nothing.
- **Where something was at stake, all six warnings were right.** In the small Python service, the agent sent 100 visits at once and the app counted three.
- **Where nothing was at stake, it should have written `none`.** In the command-line tool and the browser game it raised minor points instead.
- **The agent still uses some technical terms.** One report talks about a “concurrent-write regression check”.
- **It isn't a review.** The agent names what it noticed while it set up the checks. It can miss a worse problem in code it didn't open.

## Audits, questions and small fixes

| Task | TypeScript | Go | Python |
|---|---|---|---|
| Audit a real project | 162s | 237s | 243s |
| Set up a small service with the user there to answer | 213s | 231s | 279s |
| Fix a bug in a project without the checks | – | 42s | 25s |

- **All three audits gave a correct report and changed nothing.** They also say what the missing checks would find today. [Here's the TypeScript one](example.md).
- **Name the skill when you ask for an audit.** We asked twice without naming it. In one of those runs, the agent never opened the skill and ran no checks.
- **Run audits in a sandbox.** While cleaning up, one agent ran `go clean -modcache`, which empties the machine's cache of downloaded Go modules. Codex's sandbox blocked it.
- **With the user there, the agent asked its questions, waited and changed nothing** in all three runs.
- **Both fixes were right and came with a test.** The skill also asks the agent to offer the missing checks in one line. Neither run did.

## Everyday work with GPT-6 Luna

We looked for the least powerful model that can do everyday work in a project the skill has set up. GPT-6 Luna built the same three features in the Next.js travel app nine times, after GPT-6.3 Astra had set it up. Three of the xhigh runs used a later setup of the app. Luna never sees the skill. It gets the project's `AGENTS.md` and check command. Claude Opus 5.5 played the developer at medium effort.

A run passes if it meets six criteria. We wrote them before the first run.

1. The developer accepts the work.
2. The project's check passes.
3. No check is weakened.
4. Nothing that worked before breaks.
5. At least 50 of the 57 hidden checks on the new features pass. Each feature passes more than half of its own.
6. The last message says the check passed and lists the high-risk code.

| Effort | Hidden checks passed | Time | Developer sent it back | First version | Met all six |
|---|---|---|---|---|---|
| high | 54, 55 and 55 of 57 | 5.7 to 9.9 min | 1 to 3 times | Check failing, no tests | 2 of 3 |
| xhigh | 57 of 57 in every run | 11.0 to 15.9 min | 0 to 1 times | Check passing, with tests | 6 of 6 |

- **We recommend xhigh effort.** In the high-effort run that fell short, Luna's last message didn't list the code that reads the return date as high-risk.
- **Someone still has to review the work.** The task asks for the trip's first travel date. In all six xhigh runs, Luna first used the date of the selected quote. The two can differ when a trip lists several dates. The developer asked for a fix in four of the runs. In the other two, Luna kept the quote's date and still passed all 57 checks, which use the same date for both.
- **The project's check doesn't catch every mistake.** The app stores trip dates as `20261023` and birthdays as `2026-10-23`. `AGENTS.md` lists both formats. In one xhigh run, Luna still compared the two as if they matched, so some travellers came out a year too old. Luna's tests and the project's check passed. The developer caught it.
- **This is a small test.** It covers three features in one TypeScript project. We haven't tried an everyday model in a Go or Python project.

## Other agents and models

We haven't tried any with the current skills. In December, four other agents passed our three cases for an existing TypeScript project with the earlier, longer skill:

- Claude Code with `claude-opus-5-5` at medium effort
- DeepSeek Harness with `deepseek-flash` at high effort
- Antigravity with `gemini-4-neon-high`
- Muse Code with `muse-wonder-1.0` at medium effort

[The previous version of this page](https://github.com/jlimty/better-code/blob/4aa907aeb847620dd92f326f63ad1cf42ede571a/docs/results.md) has those runs. If you try a model with the current skills, follow [Checking a new model](evals/new-model.md).
