#!/bin/sh
# Prints the eval cases of one skill to run, one name a line, for `make eval`
# (eval-stage) and scripts/eval-agent.sh alike.
#
#   sh scripts/eval-cases.sh CASES_DIR
#
# CASES_DIR is evals/<skill>. A case is a folder with a case.yaml or prompt.md.
# Each case is in one of two sets: brownfield when its folder has a brownfield
# file (a repository that already has code: the skill must stay out of a bug
# fix, or adopt the contract into what is there), greenfield otherwise.
#
# Environment: EVAL_SET picks the set (greenfield, the default; brownfield; or
# all), EVAL_CASE a shell glob over case names (default *). A case EVAL_CASE
# names exactly runs whatever its set. Prints nothing when no case matches.
set -eu

[ $# -eq 1 ] && [ -d "$1" ] || { echo "usage: eval-cases.sh CASES_DIR" >&2; exit 2; }
set_=${EVAL_SET:-greenfield}
case "$set_" in
  greenfield | brownfield | all) ;;
  *) echo "eval-cases: EVAL_SET is greenfield, brownfield or all, not '$set_'" >&2; exit 2 ;;
esac

for d in "$1"/*/; do
  c=$(basename "$d")
  [ -f "$d/case.yaml" ] || [ -f "$d/prompt.md" ] || continue
  # shellcheck disable=SC2254
  case "$c" in ${EVAL_CASE:-*}) ;; *) continue ;; esac
  if [ "${EVAL_CASE:-*}" != "$c" ] && [ "$set_" != all ]; then
    if [ -f "$d/brownfield" ]; then s=brownfield; else s=greenfield; fi
    [ "$s" = "$set_" ] || continue
  fi
  echo "$c"
done
