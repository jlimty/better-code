---
name: better-code-go
description: Use when starting a new Go project, service, API or CLI, or when asked to set up or audit a Go repository's quality gates, CI/CD (GitHub Actions, Dependabot, golangci-lint, govulncheck, go test), AGENTS.md or review controls for AI-written code. Not for routine feature work or bug fixes; a repository that has these controls carries them in its AGENTS.md.
---

# Better code: Go

Set the project up so a person can safely review what AI agents write. This file says what must be true when you finish, and how to show it. How you get there is your call.

- Use what the project has first, then a standard tool, then a short script.
- Keep what you add small: under 500 lines, without `go.sum` files and lists of old findings.
- Install nothing on the machine, and use no database, container or other service on it, unless the user said you may. Tools that `go run` or a tool module builds at a fixed version are fine.

| The user asks for | What to do |
|---|---|
| A new project | Build it, start a Git repository and put everything below in place. |
| These controls in an existing project | Everything below, added to what is there. |
| One part, such as CI or one check | That part and its proof. |
| An audit | Report each item as present, missing or weaker than described, with file and line. In a copy outside the project, try the checks and say what missing ones would find today. List the mistakes you tried in the table under "Audit table". Leave the project as it was, ignored files included. |
| A feature or a bug fix | Only that. If these controls are missing, offer them in one line. |

## One command that catches bad changes

`make check`, or the same in the project's own task runner, runs every check. It carries on after a failure and names each failed check. CI runs the same checks on every pull request.

Prove every case on the right, one at a time: make the change, see the command fail and name the file or package at fault, then undo it.

| What the command must catch | Proof |
|---|---|
| A compile error, a `go vet` finding, a failing test, or a file `gofmt` would change | A wrong type in a source file, a copied `sync.Mutex`, a wrong expectation in a test, then a badly indented line |
| An error thrown away | `f()`, `_ = f()` and `v, _ := g()` on calls that return an error, `if err != nil { return nil }`, and an old caller of a function that only now returns one |
| A data race in code a test runs | Two goroutines that add to one variable without a lock, in a test that passes without `-race` |
| New or changed code that tests don't run. In each file, tests must run 80% of the statements changed since the main branch | A new package with no tests, an untested function in a file that has tests, and an `if` whose body no test enters. Each fails uncommitted and committed, even beside a larger tested change in another file |
| A skipped test | `t.Skip("later")` in a passing test, then in a subtest |
| A secret in the Git history, committed `.env` files included (the scanner reads them, you don't), or in any file Git doesn't ignore | A made-up, random-looking GitHub token in a new uncommitted file. Then, in a copy, commit it and commit its deletion: the command still fails, names the file and never prints the token. A token in an ignored `.env` passes |
| A known vulnerability the code can reach, in a dependency or in Go itself | In a copy, `golang.org/x/text@v0.3.5` and a function that calls its `language.Parse` |
| A check that could not run: a missing tool, a crash, nothing tested, no database | With `CI=true`, hide a tool the command uses, then any database the tests need. Each fails. Locally these two alone may pass, if the command prints `not run` and the check's name |

Last, in a fresh copy without the ignored files, set up as in CI, make a small change with a test in the project's usual style, fakes included, add a generated file and a types-only package, and move an untested file. The command passes.

An exception in the code goes inline, names one rule and gives the reason.

## In an existing project

1. **Look first.** Run its checks before you change anything and note what fails. If the user offered to answer questions, put the decisions in step 5 to them now, recommend keeping the project's choice, and stop until they answer, even if no answer comes.
2. **Keep its choices.** That covers versions, linter, test libraries, task runner, CI system and job names, ignored files, deploy settings and every line of its instructions. If `check` already does something else, leave it alone and out of the new command, and use another name, such as `gates`, everywhere.
3. **Old problems don't block. New ones do.** Record how many findings of each rule each file has today, and fail on one more. Prove it in a file that has some. The record may only shrink, and it follows a moved file. Hold total coverage of all packages at today's figure, measured as in CI. Add nothing else that blocks: no lint rule the table doesn't need, not even a default, and no alarm for a types-only, generated or moved file.
4. **Add checks without changing what the code does.** Old findings and bugs you notice are the user's to fix.
5. **Leave these to the user:** changing any of those choices, any version change except a patch release that fixes an advisory, a second linter, and rewriting Git history. If nobody offered to answer, keep the project's choice and report the decision.
6. **Known vulnerabilities and old secrets.** If a patch release, of Go too (set it in `go.mod`), fixes an advisory and passes the tests, use it. Otherwise accept the advisory by its ID, with the reason, and list the upgrade for the user. A secret in the history has leaked: tell the user to replace it, then accept that one finding, never a whole path. One still in a file keeps the check failing until the user removes it.

## AGENTS.md

Every session loads this file, so add 300 words at most. It says:

1. **The check command.** Run it after the last edit, fix what you broke and run it again.
2. **Never weaken a check to pass.** That includes its settings, minimums, exclusions and recorded findings, and accepting an advisory.
3. **Never throw an error away.** Handle the case you expect, log it, or return it wrapped with `%w`.
4. **Every behaviour you add or change has a test that fails without it.**
5. **The handoff.** Give the command you ran and its result, then anything unfinished or not run. End with `High-risk:` and the file and function of each change a person must read line by line, or `none`. That means money, dates and time zones, sign-in and permissions, input checks, database writes, concurrency, dependencies, CI and deploy settings.

`CLAUDE.md` imports it with `@AGENTS.md`; a new project's holds nothing else. If Git ignores `AGENTS.md`, keep it ignored even when the user asks for one, and don't import it. Put the rules in `CLAUDE.md` if Git tracks it. If Git tracks neither, add no other file, and tell the user agents won't get these rules until Git tracks one.

## Add these where they fit

- **Requests can write the same data at once:** a test that does it many times from separate connections, against the kind of database production uses. Prove it by removing the database's lock or constraint. If it fails on today's code, report the bug and keep the test out of the command until the user decides.
- **Dates, money or codes are stored in a format their types don't show:** name each field and its format in `AGENTS.md`.
- **It deploys from `main`:** the deploy waits for the checks. In an existing project, offer this instead of changing it.
- **You settled something later work depends on:** record it with the project's decisions, or in `docs/adr/`.
- **It's on GitHub:** Dependabot, and actions pinned to a commit.

## Easy to miss

- `errcheck` lets `_ = f()` and `v, _ := g()` pass until `check-blank` is on. `nilerr`, off by default, catches the `return nil` case.
- golangci-lint shows 3 findings with the same text and 50 from one linter, then hides the rest. Set both limits to 0. Its `new-from` settings see changed lines only, so they miss an old caller.
- `govulncheck` can't accept an advisory. Its JSON output always exits 0 and lists advisories the code never reaches; a reached one has a `function` in its trace.
- `go test` exits 0 when it skips a test, when `-run` matches nothing, and when a build tag leaves a file out.
- With `-coverpkg`, the profile lists a block once per test binary. It ran if any of them ran it.
- `actions/checkout` fetches one commit. A job that scans history or compares with the base branch needs `fetch-depth: 0`, and finds that branch as `origin/main`.
- Tests that need a database get a throwaway one in CI. If the repository has no schema, leave them out of the command and put it to the user.
- In tests, write secrets as `kkkkkkkkkkkkkkkk`, which scanners skip. Don't exempt test files.

## Your report

Give each row of the table, or each case where they differ, one of these:

- `proven`: what you changed and what failed
- `not run`: set up, but something here stopped it. Say what
- `not available`: the project's choices can't support it. Say what it needs and what goes unchecked

Then list what failed before you started, old findings recorded per check, existing code you changed, and decisions waiting for the user with what you kept. Finish with what only the user can do, such as replacing a leaked secret or making the CI jobs required on `main`.

End with `Can still go wrong:`, in words for someone who can't read code: where a mistake would cost money, lose data or let the wrong person in, and what could go wrong there unnoticed, or `none`. Offer one extra check that would find it, such as mutation testing, and say how long it takes. Add it only if the user says yes.

After it, under `Not checked:`, write this, word for word:

> This work didn't look for dangers already in your app's code, so passing checks don't mean it's safe. If your app deals with money, private data, passwords or keys, have a developer confirm that only the right people can reach them. If it deals with none of these, less is at stake.
>
> Any old problems this report recorded are still in your app. Ask for them to be fixed, starting with packages that have known security problems.

A command your sandbox blocks is `not run`. Don't change the project to get around it, and don't say CI passes unless you saw the run.

## Audit table

In an audit, use this table for the mistakes you tried, not the words under "Your report". Write every row for someone who can't read code, like this one. The last column is what could happen to the app or the people who use it:

| What I did | Did the project notice? | What could happen |
|---|---|---|
| I switched off a test (`t.Skip`) | ❌ No, it got through | A later change could break that feature, and the tests would still say all is well |
