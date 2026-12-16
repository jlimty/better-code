#!/bin/sh
# Tests for the TypeScript mutation reporter, skills/better-code-typescript/
# templates/mutation-report.mjs. Each case runs the real reporter in a fresh
# directory and prints PASS or FAIL; exits 1 if any failed.
#
# Stryker itself needs no double: the Node reporter reads a prepared
# reports/mutation/mutation.json. The npm script chain from
# skills/better-code-typescript/references/typescript.md is run with a
# `stryker` double that fails, to show stale output cannot pass.
# Needs node; a missing one fails. Run from anywhere:
#   sh scripts/test-mutation-reports.sh
set -eu

here=$(cd "$(dirname "$0")" && pwd)
root=$(cd "$here/.." && pwd)
TS=$root/skills/better-code-typescript/templates/mutation-report.mjs
work=$(mktemp -d "${TMPDIR:-/tmp}/test-mutation-reports.XXXXXX")
trap 'rm -rf "$work"' EXIT
failures=0

pass() { echo "PASS $1"; }
fail() { echo "FAIL $1: $2"; failures=$((failures + 1)); }

command -v node > /dev/null 2>&1 || { echo "test-mutation-reports: node not found" >&2; exit 1; }

# expect CASE STATUS SUBSTRING...: the last run exited STATUS and its output
# (stdout and stderr) has every SUBSTRING.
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

# --- StrykerJS (TypeScript) ---

# stryker NAME JSON: a project in $d whose report holds JSON (no file when JSON
# is "-"), then runs the reporter.
stryker() {
  d=$work/ts-$1
  mkdir -p "$d/reports/mutation"
  [ "$2" = - ] || printf '%s\n' "$2" > "$d/reports/mutation/mutation.json"
  status=0
  out=$(cd "$d" && node "$TS" 2>&1) || status=$?
}

# mutant STATUS [LINE]: one Stryker mutant as JSON.
mutant() {
  printf '{"id":"%s","mutatorName":"EqualityOperator","status":"%s","location":{"start":{"line":%s,"column":1},"end":{"line":%s,"column":2}}}' \
    "${2:-1}" "$1" "${2:-1}" "${2:-1}"
}

stryker ts_killed "{\"files\":{\"src/a.ts\":{\"mutants\":[$(mutant Killed)]}}}"
expect ts_killed 0 'score: 1 of 1 killed'

stryker ts_survived "{\"files\":{\"src/a.ts\":{\"mutants\":[$(mutant Killed 3),$(mutant Survived 7)]}}}"
expect ts_survived 0 'score: 1 of 2 killed' 'src/a.ts:7 EqualityOperator (Survived)'

stryker ts_timeout "{\"files\":{\"src/a.ts\":{\"mutants\":[$(mutant Timeout)]}}}"
expect ts_timeout 0 'score: 1 of 1 killed'

stryker ts_survived_and_uncovered "{\"files\":{\"src/a.ts\":{\"mutants\":[$(mutant Survived 2),$(mutant NoCoverage 9)]}}}"
expect ts_survived_and_uncovered 0 'score: 0 of 2 killed' 'src/a.ts:2 EqualityOperator (Survived)' 'src/a.ts:9 EqualityOperator (NoCoverage)'

stryker ts_uncovered_only "{\"files\":{\"src/a.ts\":{\"mutants\":[$(mutant NoCoverage)]}}}"
expect ts_uncovered_only 1 'no mutant was tested'

stryker ts_errors_only "{\"files\":{\"src/a.ts\":{\"mutants\":[$(mutant CompileError),$(mutant RuntimeError 2)]}}}"
expect ts_errors_only 1 'no mutant was tested'

stryker ts_empty '{"files":{}}'
expect ts_empty 1 'no mutant was tested'

stryker ts_missing -
expect ts_missing 1 'reports/mutation/mutation.json not found'

stryker ts_malformed '{"files": {'
expect ts_malformed 1 'mutation: reports/mutation/mutation.json is not valid JSON'

stryker ts_no_files '{"schemaVersion":"2"}'
expect ts_no_files 1 'mutation: reports/mutation/mutation.json has no "files" object'

stryker ts_unknown_status "{\"files\":{\"src/a.ts\":{\"mutants\":[$(mutant Killed),$(mutant Exploded 4)]}}}"
expect ts_unknown_status 1 'mutation: src/a.ts:4 has unknown status "Exploded"'

# The npm script deletes the old report first and stops when Stryker fails, so
# a report from an earlier good run cannot pass a failed one.
d=$work/ts-stale
mkdir -p "$d/reports/mutation" "$d/scripts" "$d/node_modules/.bin"
printf '{"files":{"src/a.ts":{"mutants":[%s]}}}\n' "$(mutant Killed)" > "$d/reports/mutation/mutation.json"
cp "$TS" "$d/scripts/mutation-report.mjs"
printf '#!/bin/sh\necho "stryker double: failing" >&2\nexit 1\n' > "$d/node_modules/.bin/stryker"
chmod +x "$d/node_modules/.bin/stryker"
REF=$root/skills/better-code-typescript/references/typescript.md
script=$(awk '
  /^## package\.json scripts$/ { sec = 1; next }
  sec && /^```json$/ { in_block = 1; next }
  in_block && /^```$/ { exit }
  in_block { print }
' "$REF" | node -e '
  const data = JSON.parse(require("fs").readFileSync(0, "utf8"));
  const cmd = data && data.scripts && data.scripts.mutation;
  if (typeof cmd !== "string" || !cmd) process.exit(1);
  process.stdout.write(cmd);
')
status=0
out=$(cd "$d" && PATH="$d/node_modules/.bin:$PATH" sh -c "$script" 2>&1) || status=$?
if [ "$status" -ne 0 ] && [ ! -e "$d/reports/mutation/mutation.json" ]; then
  case $out in *score:*) fail ts_stale_report "a score was printed: $out" ;; *) pass ts_stale_report ;; esac
else
  fail ts_stale_report "exit $status; output: $out"
fi

if [ "$failures" -gt 0 ]; then
  echo "$failures failed"
  exit 1
fi
echo "all passed"
