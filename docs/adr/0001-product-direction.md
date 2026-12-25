# 0001. Existing projects and TypeScript come first, and the skills give advice

Status: accepted. Recorded 2026-12-13. Updated 2026-12-23.

Decided by: the maintainer.

## Context

Most users already have a repository. A standard layout would undo choices they made there. One person maintains the skills.

## Decision

- Favour existing projects when their needs conflict with those of new projects.
- Prioritise TypeScript, then Go and Python.
- Keep the project's tools, versions, scripts and ignored files. Let users decide how to plan, write and review code.
- Require permission to install tools on the machine or use local services. Each skill lists its exceptions for project tools.
- Say what we tested and what we left untested.

## Consequences

Judge skill changes first on existing projects. Go and Python may lag behind TypeScript. Developers may need to [install tools](../../README.md#what-you-need) themselves.

Revisit language support as more contributors join. Reconsider the priority of existing projects if most users start new ones.
