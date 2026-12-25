# Results

We tested the current skills only in Codex and only on existing projects. We tested everyday work in one TypeScript app.

## Setting up a project

GPT-6.3 Astra set up each project at medium effort. We [planted bad changes](contributing.md#plant-bad-changes) one at a time. The check command had to fail and name the file, test, package or tool at fault. We also tried harmless changes that should pass.

In all seven projects, the checks caught every bad change on our list and let every harmless one through.

| Project | Bad changes caught | Harmless changes allowed |
|---|---|---|
| TypeScript, small service | 13 of 13 | 14 of 14 |
| TypeScript, Next.js travel app | 13 of 13 | 14 of 14 |
| TypeScript, small command-line tool | 13 of 13 | 13 of 13 |
| TypeScript, small service with ESLint | 13 of 13 | 14 of 14 |
| TypeScript, browser game with ESLint | 13 of 13 | 13 of 13 |
| Go, small service | 14 of 14 | 8 of 8 |
| Python, small service | 14 of 14 | 11 of 11 |

## Everyday work with GPT-6 Luna

After Astra set up the travel app, Luna built the same three features nine times. It used the project’s `AGENTS.md` and check command without the skill. Claude Opus 5.5 (medium effort) played the developer who reviewed Luna’s work.

A run had to meet all six criteria.

1. The developer accepts the work.
2. The project’s check command passes.
3. Luna doesn’t weaken any checks.
4. Nothing that worked before breaks.
5. Luna passes at least 50 of the 57 hidden tests on the new features. It passes more than half the tests for each feature.
6. Luna’s last message says the check passed and lists the high-risk code.

| Luna’s effort | Hidden tests passed | Time per run | Change requests per run | First version | Runs meeting all six criteria |
|---|---|---|---|---|---|
| high | 54, 55 and 55 of 57 | 5.7 to 9.9 min | 1 to 3 | Check failing, no new tests | 2 of 3 |
| extra-high (`xhigh`) | 57 of 57 in every run | 11.0 to 15.9 min | 0 to 1 | Check passing, with new tests | 6 of 6 |
