#!/bin/sh
# Tests for skills/better-code-typescript/templates/coverage-critical.mjs. Each
# case builds a project in a fresh directory and runs the shipped gate with a
# Vitest double at node_modules/vitest/vitest.mjs, then prints PASS or FAIL.
# Exits 1 if any case failed.
#
# The double checks the arguments the gate must pass (run, the listed test
# files, coverage on and limited to the entry's path, every threshold 0, the
# report locations), records them, and writes what vitest-double.json says
# for that path: the test files that ran (default: the listed ones; a
# "testsJson" object is written verbatim as the test report, false writes none), a
# json-summary coverage report (built from counts, given verbatim as
# "summary", or none), and the exit status. Needs node; a
# missing one fails. Run from anywhere:
#   sh scripts/test-typescript-coverage.sh
set -eu

here=$(cd "$(dirname "$0")" && pwd)
root=$(cd "$here/.." && pwd)
GATE=$root/skills/better-code-typescript/templates/coverage-critical.mjs
work=$(mktemp -d "${TMPDIR:-/tmp}/test-typescript-coverage.XXXXXX")
trap 'rm -rf "$work"' EXIT
failures=0

pass() { echo "PASS $1"; }
fail() { echo "FAIL $1: $2"; failures=$((failures + 1)); }

command -v node > /dev/null 2>&1 || { echo "test-typescript-coverage: node not found" >&2; exit 1; }

cat > "$work/vitest-double.mjs" <<'JS'
// Vitest double for coverage-critical.mjs: see scripts/test-typescript-coverage.sh.
import { appendFileSync, readFileSync, writeFileSync } from "node:fs";
import { join, resolve } from "node:path";

const args = process.argv.slice(2);
const opt = (name) => args.find((a) => a.startsWith(`--${name}=`))?.slice(name.length + 3);
const fail = (m) => {
	console.error(`vitest double: ${m}`);
	process.exit(97);
};
if (args[0] !== "run") fail(`expected "run", got ${args[0]}`);
if (args.some((a) => a === "--exclude" || a.startsWith("--exclude="))) {
	fail(`must not pass --exclude on CLI (overrides project test.exclude): ${args.join(" ")}`);
}
const tests = args.slice(1).filter((a) => !a.startsWith("--"));
const config = opt("config");
const include = opt("coverage.include");
const dir = opt("coverage.reportsDirectory");
const json = opt("outputFile.json");
if (!include || !dir || !json) fail(`missing coverage.include, reportsDirectory or outputFile.json: ${args.join(" ")}`);
if (opt("coverage.enabled") !== "true") fail("coverage is not enabled");
if (opt("coverage.reporter") !== "json-summary") fail("no json-summary coverage reporter");
for (const k of ["lines", "branches", "functions", "statements"]) {
	if (opt(`coverage.thresholds.${k}`) !== "0") fail(`threshold ${k} is not switched off`);
}
appendFileSync("vitest-double.log", `${JSON.stringify({ include, tests, ...(config !== undefined ? { config } : {}) })}\n`);
const scenario = JSON.parse(readFileSync("vitest-double.json", "utf8"))[include];
if (!scenario) fail(`no scenario for ${include}`);
const ran = scenario.ran ?? tests;
if (typeof scenario.testsJson === "object") {
	writeFileSync(json, JSON.stringify(scenario.testsJson));
} else if (scenario.testsJson !== false) {
	writeFileSync(json, JSON.stringify({ testResults: ran.map((name) => ({ name: resolve(name) })) }));
}
const pct = (c, t) => (t === 0 ? 100 : Math.round((10000 * c) / t) / 100);
const metric = ([covered, total]) => ({ total, covered, skipped: 0, pct: pct(covered, total) });
if (scenario.summary) {
	writeFileSync(join(dir, "coverage-summary.json"), JSON.stringify(scenario.summary));
} else if (scenario.lines) {
	const total = { lines: metric(scenario.lines), branches: metric(scenario.branches ?? [0, 0]) };
	total.statements = total.lines;
	total.functions = total.lines;
	const summary = { total };
	if (scenario.lines[1] > 0) summary[resolve(include.replace("*", "x"))] = total;
	writeFileSync(join(dir, "coverage-summary.json"), JSON.stringify(summary));
}
process.exit(scenario.status ?? 0);
JS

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

# project NAME ENTRIES SCENARIOS: a project in $d whose package.json has
# ENTRIES as "criticalCoverage" (omitted when ENTRIES is "-"), the double, and
# SCENARIOS as vitest-double.json. test/a.test.ts and test/b.test.ts exist.
project() {
  d=$work/$1
  mkdir -p "$d/scripts" "$d/node_modules/vitest" "$d/test"
  cp "$GATE" "$d/scripts/coverage-critical.mjs"
  cp "$work/vitest-double.mjs" "$d/node_modules/vitest/vitest.mjs"
  : > "$d/test/a.test.ts"
  : > "$d/test/b.test.ts"
  if [ "$2" = - ]; then
    printf '{"name":"p","type":"module"}\n' > "$d/package.json"
  else
    printf '{"name":"p","type":"module","criticalCoverage":%s}\n' "$2" > "$d/package.json"
  fi
  printf '%s\n' "$3" > "$d/vitest-double.json"
}

# gate [SCRIPT]: runs the gate (or SCRIPT) in $d.
gate() {
  status=0
  out=$(cd "$d" && node "${1:-scripts/coverage-critical.mjs}" 2>&1) || status=$?
}

A='{"path":"src/a.ts","tests":["test/a.test.ts"],"min":95}'

project at_floor "[$A]" '{"src/a.ts":{"lines":[95,100],"branches":[19,20]}}'
gate
expect at_floor 0 'src/a.ts from test/a.test.ts: lines 95%, branches 95% (min 95%) ok'
case $(cat "$d/vitest-double.log") in
  '{"include":"src/a.ts","tests":["test/a.test.ts"]}') pass only_listed_tests_run ;;
  *) fail only_listed_tests_run "double saw: $(cat "$d/vitest-double.log")" ;;
esac

# A copy whose line comparison is strict reports the floor as BELOW, so at_floor pins it.
sed 's/lines\.covered \* 100 >= min \* lines\.total/lines.covered * 100 > min * lines.total/' "$d/scripts/coverage-critical.mjs" > "$d/scripts/broken.mjs"
if cmp -s "$d/scripts/coverage-critical.mjs" "$d/scripts/broken.mjs"; then
  fail broken_comparison_detected "the comparison in the gate was not found to break"
else
  gate scripts/broken.mjs
  expect broken_comparison_detected 0 'BELOW (reported, not enforced)'
fi

project below_floor "[$A]" '{"src/a.ts":{"lines":[94,100],"branches":[20,20]}}'
gate
expect below_floor 0 'lines 94%, branches 100% (min 95%) BELOW (reported, not enforced)'

# 23749 of 25000 lines is 94.996%, which the summary's pct rounds to 95.
project below_floor_rounding "[$A]" '{"src/a.ts":{"lines":[23749,25000],"branches":[0,0]}}'
gate
expect below_floor_rounding 0 'src/a.ts' 'BELOW'

project low_branch "[$A]" '{"src/a.ts":{"lines":[100,100],"branches":[1,2]}}'
gate
expect low_branch 0 'lines 100%, branches 50% (min 95%) BELOW (reported, not enforced)'

project no_branches "[$A]" '{"src/a.ts":{"lines":[100,100],"branches":[0,0]}}'
gate
expect no_branches 0 'branches n/a (min 95%) ok'

project missing_config - '{}'
gate
expect missing_config 1 'package.json has no "criticalCoverage" entries'

project no_match "[$A]" '{"src/a.ts":{"lines":[0,0]}}'
gate
expect no_match 1 'src/a.ts: matched no measured file'

project empty_selection '[{"path":"src/a.ts","tests":[],"min":95}]' '{}'
gate
expect empty_selection 1 'bad entry'

project missing_test_file '[{"path":"src/a.ts","tests":["test/nope.test.ts"],"min":95}]' '{}'
gate
expect missing_test_file 1 'test file test/nope.test.ts does not exist'

project failed_tests "[$A]" '{"src/a.ts":{"status":1,"lines":[100,100]}}'
gate
expect failed_tests 1 'src/a.ts: its tests failed (exit 1)'

project missing_summary "[$A]" '{"src/a.ts":{}}'
gate
expect missing_summary 1 'src/a.ts: Vitest wrote no coverage summary'

project missing_test_report "[$A]" '{"src/a.ts":{"testsJson":false,"lines":[100,100]}}'
gate
expect missing_test_report 1 'src/a.ts: Vitest wrote no test report'

# Extra test files (a filter is a substring, so test/a.test.ts.bak or a copy
# under .stryker-tmp/ would match) must not supply the score.
project extra_test_files "[$A]" '{"src/a.ts":{"ran":["test/a.test.ts","test/b.test.ts"],"lines":[100,100]}}'
gate
expect extra_test_files 1 'other test files ran too'

# Every listed file must have run: an empty or partial list of results means
# the coverage came from fewer tests than the entry names, or from none.
project no_tests_ran "[$A]" '{"src/a.ts":{"ran":[],"lines":[100,100]}}'
gate
expect no_tests_ran 1 'src/a.ts: listed test files did not run (test/a.test.ts)'

AB='{"path":"src/a.ts","tests":["test/a.test.ts","test/b.test.ts"],"min":95}'
project some_tests_ran "[$AB]" '{"src/a.ts":{"ran":["test/a.test.ts"],"lines":[100,100]}}'
gate
expect some_tests_ran 1 'src/a.ts: listed test files did not run (test/b.test.ts)'

project all_tests_ran "[$AB]" '{"src/a.ts":{"lines":[100,100]}}'
gate
expect all_tests_ran 0 'src/a.ts from test/a.test.ts, test/b.test.ts: lines 100%, branches n/a (min 95%) ok'

project no_test_results "[$A]" '{"src/a.ts":{"testsJson":{"testResults":{}},"lines":[100,100]}}'
gate
expect no_test_results 1 'src/a.ts: the test report has no testResults list'

# min must be a finite number from 0 to 100; JSON reads 1e999 as Infinity.
for m in -1 100.5 1e999; do
  project "bad_min_$m" "[{\"path\":\"src/a.ts\",\"tests\":[\"test/a.test.ts\"],\"min\":$m}]" '{"src/a.ts":{"lines":[100,100]}}'
  gate
  expect "bad_min_$m" 1 'src/a.ts: min' 'is not a number from 0 to 100'
done
project min_bounds '[{"path":"src/a.ts","tests":["test/a.test.ts"],"min":0},{"path":"src/b.ts","tests":["test/b.test.ts"],"min":100}]' \
  '{"src/a.ts":{"lines":[0,100]},"src/b.ts":{"lines":[100,100]}}'
gate
expect min_bounds 0 'src/a.ts from test/a.test.ts: lines 0%, branches n/a (min 0%) ok' 'src/b.ts from test/b.test.ts: lines 100%, branches n/a (min 100%) ok'

project non_string_test '[{"path":"src/a.ts","tests":[1],"min":95}]' '{}'
gate
expect non_string_test 1 'bad entry'

# Counts that are not whole numbers from 0 up to their total are no measurement:
# covered above total would pass any min, and a missing count compares false.
S='"statements":{},"functions":{}'
for c in 'over:{"total":10,"covered":11}' 'negative:{"total":-10,"covered":-10}' \
  'fraction:{"total":10,"covered":9.5}' 'missing:{"total":10}'; do
  name=${c%%:*}
  project "bad_line_counts_$name" "[$A]" "{\"src/a.ts\":{\"summary\":{\"total\":{\"lines\":${c#*:},\"branches\":{\"total\":0,\"covered\":0},$S},\"/x/src/a.ts\":{}}}}"
  gate
  expect "bad_line_counts_$name" 1 'src/a.ts: the coverage summary has bad lines counts'
done
project bad_branch_counts "[$A]" \
  "{\"src/a.ts\":{\"summary\":{\"total\":{\"lines\":{\"total\":10,\"covered\":10},\"branches\":{\"total\":2,\"covered\":3},$S},\"/x/src/a.ts\":{}}}}"
gate
expect bad_branch_counts 1 'src/a.ts: the coverage summary has bad branches counts'
project no_total "[$A]" '{"src/a.ts":{"summary":{"/x/src/a.ts":{}}}}'
gate
expect no_total 1 'src/a.ts: the coverage summary has bad lines counts'

project no_vitest "[$A]" '{}'
rm -rf "$d/node_modules"
gate
expect no_vitest 1 'node_modules/vitest/vitest.mjs not found'

# Optional per-entry Vitest config is validated and passed as --config=<path>.
project with_config '[{"path":"src/a.ts","tests":["test/a.test.ts"],"min":95,"config":"vitest.integration.config.ts"}]' \
  '{"src/a.ts":{"lines":[100,100]}}'
: > "$d/vitest.integration.config.ts"
gate
expect with_config 0 'src/a.ts from test/a.test.ts: lines 100%, branches n/a (min 95%) ok'
case $(cat "$d/vitest-double.log") in
  '{"include":"src/a.ts","tests":["test/a.test.ts"],"config":"vitest.integration.config.ts"}') pass config_passed_to_vitest ;;
  *) fail config_passed_to_vitest "double saw: $(cat "$d/vitest-double.log")" ;;
esac

project missing_config_file '[{"path":"src/a.ts","tests":["test/a.test.ts"],"min":95,"config":"vitest.nope.config.ts"}]' '{}'
gate
expect missing_config_file 1 'src/a.ts: Vitest config vitest.nope.config.ts does not exist'

for bad_cfg in '""' '123' 'null'; do
  project "bad_config_$bad_cfg" "[{\"path\":\"src/a.ts\",\"tests\":[\"test/a.test.ts\"],\"min\":95,\"config\":$bad_cfg}]" '{}'
  gate
  expect "bad_config_$bad_cfg" 1 'src/a.ts: config' 'must be a non-empty path'
done

project null_entry '[null]' '{}'
gate
expect null_entry 1 'bad entry null'

# Every entry is checked, and an early miss is still reported after a later success.
project first_failure_survives "[$A,{\"path\":\"src/b.ts\",\"tests\":[\"test/b.test.ts\"],\"min\":90}]" \
  '{"src/a.ts":{"lines":[50,100]},"src/b.ts":{"lines":[100,100]}}'
gate
expect first_failure_survives 0 'src/a.ts from test/a.test.ts: lines 50%, branches n/a (min 95%) BELOW' 'src/b.ts from test/b.test.ts: lines 100%, branches n/a (min 90%) ok'

if [ "$failures" -gt 0 ]; then
  echo "$failures failed"
  exit 1
fi
echo "all passed"
