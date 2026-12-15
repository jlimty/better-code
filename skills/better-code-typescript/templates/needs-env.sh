#!/bin/sh
# For a gate that needs a service of the project's own, such as a database:
# runs the gate where the service is configured, and says "not run" where it
# is not. Copy to scripts/needs-env.sh and put it in front of the gate's
# command (in package.json or a Makefile):
#
#   "test:race": "sh scripts/needs-env.sh test:race DATABASE_URL -- vitest run test/concurrency.test.ts"
#   "test": "sh scripts/needs-env.sh test DATABASE_URL .env -- sh -c 'vitest run --coverage; s=$?; node scripts/coverage-critical.mjs || s=1; exit $s'"
#   test-race: @sh scripts/needs-env.sh test-race TEST_DATABASE_URL -- uv run pytest tests/test_concurrency.py
#
#   sh scripts/needs-env.sh GATE VARIABLE [ENV-FILE...] -- COMMAND [ARGUMENT...]
#
# The service counts as configured when VARIABLE has a value in the
# environment, or in one of the ENV-FILEs: name the files the tests load
# themselves (.env, .env.local). The file is only read to see whether the
# variable is set. Its values are not passed on; the tests load them as before.
#
#   configured          COMMAND runs, and its exit status is this script's
#   not configured      prints "GATE: not run: ..." and exits 0, and tells the
#                       check command (via $CHECK_NOT_RUN) to list the gate as
#                       not run
#   CI is set           COMMAND always runs. In CI a gate does not skip: with
#                       no service the tests themselves have to fail. A CI
#                       system that does not set CI itself has to be given
#                       CI=true, or the job passes without running anything.
#
# Use it on a gate that cannot pass without the service. Where only a few of a
# gate's tests need it, the rest would be skipped too: move those few to a
# gate of their own first.
set -u

usage() {
  echo "needs-env: usage: sh scripts/needs-env.sh GATE VARIABLE [ENV-FILE...] -- COMMAND [ARGUMENT...]" >&2
  exit 2
}

[ $# -ge 4 ] || usage
gate=$1
var=$2
shift 2
case $var in
  '' | [0-9]* | *[!A-Za-z0-9_]*) echo "needs-env: '$var' is not a variable name" >&2; exit 2 ;;
esac

# in_file FILE: FILE sets $var to a value that is not empty. Reads lines of
# the form VAR=value, with an optional "export", spaces around "=" and quotes.
in_file() {
  [ -f "$1" ] || return 1
  awk -v var="$var" '
    # A UTF-8 byte-order mark, compared as bytes: macOS awk in a UTF-8 locale
    # does not match it with a regular expression.
    BEGIN { bom = "\357\273\277" }
    {
      line = $0
      if (NR == 1 && index(line, bom) == 1) line = substr(line, length(bom) + 1)
      sub(/^[ \t]+/, "", line)
      sub(/^export[ \t]+/, "", line)
      if (index(line, var) != 1) next
      rest = substr(line, length(var) + 1)
      if (rest !~ /^[ \t]*=/) next
      sub(/^[ \t]*=[ \t]*/, "", rest)
      sub(/[ \t\r]+$/, "", rest)
      if (rest ~ /^#/) next
      if (rest == "" || rest == "\"\"" || rest == "\047\047") next
      found = 1
    }
    END { exit !found }
  ' "$1"
}

configured=
eval "value=\${$var:-}"
[ -z "$value" ] || configured=1
files=
while [ $# -gt 0 ] && [ "$1" != -- ]; do
  in_file "$1" && configured=1
  files="$files $1"
  shift
done
[ $# -ge 2 ] || usage
shift

if [ -z "$configured" ] && [ -z "${CI:-}" ]; then
  where="the environment"
  [ -z "$files" ] || where="the environment or$files"
  echo "$gate: not run: $var is not set in $where. CI runs this gate." >&2
  # The check command (scripts/check.sh or `make check`) reads this file to
  # list the gate as not run.
  [ -z "${CHECK_NOT_RUN:-}" ] || echo "$gate" >> "$CHECK_NOT_RUN"
  exit 0
fi

exec "$@"
