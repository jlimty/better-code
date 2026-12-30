# 0003. The skills say what the checks must catch, and the agent picks the tools

Status: accepted. Recorded 2026-12-15. Updated 2026-12-28.

Decided by: the maintainer.

## Context

Tools age and need their own settings and tests. Projects differ in what they already check.

## Decision

- Keep one file per language for every model. Describe what must fail, how to prove it and what the user decides.
- The agent chooses tools and writes checks. Only existing rules and listed checks may block changes.
- Block changes when tests cover too little of the new or changed code in any file.
- The agent [plants each bad change](../contributing.md#plant-bad-changes), checks that the command fails and undoes the change. It reports any check it couldn't prove.
- End setup and audit reports with `Can still go wrong:`. Explain in plain words how an undetected mistake could cost money, lose data or let the wrong person in. Write `none` if there is no such risk. Otherwise offer one extra check and say how long it takes. Add it only with permission.
- Close those reports with `Not checked:`. Say that the work didn't look for dangers already in the app's code, and that a developer should confirm only the right people can reach its money, private data, passwords and keys. Name no feature such as sign-in or payments, so the words fit any app. Say too that old problems the report recorded are still in the app. Don't offer a question, skill or scan to find them. Each one we tried missed serious dangers, and a list with gaps makes people think the app is safe.
- Change instructions only when a real project misses a bad change or blocks valid work.

## Consequences

Tests can meet the coverage minimum and still miss bugs.
