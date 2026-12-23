# 0009. The skills say what to catch, not how

Status: accepted. Decided 2026-12-22 for TypeScript. Amended 2026-12-23: the Go and Python skills now work the same way, we no longer polish the wording, and the skills ask for a warning in plain words at the end of each report.

Decided by: Jason Lim.

## Context

By 22 December the TypeScript skill had 12,221 words of instructions and 1,567 lines of scripts and settings to copy. One setup of a travel app added 2,666 lines in 39 files for the app's owner to review and maintain. [Making better-code smaller](../smaller-skill.html) explains how it got there. The Go skill had 10,696 words of instructions and 898 lines of scripts and other files to copy. The Python skill had 10,575 words and 1,033 lines.

- **Strong models already pick the tools we recommended.** Ten setups without the skill all had one check command, type checks, CI on pull requests and the lint tools our guide recommended.
- **Their checks miss some mistakes.** Seven of the ten had no secret scan. Nine didn't check dependencies for known vulnerabilities. None would have stopped `catch { return null }`.
- **Setups with the skills stopped more changes.** On three open-source projects, setups with the skills stopped 64 of 70 planted changes. Setups without them stopped 35 of 69.

## Decision

- **Each skill is one file.** The TypeScript skill has about 1,700 words, the Go skill about 1,800 and the Python skill about 1,900. Each says what the project's check command must catch, how to prove each case and what the user decides. The setup agent picks the tools and writes the checks.
- **The agent proves every case.** It makes each bad change, sees the command fail and name the file or package, then undoes the change.
- **The checks stay in the project.** The models that do everyday work there don't load the skill.
- **The report should end with a warning in plain words.** Under `Still at risk:`, the agent says where a mistake could cost money, lose data or let the wrong person in, or writes `none`. It offers one extra check and adds it only after a yes. Some users can't read code and don't know what to ask for. A question about lint rules or coverage wouldn't help them.
- **We don't change the skill to suit weaker models.** We recommend the lowest model that can handle everyday work in the projects it sets up.
- **We don't polish the wording.** We change a skill when a real project lets a bad change through or blocks real work. We reworded the TypeScript skill nine times. Most of those edits were about false alarms. Even with the same wording, the agent gave two new projects different checks. Better wording doesn't make a weaker model stronger, and models change often. When one changes, we keep the skill as it is and [test the new model](../evals/new-model.md).
- **We dropped** the scripts and settings, the numbered rules and their gate, critical-module coverage, mutation testing, the AI review log and the second instructions file. We also dropped the npm package signature check and the Python skill's date tests in a second time zone.

Turned down:

- **A separate skill for each model strength.** The extra checks a project needs depend on its risks. That stays the same whichever model works on it.
- **Moving text into more files.** The setup agent still reads all the text.
- **Keeping one tested default tool for each situation** ([0003](0003-gates-defined-by-what-they-catch.md)). Each one needs its own templates and tests, and adds code to every project.

## Consequences

- **Setups are smaller. The TypeScript ones are also faster.** In our small test service the last setup added 360 lines in 4.6 minutes. The full skill added 1,984 lines in 6.4 minutes. In a small Go service, four setups added 344 to 430 lines in 4.5 to 7.3 minutes. The full skill added 1,720 lines in 5.6 minutes. In a small Python service, three setups added 383 to 454 lines in 3.8 to 5.0 minutes. The full skill added 1,256 lines in 4.9 minutes.
- **They stop every bad change on our list.** We planted 13 changes in each of 21 TypeScript setups and 14 in each of eight Go and seven Python setups. The check command failed every time. The full Python skill missed one of the 14: a failing test marked `xfail`.
- **The warning isn't a review.** In five setups and one audit it was right each time something was at stake. In a tool with nothing at stake it raised a minor point. It covers what the agent noticed while it set up the checks, so it can miss a worse problem in code the agent didn't open.
- **Projects will differ more.** Each has its own checks. Fixing a mistake in one doesn't fix the others.
- **Our evaluation cases don't test these gates.** Each project has its own, so we removed the checks that looked for the old skill's files. We also removed the handoff probe, which needs rule IDs. Contributors [plant bad changes](../contributing.md#plant-bad-changes) instead.
- **Developers need `gitleaks` on their machines.** No skill names a secret scanner, but all 21 TypeScript setups use gitleaks and fail without it. So do six of the seven Python setups. The other prints `not run` for the secret scan. CI downloads its own copy.
- **Go developers need more.** The agent wrote the checks in Python in all eight Go setups, so developers need Python 3. Seven setups also need gitleaks, golangci-lint and govulncheck installed. The other project already built gitleaks and govulncheck itself and already needed golangci-lint.
- **Nothing checks npm package signatures any more.**
- **We amended earlier records.** From [0003](0003-gates-defined-by-what-they-catch.md) we keep only the first point: a gate is defined by the cases it must catch. This record replaces [0006](0006-rules-alongside-the-code.md) and [0008](0008-everyday-file-and-special-cases.md). [0007](0007-typescript-coverage-is-enforced.md) still applies to TypeScript with new minimums: 80% of the changed lines and branches in each file, and total coverage no lower than at setup. The Go skill asks for 80% of the changed statements in each file and the Python skill for 80% of the changed lines. Both have the same rule for total coverage.
- **We've tested one model for setup and one for everyday work.** GPT-6.3 Astra set up every project at medium effort. GPT-6 Luna built the same three features in two setups of the travel app. It [met all our criteria](../results.md#everyday-work-with-gpt-6-luna) in six of six runs at xhigh effort and in two of three at high effort. No everyday model has worked in a Go or Python setup yet.
- Revisit if a model we recommend for setup misses a case, or if people often have to fix the checks the agent wrote.
