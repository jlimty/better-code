#!/bin/sh
# Collects the with-skill projects from an eval result and runs the gate check
# on them in GitHub Actions (scripts/eval-collect.sh, then scripts/eval-push.sh).
#
#   sh scripts/eval-gates.sh RESULT_JSON [CASES_DIR]
#
# CASES_DIR (evals/<skill>) lets a case's verify/ folder go along with its runs.
set -eu

[ $# -eq 1 ] || [ $# -eq 2 ] || { echo "eval-gates: usage: eval-gates.sh RESULT_JSON [CASES_DIR]" >&2; exit 1; }
here=$(cd "$(dirname "$0")" && pwd)
# Explicit template so the directory honors TMPDIR on every platform.
out=$(mktemp -d "${TMPDIR:-/tmp}/tmp.XXXXXXXXXX")
trap 'rm -rf "$out"' EXIT
sh "$here/eval-collect.sh" "$1" "$out" ${2:+"$2"}
sh "$here/eval-push.sh" "$out"
