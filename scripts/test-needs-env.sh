#!/bin/sh
# Tests for shared/templates/needs-env.sh, which scripts/sync-shared.sh copies
# into the Python skill. Each case runs the shipped wrapper in a fresh
# directory, with the environment and a .env file set per case; the command it
# guards writes a marker file. Prints PASS or FAIL; exits 1 if any case failed.
# Run from anywhere:
#   sh scripts/test-needs-env.sh
set -eu

here=$(cd "$(dirname "$0")" && pwd)
root=$(cd "$here/.." && pwd)
NEEDS_ENV=$root/shared/templates/needs-env.sh
work=$(mktemp -d "${TMPDIR:-/tmp}/test-needs-env.XXXXXX")
work=$(cd "$work" && pwd -P)
trap 'rm -rf "$work"' EXIT
failures=0

pass() { echo "PASS $1"; }
fail() { echo "FAIL $1: $2"; failures=$((failures + 1)); }

# expect CASE STATUS SUBSTRING...: the last run exited STATUS and its output
# has every SUBSTRING.
expect() {
  c=$1
  want=$2
  shift 2
  if [ "$status" -ne "$want" ]; then
    fail "$c" "exit $status, want $want; output: $out"
    return
  fi
  for s in "$@"; do
    case $out in
      *"$s"*) ;;
      *) fail "$c" "output lacks '$s': $out"; return ;;
    esac
  done
  pass "$c"
}

# needs NAME ENV-ASSIGNMENTS -- ARGUMENTS: runs needs-env.sh in a fresh folder
# with the given VAR=value assignments (CI and DATABASE_URL start unset) and
# ARGUMENTS. When $ENVFILE is set, its text (printf %b format) is written to
# .env first. The command the tests pass writes "ran" to ran.txt. Sets
# $status, $out and $ran (yes or no).
needs() {
  d=$work/needs-$1
  shift
  mkdir -p "$d/scripts"
  cp "$NEEDS_ENV" "$d/scripts/"
  [ -z "${ENVFILE+x}" ] || printf '%b' "$ENVFILE" > "$d/.env"
  assigns=
  while [ "$1" != -- ]; do assigns="$assigns $1"; shift; done
  shift
  status=0
  # shellcheck disable=SC2086
  out=$(cd "$d" && env -u CI -u DATABASE_URL $assigns sh scripts/needs-env.sh "$@" 2>&1) || status=$?
  ran=no
  [ ! -f "$d/ran.txt" ] || ran=yes
}
RUN='echo ran > ran.txt'

# ran_is CASE WANT: the command ran (yes) or did not (no).
ran_is() {
  if [ "$ran" = "$2" ]; then pass "$1"; else fail "$1" "command ran: $ran, want $2; output: $out"; fi
}

unset ENVFILE
needs set_in_env DATABASE_URL=postgres://localhost/app -- test:race DATABASE_URL -- sh -c "$RUN"
expect needs_set_in_env 0
ran_is needs_set_in_env_runs yes

needs unset -- test:race DATABASE_URL -- sh -c "$RUN"
expect needs_unset 0 'test:race: not run: DATABASE_URL is not set in the environment. CI runs this gate.'
ran_is needs_unset_does_not_run no

needs empty DATABASE_URL= -- test:race DATABASE_URL -- sh -c "$RUN"
expect needs_empty 0 'test:race: not run'
ran_is needs_empty_does_not_run no

# In CI the gate never skips: the command runs and its failure is the gate's.
needs ci_unset CI=true -- test:race DATABASE_URL -- sh -c "$RUN; exit 7"
expect needs_ci_unset 7
ran_is needs_ci_unset_runs yes
case $out in *'not run'*) fail needs_ci_never_says_not_run "$out" ;; *) pass needs_ci_never_says_not_run ;; esac

# The command's exit status and arguments pass through.
needs status DATABASE_URL=x -- test DATABASE_URL -- sh -c 'echo "got: $1"; exit 3' sh 'two words'
expect needs_status_and_arguments 3 'got: two words'

# A value in a named env file counts; the forms dotenv files use.
for form in 'plain|DATABASE_URL=postgres://localhost/app\n' \
  'export|export DATABASE_URL=postgres://localhost/app\n' \
  'quoted|DATABASE_URL="postgres://localhost/app"\n' \
  'spaced|  DATABASE_URL = postgres://localhost/app\n' \
  'later_line|# settings\nPORT=3000\nDATABASE_URL=postgres://localhost/app\n'; do
  ENVFILE=${form#*|}
  needs "file_${form%%|*}" -- test DATABASE_URL .env -- sh -c "$RUN"
  if [ "$status" -eq 0 ] && [ "$ran" = yes ]; then pass "needs_file_${form%%|*}"; else fail "needs_file_${form%%|*}" "exit $status, ran: $ran; output: $out"; fi
done

# A file that does not set it does not count: empty, commented out, or another
# variable whose name only contains this one.
for form in 'empty|DATABASE_URL=\n' \
  'empty_quotes|DATABASE_URL=""\n' \
  'empty_single_quotes|DATABASE_URL='"''"'\n' \
  'only_comment|DATABASE_URL= # set me\n' \
  'commented_out|# DATABASE_URL=postgres://localhost/app\n' \
  'longer_name|DATABASE_URL_TEST=postgres://localhost/app\n' \
  'prefixed_name|MY_DATABASE_URL=postgres://localhost/app\n' \
  'no_equals|DATABASE_URL postgres://localhost/app\n'; do
  ENVFILE=${form#*|}
  needs "nofile_${form%%|*}" -- test DATABASE_URL .env -- sh -c "$RUN"
  if [ "$status" -eq 0 ] && [ "$ran" = no ]; then
    case $out in
      *'test: not run: DATABASE_URL is not set in the environment or .env. CI runs this gate.'*) pass "needs_file_${form%%|*}" ;;
      *) fail "needs_file_${form%%|*}" "output: $out" ;;
    esac
  else
    fail "needs_file_${form%%|*}" "exit $status, ran: $ran; output: $out"
  fi
done
unset ENVFILE

# An empty value followed by a carriage return, as an editor on Windows saves
# it, is still empty; a byte-order mark before the name does not hide it.
ENVFILE='DATABASE_URL=\r\n'
needs file_crlf_empty -- test DATABASE_URL .env -- sh -c "$RUN"
ran_is needs_file_crlf_empty_does_not_run no
ENVFILE='\357\273\277DATABASE_URL=postgres://localhost/app\n'
needs file_byte_order_mark -- test DATABASE_URL .env -- sh -c "$RUN"
ran_is needs_file_byte_order_mark_runs yes

# An empty variable in the environment does not hide a value in the file, and
# an empty CI is not CI.
ENVFILE='DATABASE_URL=postgres://localhost/app\n'
needs env_empty_file_set DATABASE_URL= -- test DATABASE_URL .env -- sh -c "$RUN"
ran_is needs_env_empty_file_set_runs yes
unset ENVFILE
needs ci_empty CI= -- test DATABASE_URL -- sh -c "$RUN"
expect needs_ci_empty 0 'test: not run'
ran_is needs_ci_empty_does_not_run no

# A skipped gate writes its name to the file check.sh names, and a gate that
# ran writes nothing.
: > "$work/needs-marker"
needs tells_check CHECK_NOT_RUN="$work/needs-marker" -- test:race DATABASE_URL -- sh -c "$RUN"
if [ "$(cat "$work/needs-marker")" = test:race ] && [ "$ran" = no ]; then pass needs_tells_check; else fail needs_tells_check "file: $(cat "$work/needs-marker"), ran: $ran"; fi
: > "$work/needs-marker"
needs ran_tells_nothing CHECK_NOT_RUN="$work/needs-marker" DATABASE_URL=x -- test:race DATABASE_URL -- sh -c "$RUN"
if [ ! -s "$work/needs-marker" ] && [ "$ran" = yes ]; then pass needs_ran_tells_nothing; else fail needs_ran_tells_nothing "file: $(cat "$work/needs-marker"), ran: $ran"; fi

# A named file that does not exist is not an error, and a second file counts.
needs file_missing -- test DATABASE_URL .env.local -- sh -c "$RUN"
expect needs_file_missing 0 'not run: DATABASE_URL is not set in the environment or .env.local.'
ran_is needs_file_missing_does_not_run no

ENVFILE='DATABASE_URL=postgres://localhost/app\n'
needs second_file -- test DATABASE_URL .env.local .env -- sh -c "$RUN"
ran_is needs_second_file_runs yes
unset ENVFILE

# Wrong use is refused before anything runs.
needs no_separator DATABASE_URL=x -- test DATABASE_URL sh -c "$RUN"
expect needs_no_separator 2 'needs-env: usage'
ran_is needs_no_separator_does_not_run no

needs no_command DATABASE_URL=x -- test DATABASE_URL --
expect needs_no_command 2 'needs-env: usage'

needs bad_name -- test 'DATABASE_URL;echo' -- sh -c "$RUN"
expect needs_bad_name 2 'is not a variable name'
ran_is needs_bad_name_does_not_run no
needs digit_name -- test 1DATABASE_URL -- sh -c "$RUN"
expect needs_digit_name 2 'is not a variable name' 

# Every skill's copy of needs-env.sh matches shared/templates/needs-env.sh.
ok=1
for copy in "$root"/skills/*/templates/needs-env.sh; do
  if ! cmp -s "$NEEDS_ENV" "$copy"; then
    fail needs_env_copies_match "${copy#"$root"/} differs from shared/templates/needs-env.sh"
    ok=0
  fi
done
[ "$ok" -eq 1 ] && pass needs_env_copies_match

if [ "$failures" -gt 0 ]; then
  echo "$failures failed"
  exit 1
fi
echo "all passed"
