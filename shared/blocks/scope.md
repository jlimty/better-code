## Scope

How much of this skill applies depends on the task:

| Task | What applies |
|---|---|
| A new repository | The whole contract. |
| The user asks to adopt these controls in an existing repository | The whole contract, added to what is there: merge into its check command, CI and instruction files, and keep their content. Read [references/adoption.md](references/adoption.md) first: each gate starts from the repository's current state. |
| The user asks for one part (CI, one gate, `AGENTS.md`) | That part only, built on the controls the repository already has, and the verify step for each gate you add or change. In an existing repository, first read what [references/adoption.md](references/adoption.md) says about that part. |
| The user asks for an audit or a review of the controls | A report: each contract item as present, missing or weaker than described, with the file and line. Change nothing unless asked, and leave nothing behind: when you finish, the folder holds the same files as when you started, ignored ones included. Run the repository's existing checks in a copy outside it (a clone in a temporary folder, dependencies installed there) and report what each printed. A check you cannot run that way is `not run`, with the reason. |
| Feature work or a bug fix in a repository that already has the contract | The repository's `AGENTS.md`. Add nothing from here again. |
| Feature work or a bug fix in a repository without the contract | Do the task. Add no contract file, gate, CI job or instruction file. In your final message, say in a line or two which controls are missing and offer to add them. |

The user's request and the repository's own instruction files come first, then any other skill that sets how the work is done (planning, test-first, review). This skill adds controls to a repository and replaces none of those.

Paths under `references/` and `templates/` are relative to the folder this file is in, not to the project you are working on. Copy a template file as it is (`cp`, or your file tools where the shell cannot read this folder), then change only what this skill says to change; do not retype it.
