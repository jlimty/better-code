#!/bin/sh
# The check command: runs every gate named on the command line, in order, even
# after one fails, so a failing test cannot hide what audit or secrets finds.
# Copy to scripts/check.sh and name the gates in package.json:
#
#   "check": "sh scripts/check.sh format:check lint typecheck test audit secrets rules"
#
# Each gate is a package.json script. It runs through the package manager that
# started this script (npm, pnpm, yarn or bun); run directly, the lock file
# decides, and npm is the default.
#
# The last lines name what needs attention:
#   check: not run: secrets       the gate exited 0 but checked nothing here;
#                                 CI has to run it
#   check: failed: lint audit     exit 1
#
# A gate says it was not run by writing a line to the file named in
# $CHECK_NOT_RUN, which this script sets for each gate. scripts/secrets.sh and
# scripts/needs-env.sh do that. Whether a gate may skip is the gate's own
# decision; both of those run, or fail, when the CI variable is set. A gate's
# output is not read, so its colours and any prefix on its lines do not matter.
set -u

[ $# -gt 0 ] || { echo "check: name at least one gate, e.g. sh scripts/check.sh lint test" >&2; exit 2; }

pm=${npm_config_user_agent:-}
pm=${pm%%/*}
case $pm in
  npm | pnpm | yarn | bun) ;;
  *)
    if [ -f pnpm-lock.yaml ]; then pm=pnpm
    elif [ -f yarn.lock ]; then pm=yarn
    elif [ -f bun.lock ] || [ -f bun.lockb ]; then pm=bun
    else pm=npm
    fi ;;
esac

tmp=$(mktemp -d "${TMPDIR:-/tmp}/check.XXXXXX") || exit 1
trap 'rm -rf "$tmp"' EXIT
trap 'exit 130' HUP INT TERM

failed=
skipped=
for gate in "$@"; do
  echo "check: $gate"
  : > "$tmp/not-run"
  if ! CHECK_NOT_RUN="$tmp/not-run" "$pm" run "$gate"; then
    failed="$failed $gate"
  elif [ -s "$tmp/not-run" ]; then
    skipped="$skipped $gate"
  fi
done

[ -z "$skipped" ] || echo "check: not run:$skipped" >&2
if [ -n "$failed" ]; then
  echo "check: failed:$failed" >&2
  exit 1
fi
