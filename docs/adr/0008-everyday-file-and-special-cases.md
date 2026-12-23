# 0008. Project instructions are split into an everyday file and special cases

Status: replaced by [0009](0009-typescript-skill-is-a-contract.md) on 2026-12-23. Recorded 2026-12-22. The TypeScript skill (since 2026-12-22) and the Go and Python skills (since 2026-12-23) add at most 300 words to `AGENTS.md` and no second file.

Decided by: Jason Lim.

## Context

Agents load `AGENTS.md` every session. On 19 December, better-code setup added 1,156 words to a travel app's own 146. We thought that was too much for a lower-tier model. We ran the same feature task eight times on a test copy. About a third of the instructions never applied. They covered cases such as default secrets, error fallbacks and concurrent writes.

We had tried a separate file once before with GPT-6 Luna at medium effort ([first field note](../index.html), section 7). It didn't help. In all four attempts, Luna read the entire second file before its first edit. Luna passed 10 of 20 hidden checks with two files and 15 of 20 with the full guide. One ticket accounted for the entire difference. It depends on reading a stored date correctly.

On 22 December we tried again at high effort. When the instructions named the second file near the top, Luna opened it before writing code in five of five runs. When the instructions named it at the end with slightly different wording, Luna did so in one of two runs. Luna followed the rules about as well as with one long file. It took about as long.

## Decision

- **`AGENTS.md` contains only instructions needed for nearly every change.** The rest go in `docs/special-cases.md`. We kept every rule.
- **Near the top, `AGENTS.md` lists each section of the second file and when to read it.** It links to the file. It never imports it because an import loads the file every session.
- **The project keeps its own instructions.** better-code adds to them without shortening them.

Turned down:

- **One shorter file.** Agents would lose details on how to follow rarely used rules.
- **Deleting rules that never applied in the runs.** Other work can still need them.
- **Putting rules in the gates' error messages.** Agents would learn those rules only after a check failed.

## Consequences

- **The file agents always load is about half as long.** In two setups on 22 December, better-code added 555 and 558 words to the same app's file.
- **We haven't seen better or faster work with two files.** Luna usually reads the entire second file when it opens it. In those runs it read about as much as before.
- **Agents need directions to find rules in the second file.** While splitting the file, we left out the directions for six rules and had to add them back. When you add a section, say when to read it.
- Projects with the long file keep it.
- This replaces the end of the first field note, where we said we'd keep the full guide.
- **Luna opened the second file before writing code in both runs after a real setup.** We ran Luna twice at high effort in a project set up with the final wording. Both runs passed every check ([results](../results.md#two-file-project-instructions-22-december-2026)).
- Revisit if agents skip the second file or do worse with two files than with one.
