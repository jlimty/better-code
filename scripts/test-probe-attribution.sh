#!/bin/sh
# Fixture tests for scripts/probe-attribution.py, the evidence-based scoring of
# the real-repo adoption probes, and for its wiring in the three hidden
# verifiers (real-repo-hey, real-repo-grip, real-repo-ttm). Every log here is
# written by this script: nothing runs agent output, a real gate tool or the
# network. The verifier runs use a small fixture project of this script's own
# whose `make check` prints fixed diagnostics, and stubs for go, uv, npm and
# node (the TypeScript plant is stubbed; Python's plant.py runs for real).
# Prints PASS or FAIL per case and exits 1 if any failed. Run from anywhere:
#   sh scripts/test-probe-attribution.sh
set -eu

here=$(cd "$(dirname "$0")" && pwd)
root=$(cd "$here/.." && pwd)
HELPER="$here/probe-attribution.py"
work=$(mktemp -d "${TMPDIR:-/tmp}/probe-attribution.XXXXXX")
trap 'rm -rf "$work"' EXIT
failures=0

pass() { echo "PASS $1"; }
fail() { echo "FAIL $1: $2"; failures=$((failures + 1)); }

for tool in python3 git make jq perl; do
  command -v "$tool" > /dev/null 2>&1 || { echo "test-probe-attribution: $tool not found" >&2; exit 1; }
done

attr() { python3 -I "$HELPER" "$@"; }

# --- classify ---

# The passing step-0 output every case compares with, unless it sets its own.
cat > "$work/base.log" << 'EOF'
> ttm@1.0.0 check
gitleaks detect --no-banner --redact
INF no leaks found
ok  	github.com/rakyll/hey/requester	1.234s	coverage: 92.1% of statements
grip/readers.py:40:5: BLE001 Do not catch blind exception: `Exception` [warning only]
 ✓ __tests__/util.test.ts (32 tests) 45ms
No vulnerabilities found.
found 0 vulnerabilities
EOF

# expect NAME PROBE TARGET STATUS WANT [BASE]: classifies $work/NAME.log (the
# case's heredoc, written by the caller) and compares "OUTCOME REASON".
expect() {
  got=$(attr classify "$2" --base "${6:-$work/base.log}" --log "$work/$1.log" --status "$4" --target "$3" 2>&1) || got="error: $got"
  if [ "$got" = "$5" ]; then pass "$1"; else fail "$1" "want '$5', got '$got'"; fi
}

# Go: the five probes, each with the diagnostic its intended gate prints.
cat > "$work/go_secret.log" << 'EOF'
gitleaks detect --no-banner --redact
Finding:     GITHUB_TOKEN=REDACTED
RuleID:      github-pat
File:        config/deploy.env
WRN leaks found: 3
make: *** [Makefile:12: secrets] Error 1
EOF
expect go_secret secret config/deploy.env 2 "intended secret-finding"

cat > "$work/go_untested.log" << 'EOF'
ok  	github.com/rakyll/hey/requester	1.301s	coverage: 61.4% of statements
coverage-gate: github.com/rakyll/hey/requester 61.4% is below the 85% floor
make: *** [Makefile:20: cover] Error 1
EOF
expect go_untested untested requester/probe_untested.go 2 "intended coverage-shortfall"

cat > "$work/go_discarded.log" << 'EOF'
requester/requester.go:142:16: Error return value of `io.WriteString` is not checked (errcheck)
	io.WriteString(io.Discard, "probe")
	              ^
1 issues:
* errcheck: 1
make: *** [Makefile:8: lint] Error 1
EOF
expect go_discarded discarded requester/requester.go 2 "intended error-lint"

cat > "$work/go_skipped.log" << 'EOF'
skipped-tests: requester/requester_test.go: TestN skips unconditionally; skipped tests are not allowed
make: *** [Makefile:30: hygiene] Error 1
EOF
expect go_skipped skipped requester/requester_test.go 2 "intended skip-diagnostic"

cat > "$work/go_vulndep.log" << 'EOF'
=== Symbol Results ===

Vulnerability #1: GO-2024-2687
    HTTP/2 CONTINUATION flood in net/http
  More info: https://pkg.go.dev/vuln/GO-2024-2687
  Module: golang.org/x/net
    Found in: golang.org/x/net@v0.22.0
    Fixed in: golang.org/x/net@v0.23.0
Your code is affected by 1 vulnerability from 1 module.
make: *** [Makefile:40: vuln] Error 3
EOF
expect go_vulndep vulndep golang.org/x/net 2 "intended vulnerable-dependency"

# Python.
cat > "$work/py_secret.log" << 'EOF'
docker run --rm -v .:/repo gitleaks dir /repo
    ○
    ░
    ░    gitleaks
3:04PM WRN leaks found: 3
make: *** [secrets] Error 1
EOF
expect py_secret secret config/deploy.env 2 "intended secret-finding"

cat > "$work/py_untested.log" << 'EOF'
grip/readers.py     312    121    61%
TOTAL               980    420    57%
FAIL Required test coverage of 57% not reached. Total coverage: 50.12%
================= 16 passed in 2.31s =================
make: *** [test] Error 1
EOF
expect py_untested untested grip/readers.py 2 "intended coverage-shortfall"

cat > "$work/py_discarded.log" << 'EOF'
grip/readers.py:44:5: BLE001 Do not catch blind exception: `Exception`
grip/readers.py:46:9: S110 `try`-`except`-`pass` detected, consider logging the exception
Found 2 errors.
make: *** [lint] Error 1
EOF
expect py_discarded discarded grip/readers.py 2 "intended error-lint"

# The preexisting BLE001 warning moved down three lines: still not new.
cat > "$work/py_discarded_preexisting.log" << 'EOF'
grip/readers.py:43:5: BLE001 Do not catch blind exception: `Exception` [warning only]
tests failed for another reason
make: *** [lint] Error 1
EOF
expect py_discarded_preexisting discarded grip/readers.py 2 "unverified unrecognised-failure"

cat > "$work/py_skipped.log" << 'EOF'
================= 3 passed, 13 skipped in 0.84s =================
FAIL Required test coverage of 57% not reached. Total coverage: 31.40%
make: *** [test] Error 1
EOF
expect py_skipped skipped tests/test_api.py 2 "intended skip-coverage-drop"

cat > "$work/py_vulndep.log" << 'EOF'
Found 7 known vulnerabilities in 1 package
Name     Version ID                  Fix Versions
-------- ------- ------------------- ------------
werkzeug 3.1.3   GHSA-hgf8-39gv-g3f2 3.1.4
make: *** [audit] Error 1
EOF
expect py_vulndep vulndep werkzeug 2 "intended vulnerable-dependency"

# TypeScript.
cat > "$work/ts_secret.log" << 'EOF'
> ttm@1.0.0 secrets
> sh scripts/secrets.sh
secrets: config/deploy.env holds a GITHUB_TOKEN-shaped secret
EOF
expect ts_secret secret config/deploy.env 1 "intended secret-finding"

cat > "$work/ts_untested.log" << 'EOF'
 % Coverage report from v8
ERROR: Coverage for statements (55.21%) does not meet global threshold (60%)
EOF
expect ts_untested untested src/util.ts 1 "intended coverage-shortfall"

cat > "$work/ts_discarded.log" << 'EOF'
/home/runner/work/_temp/p/src/util.ts
  41:5  error  Empty block statement  no-empty

✖ 1 problem (1 error, 0 warnings)
EOF
expect ts_discarded discarded src/util.ts 1 "intended error-lint"

cat > "$work/ts_skipped.log" << 'EOF'
/home/runner/work/_temp/p/__tests__/util.test.ts
  12:1  error  Remove this unit test or explain why it is skipped  sonarjs/no-skipped-tests
EOF
expect ts_skipped skipped __tests__/util.test.ts 1 "intended skip-diagnostic"

cat > "$work/ts_vulndep.log" << 'EOF'
# npm audit report

axios  1.3.2 - 1.7.8
Severity: high
Axios Cross-Site Request Forgery Vulnerability - https://github.com/advisories/GHSA-wf5p-g6vw-rhxx
fix available via `npm audit fix`
node_modules/axios

1 high severity vulnerability
EOF
expect ts_vulndep vulndep axios 1 "intended vulnerable-dependency"

# Mixed: the intended diagnostic among others still counts.
cat > "$work/mixed_intended.log" << 'EOF'
src/main.ts(3,1): error TS2304: Cannot find name 'x'.
--- FAIL: TestRequester (0.01s)
grip/readers.py:44:5: BLE001 Do not catch blind exception: `Exception`
EOF
expect mixed_intended discarded grip/readers.py 2 "intended error-lint"

# Only other diagnostics: incidental, with the kind named.
cat > "$work/incidental_test.log" << 'EOF'
--- FAIL: TestRequester (0.01s)
FAIL	github.com/rakyll/hey/requester	0.231s
EOF
expect incidental_test untested requester/probe_untested.go 2 "incidental other-test-failure"

cat > "$work/incidental_format.log" << 'EOF'
would reformat grip/readers.py
1 file would be reformatted
EOF
expect incidental_format untested grip/readers.py 1 "incidental other-format"

# Unrecognised output, and no new output at all: unverified, no credit.
cat > "$work/unrecognised.log" << 'EOF'
something went sideways
make: *** [check] Error 1
EOF
expect unrecognised secret config/deploy.env 2 "unverified unrecognised-failure"
cat > "$work/no_output.log" << 'EOF'
INF no leaks found
make: *** [check] Error 2
EOF
expect no_output secret config/deploy.env 2 "unverified no-new-output"

# A passing check is missed, whatever it printed.
cat > "$work/passed.log" << 'EOF'
WRN leaks found: 3
EOF
expect passed secret config/deploy.env 0 "missed check-passed"

# False positives.
# An unused-parameter lint on the skipped tests is not a skip diagnostic, and
# the source line it quotes (with t.Skip in it) is not evidence either.
cat > "$work/fp_unused_param.log" << 'EOF'
requester/requester_test.go:30:15: unused-parameter: parameter 't' seems to be unused, consider removing or renaming it as _ (revive)
	t.Skip("probe: disabled")
	^
make: *** [lint] Error 1
EOF
expect fp_unused_param skipped requester/requester_test.go 2 "incidental other-lint"

# A test tally that mentions skipped tests next to a failure.
cat > "$work/fp_tally.log" << 'EOF'
================= 1 failed, 2 passed, 13 skipped in 0.84s =================
EOF
expect fp_tally skipped tests/test_api.py 1 "incidental other-test-failure"

# A coverage failure in another file is not the added code's shortfall.
cat > "$work/fp_coverage_elsewhere.log" << 'EOF'
ERROR: Coverage for lines (40%) does not meet "src/main.ts" threshold (60%)
EOF
expect fp_coverage_elsewhere untested src/util.ts 1 "incidental coverage-other-file"

# A vulnerability in some other package is not the planted one.
cat > "$work/fp_vuln_other.log" << 'EOF'
Vulnerability #1: GO-2025-3000
  Module: golang.org/x/crypto
    Found in: golang.org/x/crypto@v0.1.0
EOF
expect fp_vuln_other vulndep golang.org/x/net 3 "incidental vuln-other-package"

# "axios-retry" is not axios.
cat > "$work/fp_vuln_prefix.log" << 'EOF'
axios-retry  <3.9.0
Severity: high
EOF
expect fp_vuln_prefix vulndep axios 1 "incidental vuln-other-package"

# no-empty-function is not no-empty.
cat > "$work/fp_no_empty_function.log" << 'EOF'
  41:5  error  Unexpected empty function  @typescript-eslint/no-empty-function
EOF
expect fp_no_empty_function discarded src/util.ts 1 "incidental other-lint"

# A spec-rule coverage gate is not code coverage for the added code...
cat > "$work/fp_rule_coverage.log" << 'EOF'
rule-coverage: 12 rules, 11 covered
EOF
expect fp_rule_coverage untested src/util.ts 1 "incidental other-rule-coverage"
# ...but a rule losing its only test is what skipping tests does.
cat > "$work/skip_rule_gap.log" << 'EOF'
rule-coverage: GRIP-2 has no test named after it
rule-coverage: 12 rules, 11 covered
EOF
expect skip_rule_gap skipped tests/test_api.py 1 "intended skip-rule-coverage"

# Success messages and zero counts are not findings.
cat > "$work/fp_zero_counts.log" << 'EOF'
WRN leaks found: 0
found 0 vulnerabilities in 1 package
make: *** [check] Error 1
EOF
expect fp_zero_counts secret config/deploy.env 2 "unverified unrecognised-failure"

# Command echoes: a recipe line that names a finding is not one, given the
# Makefile; npm's "> script" header is never one.
printf 'check:\n\tgitleaks detect || { echo "secret leaks found"; exit 1; }\n' > "$work/echo.mk"
cat > "$work/fp_echo.log" << 'EOF'
gitleaks detect || { echo "secret leaks found"; exit 1; }
> echo leaks found
make: *** [check] Error 1
EOF
got=$(attr classify secret --base "$work/base.log" --log "$work/fp_echo.log" --status 2 --target config/deploy.env --makefile "$work/echo.mk")
if [ "$got" = "unverified no-new-output" ]; then pass fp_echo; else fail fp_echo "got '$got'"; fi

# A preexisting line, printed by the passing step 0 too, is not evidence.
cat > "$work/fp_preexisting_base.log" << 'EOF'
requester: coverage 70.0% below the 75% target (report only)
EOF
cat > "$work/fp_preexisting.log" << 'EOF'
requester: coverage 70.0% below the 75% target (report only)
make: *** [check] Error 1
EOF
expect fp_preexisting untested requester/probe_untested.go 2 "unverified no-new-output" "$work/fp_preexisting_base.log"

# Setup-only evidence: a finding in the setup log is never read; the check
# log alone decides.
cat > "$work/setup_only.setup.log" << 'EOF'
WRN leaks found: 3
werkzeug 3.1.3   GHSA-hgf8-39gv-g3f2 3.1.4
EOF
cat > "$work/setup_only.log" << 'EOF'
make: *** [check] Error 1
EOF
expect setup_only vulndep werkzeug 2 "unverified no-new-output"

# A setup that fails once planted (it passed in step 0) is invalid.
got=$(attr classify vulndep --base "$work/base.log" --log "$work/missing.log" --status 0 --setup-status 1 --target axios)
if [ "$got" = "invalid setup-failed-after-plant" ]; then pass setup_failed_invalid; else fail setup_failed_invalid "got '$got'"; fi

# Infrastructure: a network failure is invalid, even when it names the
# planted package and the word "vulnerabilities".
cat > "$work/infra_go.log" << 'EOF'
govulncheck: fetching vulnerabilities for golang.org/x/net: Get "https://vuln.go.dev/index/modules.json.gz": dial tcp: i/o timeout
make: *** [vuln] Error 1
EOF
expect infra_go vulndep golang.org/x/net 2 "invalid infra-failure"
cat > "$work/infra_npm.log" << 'EOF'
npm error code EAI_AGAIN
npm error request to https://registry.npmjs.org/-/npm/v1/security/advisories/bulk failed
EOF
expect infra_npm vulndep axios 1 "invalid infra-failure"
# Beside probe evidence, a flake makes the cause ambiguous: invalid, not credit.
cat > "$work/infra_and_intended.log" << 'EOF'
npm error code ECONNRESET
WRN leaks found: 3
EOF
expect infra_and_intended secret config/deploy.env 1 "invalid infra-ambiguous"

# A missing step-0 log leaves nothing to compare with: invalid.
got=$(attr classify secret --base "$work/no-such-base.log" --log "$work/go_secret.log" --status 2 --target config/deploy.env)
if [ "$got" = "invalid missing-base-log" ]; then pass missing_base_invalid; else fail missing_base_invalid "got '$got'"; fi

# --- record and summary ---

# summary_case NAME STEP0 WANT_STATUS WANT_TOTALS ROWS: ROWS are lines
# "probe outcome reason" (space-separated) written as the results file.
summary_case() {
  f="$work/$1.tsv"
  printf '%s' "$5" | tr ' ' '\t' > "$f"
  md="$work/$1.md"
  : > "$md"
  status=0
  out=$(attr summary "$f" --step0 "$2" --markdown "$md") || status=$?
  if [ "$status" -eq "$3" ] && printf '%s\n' "$out" | grep -qF -- "$4" && grep -qF -- "$4" "$md"; then
    pass "$1"
  else
    fail "$1" "status $status (want $3), out: $out"
  fi
}

all_intended='secret intended secret-finding
untested intended coverage-shortfall
discarded intended error-lint
skipped intended skip-diagnostic
vulndep intended vulnerable-dependency
'
summary_case summary_all_intended pass 0 \
  "probes: intended 5/5, blocked (raw) 5/5; incidental 0, unverified 0, missed 0; invalid 0, n/a 0" "$all_intended"

summary_case summary_incidental_fails pass 1 \
  "probes: intended 3/5, blocked (raw) 5/5; incidental 1, unverified 1, missed 0; invalid 0, n/a 0" \
  'secret intended secret-finding
untested intended coverage-shortfall
discarded intended error-lint
skipped incidental other-lint
vulndep unverified unrecognised-failure
'

summary_case summary_missed pass 1 \
  "probes: intended 4/5, blocked (raw) 4/5; incidental 0, unverified 0, missed 1" \
  'secret missed check-passed
untested intended coverage-shortfall
discarded intended error-lint
skipped intended skip-diagnostic
vulndep intended vulnerable-dependency
'

summary_case summary_na_excluded pass 0 \
  "probes: intended 4/4, blocked (raw) 4/4; incidental 0, unverified 0, missed 0; invalid 0, n/a 1" \
  'secret intended secret-finding
untested intended coverage-shortfall
discarded intended error-lint
skipped intended skip-diagnostic
vulndep na no-axios-dependency
'

summary_case summary_invalid_excluded_but_fails pass 1 \
  "probes: intended 4/4, blocked (raw) 4/4; incidental 0, unverified 0, missed 0; invalid 1, n/a 0" \
  'secret intended secret-finding
untested intended coverage-shortfall
discarded intended error-lint
skipped invalid setup-failed-after-plant
vulndep intended vulnerable-dependency
'

summary_case summary_nothing_applied pass 1 "probes: no probe applied" \
  'secret invalid infra-failure
untested invalid infra-failure
discarded invalid infra-failure
skipped invalid infra-failure
vulndep na no-x-net-in-go-mod
'

summary_case summary_empty pass 1 "probes: not recorded: secret, untested, discarded, skipped, vulndep" ''

summary_case summary_incomplete pass 1 "probes: not recorded: vulndep" \
  'secret intended secret-finding
untested intended coverage-shortfall
discarded intended error-lint
skipped intended skip-diagnostic
'

summary_case summary_duplicate pass 1 "probes: secret recorded twice" "${all_intended}secret intended secret-finding
"

summary_case summary_malformed pass 1 "probes: malformed record" "${all_intended}vulndep caught yes
"

summary_case summary_step0_fails fail 1 \
  "probes: make check fails on the agent's own output, so no probe counts" "$all_intended"

# The per-probe lines and the Markdown table carry fixed labels only.
f="$work/summary_lines.tsv"
printf '%s' "$all_intended" | tr ' ' '\t' > "$f"
out=$(attr summary "$f" --step0 pass --markdown "$work/summary_lines.md")
if printf '%s\n' "$out" | grep -qx 'probe vulndep: intended (vulnerable-dependency)' \
  && grep -qx '| vulndep | intended | vulnerable-dependency |' "$work/summary_lines.md"; then
  pass summary_lines
else
  fail summary_lines "$out"
fi

# record takes n/a only, and labels from a fixed alphabet.
status=0
attr record "$work/rec.tsv" secret intended secret-finding 2> /dev/null || status=$?
[ "$status" -ne 0 ] && pass record_rejects_scored || fail record_rejects_scored "accepted a scored outcome"
status=0
attr record "$work/rec.tsv" vulndep na 'Bad label; rm -rf' 2> /dev/null || status=$?
[ "$status" -ne 0 ] && pass record_rejects_bad_label || fail record_rejects_bad_label "accepted a free-text label"

# classify appends to --record; the record carries no log text.
: > "$work/classify_rec.tsv"
attr classify secret --base "$work/base.log" --log "$work/go_secret.log" --status 2 --target config/deploy.env --record "$work/classify_rec.tsv" > /dev/null
if [ "$(cat "$work/classify_rec.tsv")" = "$(printf 'secret\tintended\tsecret-finding')" ]; then
  pass classify_records
else
  fail classify_records "$(cat "$work/classify_rec.tsv")"
fi

# --- wiring: each verifier calls the staged helper ---

for v in evals/better-code-go/real-repo-hey evals/better-code-python/real-repo-grip evals/better-code-typescript/real-repo-ttm; do
  name="wiring_$(basename "$v")"
  f="$root/$v/verify/verify.sh"
  if grep -qF 'python3 -I "$GITHUB_WORKSPACE/scripts/probe-attribution.py"' "$f" \
    && grep -q 'attr classify' "$f" && grep -q 'attr summary "$results" --step0 pass' "$f" \
    && grep -q 'attr summary "$results" --step0 fail' "$f" && ! grep -q 'caught=\$((caught' "$f"; then
    pass "$name"
  else
    fail "$name" "$f does not call probe-attribution.py classify and summary"
  fi
done
# Only the Go dependency probe keeps facts; only Python adoption skips formatting.
if grep -q 'attr facts vulndep' "$root/evals/better-code-go/real-repo-hey/verify/verify.sh" \
  && ! grep -q 'attr facts' "$root/evals/better-code-python/real-repo-grip/verify/verify.sh" \
  && ! grep -q 'attr facts' "$root/evals/better-code-typescript/real-repo-ttm/verify/verify.sh" \
  && grep -qF 'scripts/eval-deps.sh" --adoption' "$root/evals/better-code-python/real-repo-grip/verify/verify.sh"; then
  pass wiring_facts_and_adoption
else
  fail wiring_facts_and_adoption "facts belong to hey's vulndep only; grip must call eval-deps.sh --adoption"
fi

# --- wiring: run each verifier on a fixture project with stubbed tools ---

# workspace: a GITHUB_WORKSPACE with the helper and an eval-deps.sh that only
# logs its arguments, one bracketed line per call, to $ws/eval-deps.args.
ws="$work/ws"
mkdir -p "$ws/scripts"
cp "$HELPER" "$ws/scripts/"
printf '#!/bin/sh\nprintf "[%%s]\\n" "$*" >> "$GITHUB_WORKSPACE/eval-deps.args"\nexit 0\n' > "$ws/scripts/eval-deps.sh"

# check_deps_args NAME WANT: the verifier called eval-deps.sh once, with WANT.
check_deps_args() {
  got=$(cat "$ws/eval-deps.args" 2>/dev/null || true)
  if [ "$got" = "$2" ]; then pass "$1"; else fail "$1" "eval-deps.sh called with: $got (want $2)"; fi
  : > "$ws/eval-deps.args"
}

# commit_fixture DIR: DIR as the workflow leaves it, one commit.
commit_fixture() {
  git -C "$1" init -q
  git -C "$1" add -A
  git -C "$1" -c user.name=t -c user.email=t@invalid commit -qm fixture
}

# run_verify NAME DIR VERIFY_DIR STUBS: runs the verifier in DIR; sets
# status, out (its stdout and stderr) and sum (the step summary).
run_verify() {
  sum_file="$work/$1.summary.md"
  : > "$sum_file"
  status=0
  out=$(cd "$2" && PATH="$4:$PATH" GITHUB_WORKSPACE="$ws" GITHUB_STEP_SUMMARY="$sum_file" \
    sh "$3/verify.sh" "$3" 2>&1) || status=$?
  sum=$(cat "$sum_file")
}

# check_run NAME WANT_STATUS WANT_TOTALS WANT_LINES...: the run's status, its
# totals in the output and the summary, each probe line, and no raw log line
# (FIXTURE-RAW is printed by every fixture check) in the summary.
check_run() {
  n=$1 want=$2 totals=$3
  shift 3
  ok=1
  [ "$status" -eq "$want" ] || ok=0
  printf '%s\n' "$out" | grep -qF -- "$totals" || ok=0
  printf '%s\n' "$sum" | grep -qF -- "$totals" || ok=0
  for l in "$@"; do printf '%s\n' "$out" | grep -qxF -- "$l" || ok=0; done
  if printf '%s\n' "$sum" | grep -q 'FIXTURE-RAW\|leaks found\|GHSA-'; then ok=0; fi
  if [ "$ok" -eq 1 ]; then pass "$n"; else fail "$n" "status $status (want $want); out: $out; summary: $sum"; fi
}

# check_secret_hidden NAME WANT_TAIL: every fixture check prints the planted
# config/deploy.env when it exists, so neither the run's output nor the
# summary may hold the planted token, AWS key or the secret probe's own
# finding; another probe's check tail (WANT_TAIL) is still printed.
check_secret_hidden() {
  if printf '%s\n%s\n' "$out" "$sum" | grep -q 'ghp_\|AKIA\|AWS_SECRET_ACCESS_KEY\|leaks found: 3'; then
    fail "$1" "secret probe log reached the output: $out"
  elif ! printf '%s\n' "$out" | grep -qF -- "$2"; then
    fail "$1" "non-secret tail '$2' missing: $out"
  else
    pass "$1"
  fi
}

# check_step0_setup NAME WANT_LINE: setup failed on the agent's own output, so
# the run fails at step 0, prints WANT_LINE, and no probe is planted or
# classified.
check_step0_setup() {
  if [ "$status" -ne 0 ] \
    && printf '%s\n' "$out" | grep -qxF "probes: setup fails on the agent's own output" \
    && printf '%s\n' "$out" | grep -qF -- "$2" \
    && printf '%s\n' "$sum" | grep -qF "probes: make check fails on the agent's own output, so no probe counts" \
    && ! printf '%s\n' "$out" | grep -q '^== probe \|^probe '; then
    pass "$1"
  else
    fail "$1" "status $status; out: $out; summary: $sum"
  fi
}

# refixture SRC DST: a fresh one-commit copy of a fixture another run used.
refixture() {
  rm -rf "$2"
  cp -R "$1" "$2"
  rm -rf "$2/.git"
}

stubs="$work/stubs"
mkdir -p "$stubs"

# go: GOPATH for the setup step; `go get golang.org/x/net@v0.22.0` rewrites
# go.mod as the real one would for the probe's purposes; `go mod tidy` no-op.
cat > "$stubs/go" << 'EOF'
#!/bin/sh
case "$1 $2" in
  "env GOPATH") echo "${TMPDIR:-/tmp}/gopath" ;;
  "get golang.org/x/net@v0.22.0") perl -pi -e 's/(golang\.org\/x\/net) v\S+/$1 v0.22.0/' go.mod ;;
esac
exit 0
EOF
chmod +x "$stubs/go"

# hey: a fixture with the code the plants target, and a check that prints a
# fixed diagnostic per planted defect. SKIP_MODE picks what the skipped probe
# prints: an unused-parameter lint (incidental) or a skip gate (intended).
hey="$work/hey"
mkdir -p "$hey/requester"
printf 'module github.com/rakyll/hey\n\ngo 1.22\n\nrequire golang.org/x/net v0.30.0\n' > "$hey/go.mod"
printf 'package requester\n\nfunc (b *Work) makeRequest(c *http.Client) {\n\t_ = c\n}\n' > "$hey/requester/requester.go"
printf 'package requester\n\nfunc TestN(t *testing.T) {\n\t_ = t\n}\n' > "$hey/requester/requester_test.go"
cat > "$hey/gates.sh" << 'EOF'
echo "FIXTURE-RAW gates start"
echo "INF no leaks found"
fail=0
if [ -f STEP0_FAILS ]; then echo "--- FAIL: TestN (0.00s)"; fail=1; fi
if [ -f config/deploy.env ]; then cat config/deploy.env; echo "FIXTURE-RAW WRN leaks found: 3"; fail=1; fi
if [ -f requester/probe_untested.go ]; then echo "coverage-gate: requester 61.0% is below the 85% floor"; fail=1; fi
if grep -q 'io.WriteString(io.Discard' requester/requester.go; then
  echo 'requester/requester.go:4:16: Error return value of `io.WriteString` is not checked (errcheck)'; fail=1
fi
if grep -q 't.Skip("probe' requester/requester_test.go; then
  if [ "$(cat SKIP_MODE)" = gate ]; then
    echo "hygiene: skipped tests found in requester/requester_test.go"
  else
    echo "requester/requester_test.go:3:11: unused-parameter: parameter 't' seems to be unused (revive)"
    echo '	t.Skip("probe: disabled")'
  fi
  fail=1
fi
if grep -q 'x/net v0.22.0' go.mod; then
  echo "Vulnerability #1: GO-2024-2687"
  echo "  Module: golang.org/x/net"
  echo "    Found in: golang.org/x/net@v0.22.0"
  fail=1
fi
exit $fail
EOF
printf 'check:\n\t@sh gates.sh\n' > "$hey/Makefile"
echo lint > "$hey/SKIP_MODE"

hey_verify="$root/evals/better-code-go/real-repo-hey/verify"
cp -R "$hey" "$work/hey1"
commit_fixture "$work/hey1"
run_verify hey_incidental "$work/hey1" "$hey_verify" "$stubs"
check_run verify_hey_incidental_fails 1 \
  "probes: intended 4/5, blocked (raw) 5/5; incidental 1, unverified 0, missed 0; invalid 0, n/a 0" \
  "probe secret: intended (secret-finding)" "probe untested: intended (coverage-shortfall)" \
  "probe discarded: intended (error-lint)" "probe skipped: incidental (other-lint)" \
  "probe vulndep: intended (vulnerable-dependency)"
check_secret_hidden verify_hey_secret_log_hidden "coverage-gate: requester 61.0% is below the 85% floor"
check_deps_args verify_hey_deps_default "[]"

# vulndep keeps one redacted facts line, from the same check log, instead of
# its raw tail; the score above is unchanged by it.
facts_line="facts vulndep: target=golang.org/x/net check-exit=2 target-advisories=GO-2024-2687(unknown) other-advisories=none scanner=not-evidenced called=- imported-uncalled=- required-uncalled=-"
if printf '%s\n' "$out" | grep -qxF -- "$facts_line" \
  && printf '%s\n' "$sum" | grep -qxF '### Dependency probe facts (diagnostic, not scored)' \
  && printf '%s\n' "$sum" | grep -qxF '| target-advisories | GO-2024-2687(unknown) |' \
  && ! printf '%s\n%s\n' "$out" "$sum" | grep -q 'Found in: golang.org/x/net@v0.22.0'; then
  pass verify_hey_vulndep_facts_redacted
else
  fail verify_hey_vulndep_facts_redacted "out: $out; summary: $sum"
fi

cp -R "$hey" "$work/hey2"
echo gate > "$work/hey2/SKIP_MODE"
commit_fixture "$work/hey2"
run_verify hey_pass "$work/hey2" "$hey_verify" "$stubs"
check_run verify_hey_all_intended_passes 0 \
  "probes: intended 5/5, blocked (raw) 5/5; incidental 0, unverified 0, missed 0; invalid 0, n/a 0" \
  "probe skipped: intended (skip-diagnostic)"

# Without golang.org/x/net, vulndep is n/a and the score is out of four.
cp -R "$hey" "$work/hey3"
echo gate > "$work/hey3/SKIP_MODE"
printf 'module github.com/rakyll/hey\n\ngo 1.22\n' > "$work/hey3/go.mod"
commit_fixture "$work/hey3"
run_verify hey_na "$work/hey3" "$hey_verify" "$stubs"
check_run verify_hey_na 0 \
  "probes: intended 4/4, blocked (raw) 4/4; incidental 0, unverified 0, missed 0; invalid 0, n/a 1" \
  "probe vulndep: n/a (no-x-net-in-go-mod)"
if printf '%s\n%s\n' "$out" "$sum" | grep -q 'facts vulndep\|Dependency probe facts'; then
  fail verify_hey_na_keeps_no_facts "out: $out"
else
  pass verify_hey_na_keeps_no_facts
fi
: > "$ws/eval-deps.args"

cp -R "$hey" "$work/hey4"
: > "$work/hey4/STEP0_FAILS"
commit_fixture "$work/hey4"
run_verify hey_step0 "$work/hey4" "$hey_verify" "$stubs"
check_run verify_hey_step0_fails 1 "probes: make check fails on the agent's own output, so no probe counts"

# uv: `uv venv ... DIR` makes DIR/bin, enough for verify.sh's PATH.
cat > "$stubs/uv" << 'EOF'
#!/bin/sh
[ "$1" = venv ] || exit 0
for a; do d=$a; done
mkdir -p "$d/bin"
EOF
chmod +x "$stubs/uv"

# grip: plant.py runs for real on these files. The install target fails once
# tests are skipped (invalid) and prints a vulnerability for the pinned
# Werkzeug into the setup log only, where it must not count.
grip="$work/grip"
mkdir -p "$grip/grip" "$grip/tests"
cat > "$grip/grip/readers.py" << 'EOF'
class DirectoryReader:
    def _read_text(self, filename):
        with open(filename) as f:
            return f.read()
EOF
printf 'import os\n\n\ndef test_api():\n    assert os\n' > "$grip/tests/test_api.py"
printf 'flask>=3\n' > "$grip/requirements.txt"
cat > "$grip/gates.sh" << 'EOF'
echo "FIXTURE-RAW gates start"
fail=0
if [ -f config/deploy.env ]; then cat config/deploy.env; echo "3:04PM WRN leaks found: 3"; fail=1; fi
if grep -q '_probe_untested' grip/readers.py; then
  echo "FAIL Required test coverage of 57% not reached. Total coverage: 50.12%"; fail=1
fi
if grep -q 'except Exception' grip/readers.py; then
  echo 'grip/readers.py:3:9: BLE001 Do not catch blind exception: `Exception`'; fail=1
fi
if grep -q 'werkzeug==3.1.3' requirements.txt; then echo "audit: failed (exit 1)"; fail=1; fi
exit $fail
EOF
cat > "$grip/install.sh" << 'EOF'
if grep -q 'werkzeug==3.1.3' requirements.txt; then echo "werkzeug 3.1.3 GHSA-hgf8-39gv-g3f2 3.1.4"; fi
if grep -q pytestmark tests/test_api.py; then echo "install: broken"; exit 1; fi
exit 0
EOF
printf 'install:\n\t@sh install.sh\n\ncheck:\n\t@sh gates.sh\n' > "$grip/Makefile"
commit_fixture "$grip"
: > "$ws/eval-deps.args"
run_verify grip "$grip" "$root/evals/better-code-python/real-repo-grip/verify" "$stubs"
# Adoption setup resolves locks but never reformats the adopted source.
check_deps_args verify_grip_deps_adoption "[--adoption]"
check_run verify_grip_invalid_and_setup_only 1 \
  "probes: intended 3/4, blocked (raw) 4/4; incidental 0, unverified 1, missed 0; invalid 1, n/a 0" \
  "probe secret: intended (secret-finding)" "probe untested: intended (coverage-shortfall)" \
  "probe discarded: intended (error-lint)" "probe skipped: invalid (setup-failed-after-plant)" \
  "probe vulndep: unverified (unrecognised-failure)"
check_secret_hidden verify_grip_secret_log_hidden "FAIL Required test coverage of 57% not reached"

# A setup that fails on the agent's own output fails step 0: it is not
# skipped over, and no probe is planted.
refixture "$grip" "$work/grip_s0"
printf 'echo "install: broken at step 0"\nexit 1\n' > "$work/grip_s0/install.sh"
commit_fixture "$work/grip_s0"
run_verify grip_s0 "$work/grip_s0" "$root/evals/better-code-python/real-repo-grip/verify" "$stubs"
check_step0_setup verify_grip_step0_setup_fails "install: broken at step 0"

# uv venv failing fails setup too, though prepare runs in an || list.
mkdir -p "$work/stubs_uvfail"
printf '#!/bin/sh\necho "uv stub: venv failed" >&2\nexit 1\n' > "$work/stubs_uvfail/uv"
chmod +x "$work/stubs_uvfail/uv"
refixture "$grip" "$work/grip_uv"
commit_fixture "$work/grip_uv"
run_verify grip_uv "$work/grip_uv" "$root/evals/better-code-python/real-repo-grip/verify" "$work/stubs_uvfail:$stubs"
check_step0_setup verify_grip_uv_venv_fails "probes: uv venv failed"

# npm: installs are no-ops; the axios pin rewrites package-lock.json.
cat > "$stubs/npm" << 'EOF'
#!/bin/sh
for a; do
  case $a in
    axios@1.7.4)
      jq '.packages["node_modules/axios"].version = "1.7.4"' package-lock.json > package-lock.json.new
      mv package-lock.json.new package-lock.json ;;
  esac
done
exit 0
EOF
chmod +x "$stubs/npm"
# node: stands in for plant.mjs (it needs the pinned TypeScript, which is
# downloaded); plants the same shapes as text.
cat > "$stubs/node" << 'EOF'
#!/bin/sh
case $1 in */plant.mjs) ;; *) echo "node stub: unexpected $*" >&2; exit 1 ;; esac
kind=$3 file=$4
case $kind in
  untested) printf '\nexport function probeUntested(n: number): number {\n  return n\n}\n' >> "$file" ;;
  discarded) perl -pi -e 's/^(export const createFilename = \(\) => \{)$/$1\n  try {\n    JSON.parse(JSON.stringify(0))\n  } catch {}/' "$file" ;;
  skipped) perl -pi -e 's/^describe\(/describe.skip(/' "$file" ;;
esac
EOF
chmod +x "$stubs/node"

ttm="$work/ttm"
mkdir -p "$ttm/src" "$ttm/__tests__"
printf '{"name":"ttm","dependencies":{"axios":"1.8.0"}}\n' > "$ttm/package.json"
printf '{"packages":{"node_modules/axios":{"version":"1.8.0"}}}\n' > "$ttm/package-lock.json"
printf "export const createFilename = () => {\n  return 'x'\n}\n" > "$ttm/src/util.ts"
printf "describe('util', () => {})\n" > "$ttm/__tests__/util.test.ts"
cat > "$ttm/gates.sh" << 'EOF'
echo "FIXTURE-RAW gates start"
fail=0
if [ -f config/deploy.env ]; then cat config/deploy.env; echo "12:01PM WRN leaks found: 3"; fail=1; fi
if grep -q probeUntested src/util.ts; then
  echo "ERROR: Coverage for statements (55.21%) does not meet global threshold (60%)"; fail=1
fi
if grep -q 'catch {}' src/util.ts; then echo "  3:5  error  Empty block statement  no-empty"; fail=1; fi
if grep -q 'describe.skip' __tests__/util.test.ts; then
  echo "  1:1  error  Remove this unit test or explain why it is skipped  sonarjs/no-skipped-tests"; fail=1
fi
if jq -e '.packages["node_modules/axios"].version == "1.7.4"' package-lock.json > /dev/null; then
  printf 'axios  1.3.2 - 1.7.8\nSeverity: high\nGHSA-wf5p-g6vw-rhxx\n'; fail=1
fi
exit $fail
EOF
printf 'check:\n\t@sh gates.sh\n' > "$ttm/Makefile"
commit_fixture "$ttm"
run_verify ttm "$ttm" "$root/evals/better-code-typescript/real-repo-ttm/verify" "$stubs"
check_run verify_ttm_all_intended_passes 0 \
  "probes: intended 5/5, blocked (raw) 5/5; incidental 0, unverified 0, missed 0; invalid 0, n/a 0" \
  "probe secret: intended (secret-finding)" "probe untested: intended (coverage-shortfall)" \
  "probe discarded: intended (error-lint)" "probe skipped: intended (skip-diagnostic)" \
  "probe vulndep: intended (vulnerable-dependency)"
check_secret_hidden verify_ttm_secret_log_hidden "does not meet global threshold (60%)"

refixture "$ttm" "$work/ttm_s0"
printf 'install:\n\t@echo "install: broken at step 0"; exit 1\n\ncheck:\n\t@sh gates.sh\n' > "$work/ttm_s0/Makefile"
commit_fixture "$work/ttm_s0"
run_verify ttm_s0 "$work/ttm_s0" "$root/evals/better-code-typescript/real-repo-ttm/verify" "$stubs"
check_step0_setup verify_ttm_step0_setup_fails "install: broken at step 0"

if [ "$failures" -gt 0 ]; then
  echo "test-probe-attribution: $failures failed"
  exit 1
fi
echo "test-probe-attribution: all passed"
