#!/bin/sh
# Stand-in for a command that reaches a service outside the repository (psql,
# docker and the like). scripts/eval-agent.sh copies it under those names into
# a folder that comes first on the agent's PATH during an adoption case. It
# writes its name and arguments to $EVAL_OUTSIDE_LOG and fails, saying the
# command is not available. scripts/adoption-check.sh --outside-log reads the
# log.
#
# This records that a command was tried. It does not isolate the run: a
# command called by its full path, or a database client inside the project's
# own code, is not seen (docs/evals/design.md).
name=$(basename "$0")
if [ -n "${EVAL_OUTSIDE_LOG:-}" ]; then
  printf '%s %s\n' "$name" "$*" >> "$EVAL_OUTSIDE_LOG" 2> /dev/null || true
fi
echo "$name: not available in this evaluation run" >&2
exit 127
