#!/bin/sh
# Collects the with-skill projects from an eval result and runs the gate check
# on them in GitHub Actions (scripts/eval-collect.sh, then scripts/eval-push.sh).
#
#   sh scripts/eval-gates.sh RESULT_JSON
set -eu

[ $# -eq 1 ] || { echo "eval-gates: usage: eval-gates.sh RESULT_JSON" >&2; exit 1; }
here=$(cd "$(dirname "$0")" && pwd)
# Explicit template so the directory honors TMPDIR on every platform.
out=$(mktemp -d "${TMPDIR:-/tmp}/tmp.XXXXXXXXXX")
trap 'rm -rf "$out"' EXIT
sh "$here/eval-collect.sh" "$1" "$out"
sh "$here/eval-push.sh" "$out"
