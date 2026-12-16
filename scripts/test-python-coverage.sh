#!/bin/sh
# Tests for skills/better-code-python/templates/coverage_critical.py. Each case
# builds a small project in a fresh directory, runs the shipped gate with real
# pytest and coverage from the locked environment in scripts/gate-tests
# (installed into the temporary directory), and prints PASS or FAIL. Additional
# cases run the `check` and `test` targets from
# skills/better-code-python/references/python.md, through a `uv` double that
# runs `uv run CMD` from that environment. Exits 1 if any case failed. Needs uv
# and make; a missing one fails. Run from anywhere:
#   sh scripts/test-python-coverage.sh
set -eu

here=$(cd "$(dirname "$0")" && pwd)
root=$(cd "$here/.." && pwd)
GATE=$root/skills/better-code-python/templates/coverage_critical.py
work=$(mktemp -d "${TMPDIR:-/tmp}/test-python-coverage.XXXXXX")
trap 'rm -rf "$work"' EXIT
failures=0

pass() { echo "PASS $1"; }
fail() { echo "FAIL $1: $2"; failures=$((failures + 1)); }

for tool in uv make; do
  command -v "$tool" > /dev/null 2>&1 || { echo "test-python-coverage: $tool not found" >&2; exit 1; }
done

venv=$work/venv
UV_PROJECT_ENVIRONMENT=$venv uv sync --locked --quiet --project "$here/gate-tests" || {
  echo "test-python-coverage: could not install scripts/gate-tests" >&2
  exit 1
}
mkdir "$work/bin"
cat > "$work/bin/uv" <<EOF
#!/bin/sh
# Test double: \`uv run CMD ARGS\` runs CMD from the gate-test environment.
[ "\$1" = run ] || { echo "uv double: only 'uv run' is supported, got: \$*" >&2; exit 2; }
shift
cmd=\$1
shift
exec "$venv/bin/\$cmd" "\$@"
EOF
chmod +x "$work/bin/uv"
PATH=$work/bin:$PATH
export PATH
unset PYTEST_ADDOPTS PYTEST_PLUGINS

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

# project NAME: an empty project in $d with the gate and a pytest config.
project() {
  d=$work/$1
  mkdir -p "$d/scripts" "$d/app" "$d/tests"
  cp "$GATE" "$d/scripts/coverage_critical.py"
  : > "$d/app/__init__.py"
  cat > "$d/pyproject.toml" <<'EOF'
[tool.pytest.ini_options]
testpaths = ["tests"]
pythonpath = ["."]
EOF
}

# module FILE TOTAL: app/FILE with TOTAL statements, all but one run when
# used() is called (the body of unused() never runs).
module() {
  {
    echo 'def used():'
    i=1
    while [ "$i" -le $(($2 - 4)) ]; do echo "    v$i = $i"; i=$((i + 1)); done
    echo '    return 0'
    echo ''
    echo ''
    echo 'def unused():'
    echo '    return 1'
  } > "$d/app/$1"
}

# entry PATH MIN TESTS...: appends a [[tool.critical-coverage]] entry.
entry() {
  p=$1
  m=$2
  shift 2
  list=
  for t in "$@"; do list="$list${list:+, }\"$t\""; done
  printf '\n[[tool.critical-coverage]]\npath = "%s"\ntests = [%s]\nmin = %s\n' "$p" "$list" "$m" >> "$d/pyproject.toml"
}

# test_calling FILE MODULE...: tests/FILE with a test that calls used() of each module.
test_calling() {
  f=$1
  shift
  {
    for m in "$@"; do echo "import app.$m"; done
    echo ''
    echo ''
    echo 'def test_uses():'
    for m in "$@"; do echo "    assert app.$m.used() == 0"; done
  } > "$d/tests/$f"
}

# gate [SCRIPT]: runs the gate (or SCRIPT) in $d.
gate() {
  status=0
  out=$(cd "$d" && "$venv/bin/python" "${1:-scripts/coverage_critical.py}" 2>&1) || status=$?
}

# 19 of 20 statements is 95%: exactly at the floor.
project at_floor
module booking.py 20
test_calling test_booking.py booking
entry app/booking.py 95 tests/test_booking.py
gate
expect at_floor 0 'app/booking.py 95.0% (min 95%) ok'

# The boundary must not move: a copy whose comparison is strict rejects the
# floor itself, so the at_floor case above is what pins it.
sed 's/covered \* 100 < minimum \* measured/covered * 100 <= minimum * measured/' "$d/scripts/coverage_critical.py" > "$d/scripts/broken.py"
if cmp -s "$d/scripts/coverage_critical.py" "$d/scripts/broken.py"; then
  fail broken_comparison_detected "the comparison in the gate was not found to break"
else
  gate scripts/broken.py
  expect broken_comparison_detected 1 'is 95.0% from its own tests, below 95%'
fi

# 18 of 19 statements is 94.7%, which coverage's own --fail-under rounds to 95.
project below_floor_rounding
module booking.py 19
test_calling test_booking.py booking
entry app/booking.py 95 tests/test_booking.py
gate
expect below_floor_rounding 1 'FAIL: app/booking.py is 94.7% from its own tests, below 95%'

project below_floor
module booking.py 20
test_calling test_booking.py booking
entry app/booking.py 100 tests/test_booking.py
gate
expect below_floor 1 'below 100%'

# Branch coverage counts: every line runs, one branch never does.
project low_branch
printf 'def used(x=1):\n    if x:\n        x = 2\n    return 0\n' > "$d/app/booking.py"
test_calling test_booking.py booking
entry app/booking.py 100 tests/test_booking.py
gate
expect low_branch 1 'below 100%'

project missing_config
module booking.py 20
test_calling test_booking.py booking
gate
expect missing_config 1 'no [[tool.critical-coverage]] entries'

project no_match
module booking.py 20
test_calling test_booking.py booking
entry app/nothing.py 95 tests/test_booking.py
gate
expect no_match 1 'FAIL: app/nothing.py matches no Python file'

project empty_selection
module booking.py 20
test_calling test_booking.py booking
entry app/booking.py 95
gate
expect empty_selection 1 'FAIL: app/booking.py lists no tests'

# A min outside 0..100 is a config error. TOML allows nan, which compares
# false with everything, so `covered * 100 < nan * measured` would pass any
# coverage; inf could never be met.
for bad_min in nan inf -inf -1 100.5; do
  project "bad_min_$bad_min"
  module booking.py 20
  test_calling test_booking.py booking
  entry app/booking.py "$bad_min" tests/test_booking.py
  gate
  expect "bad_min_$bad_min" 1 "FAIL: app/booking.py has min $bad_min, not a number from 0 to 100"
done

# A failing `coverage report` fails the gate, though the JSON verdict would
# pass: a copy whose report call gets an invalid --sort fails only that call.
project report_fails
module booking.py 20
test_calling test_booking.py booking
entry app/booking.py 50 tests/test_booking.py
sed 's/"--show-missing"\]/"--show-missing", "--sort=bogus"]/' "$d/scripts/coverage_critical.py" > "$d/scripts/bad_report.py"
if cmp -s "$d/scripts/coverage_critical.py" "$d/scripts/bad_report.py"; then
  fail report_fails "the report command in the gate was not found to break"
else
  gate scripts/bad_report.py
  expect report_fails 1 'FAIL: the coverage report for app/booking.py failed'
fi

project failed_tests
module booking.py 20
printf 'def test_fails():\n    assert False\n' > "$d/tests/test_booking.py"
entry app/booking.py 0 tests/test_booking.py
gate
expect failed_tests 1 'FAIL: the tests for app/booking.py failed'

project missing_test_file
module booking.py 20
entry app/booking.py 0 tests/test_nowhere.py
gate
expect missing_test_file 1 'FAIL: the tests for app/booking.py failed'

# A module in the glob that no listed test imports is measured, as uncovered.
project unimported_module
module booking.py 20
module pricing.py 20
test_calling test_booking.py booking
entry 'app/*.py' 50 tests/test_booking.py
gate
expect unimported_module 1 'below 50%'

# Unimported files inside a nested PEP 420 namespace package (no __init__.py)
# must still be measured, not omitted with a false 100%.
for pat_case in 'glob:app/billing/**/*.py' 'star:app/billing/*'; do
  cname=${pat_case%%:*}
  pat=${pat_case#*:}
  project "unimported_namespace_$cname"
  mkdir -p "$d/app/billing/sub"
  : > "$d/app/billing/__init__.py"
  printf 'def f():\n    return 1\n' > "$d/app/billing/tested.py"
  printf 'def g():\n    return 2\n' > "$d/app/billing/sub/untested.py"
  printf 'from app.billing.tested import f\n\n\ndef test_f():\n    assert f() == 1\n' > "$d/tests/test_billing.py"
  entry "$pat" 95 tests/test_billing.py
  gate
  expect "unimported_namespace_$cname" 1 'is 50.0% from its own tests, below 95%'
  case $out in *CoverageWarning*) fail "unimported_namespace_${cname}_no_warning" "$out" ;; *) pass "unimported_namespace_${cname}_no_warning" ;; esac
done

# Tests for other modules cannot supply the score: test_other covers booking
# fully, but only test_booking (which covers nothing) is listed.
project unrelated_tests
module booking.py 20
printf 'def test_nothing():\n    pass\n' > "$d/tests/test_booking.py"
test_calling test_other.py booking
entry app/booking.py 50 tests/test_booking.py
gate
expect unrelated_tests 1 'app/booking.py is 0.0% from its own tests, below 50%'

# Each entry is checked, and the first failure survives a later success.
project first_failure_survives
module booking.py 20
module rooms.py 20
test_calling test_booking.py booking
test_calling test_rooms.py rooms
entry app/booking.py 100 tests/test_booking.py
entry app/rooms.py 90 tests/test_rooms.py
gate
expect first_failure_survives 1 'FAIL: app/booking.py is 95.0% from its own tests, below 100%' 'app/rooms.py 95.0% (min 90%) ok'

# The reference Makefile's `check` runs every gate after one fails, so an early
# failure cannot hide a later gate's finding, and still fails. Stand-in gates
# come from MAKEFILES, which the recursive make reads too.
REF=$root/skills/better-code-python/references/python.md
REF_MK=$work/reference.mk
awk '
  /^## Makefile targets$/ { sec = 1; next }
  sec && /^```make$/ { in_block = 1; next }
  in_block && /^```$/ { exit }
  in_block { print }
' "$REF" > "$REF_MK"
[ -s "$REF_MK" ] || { echo "test-python-coverage: no Makefile block under '## Makefile targets' in $REF" >&2; exit 1; }

d=$work/reference-check
mkdir -p "$d"
cp "$REF_MK" "$d/Makefile"
printf 'lintfail:\n\t@echo "lint failed"; exit 1\nauditstub:\n\t@echo "audit ran"\nok1:\n\t@true\nskipstub:\n\t@echo "skipstub: not run" >&2; echo skipstub >> "$$CHECK_NOT_RUN"\nskipfail:\n\t@echo skipfail >> "$$CHECK_NOT_RUN"; exit 1\n' > "$d/stubs.mk"
status=0
out=$(cd "$d" && MAKEFILES=stubs.mk make -s check CHECK_GATES='lintfail auditstub' 2>&1) || status=$?
expect check_runs_every_gate 2 'audit ran' 'check: failed: lintfail'
status=0
out=$(cd "$d" && MAKEFILES=stubs.mk make -s check CHECK_GATES='ok1 auditstub' 2>&1) || status=$?
expect check_passes_when_all_pass 0 'audit ran'
case $out in *'check: failed'* | *'check: not run'*) fail check_passes_quietly "$out" ;; *) pass check_passes_quietly ;; esac
status=0
out=$(cd "$d" && MAKEFILES=stubs.mk make -s check CHECK_GATES='skipstub ok1' 2>&1) || status=$?
expect check_not_run_named 0 'skipstub: not run' 'check: not run: skipstub'
case $out in *'check: not run: skipstub ok1'*) fail check_not_run_isolated "$out" ;; *) pass check_not_run_isolated ;; esac
status=0
out=$(cd "$d" && MAKEFILES=stubs.mk make -s check CHECK_GATES='skipfail ok1' 2>&1) || status=$?
expect check_failed_not_listed_as_skipped 2 'check: failed: skipfail'
case $out in *'check: not run'*) fail check_failure_is_not_a_skip "$out" ;; *) pass check_failure_is_not_a_skip ;; esac
got=$(sed -n 's/^CHECK_GATES := //p' "$d/Makefile")
[ "$got" = 'lint typecheck test test-race audit secrets rules' ] && pass check_gate_list || fail check_gate_list "got: $got"

# The reference `make test`: the suite, then the gate. A failing suite does not
# stop the gate, so one failing test cannot hide the critical bars; the target
# still fails.
project make_test_reference
cp "$REF_MK" "$d/Makefile"
printf '\n[tool.coverage.run]\nsource = ["app"]\n' >> "$d/pyproject.toml"
module booking.py 20
test_calling test_booking.py booking
entry app/booking.py 95 tests/test_booking.py
status=0
out=$(cd "$d" && make -s test 2>&1) || status=$?
expect make_test 0 '1 passed' 'app/booking.py 95.0% (min 95%) ok'
printf 'def test_fails():\n    assert False\n' > "$d/tests/test_other.py"
status=0
out=$(cd "$d" && make -s test 2>&1) || status=$?
expect make_test_failed_suite_still_measures 2 'app/booking.py 95.0% (min 95%) ok'

# .PHONY keeps directories named test/ or check/ from making Make skip gates.
mkdir -p "$d/test" "$d/check"
status=0
out=$(cd "$d" && make -s test 2>&1) || status=$?
expect make_test_phony_with_test_dir 2 'app/booking.py 95.0% (min 95%) ok'
status=0
out=$(cd "$d" && make -s check CHECK_GATES='test' 2>&1) || status=$?
expect make_check_phony_with_dirs 2 'check: failed: test'

# The reference [tool.coverage] block in python.md must also measure unimported
# files inside nested PEP 420 namespace packages.
REF_COV=$work/reference-cov.toml
awk '
  /^## Critical-module coverage$/ { sec = 1; next }
  sec && /^```toml$/ { in_block = 1; next }
  in_block && /^```$/ { exit }
  in_block && /^\[\[tool\.critical-coverage\]\]/ { exit }
  in_block { print }
' "$REF" > "$REF_COV"
[ -s "$REF_COV" ] || { echo "test-python-coverage: no TOML block under '## Critical-module coverage' in $REF" >&2; exit 1; }
project ref_total_namespace_package
mkdir -p "$d/src/app/sub"
: > "$d/src/app/__init__.py"
printf 'def f():\n    return 1\n' > "$d/src/app/tested.py"
printf 'def g():\n    return 2\n' > "$d/src/app/sub/untested.py"
printf 'from app.tested import f\n\n\ndef test_f():\n    assert f() == 1\n' > "$d/tests/test_app.py"
printf '[tool.pytest.ini_options]\ntestpaths = ["tests"]\npythonpath = ["src"]\n\n' > "$d/pyproject.toml"
cat "$REF_COV" >> "$d/pyproject.toml"
status=0
out=$(cd "$d" && "$venv/bin/pytest" --cov --cov-report=term-missing 2>&1) || status=$?
expect ref_total_namespace_package 1 'FAIL Required test coverage of 90' '50%'

# Neither addopts, PYTEST_ADDOPTS nor PYTEST_PLUGINS widens the run: a test
# path there, or a plugin that adds one, would run test_other too, which covers
# the rest of booking.
for how in addopts env plugin; do
  project "paths_ignored_$how"
  module booking.py 20
  test_calling test_booking.py booking
  printf 'import app.booking\n\n\ndef test_rest():\n    assert app.booking.unused() == 1\n' > "$d/tests/test_other.py"
  if [ "$how" = addopts ]; then
    sed -i.bak 's/^pythonpath = .*/&\naddopts = "tests"/' "$d/pyproject.toml"
  fi
  entry app/booking.py 100 tests/test_booking.py
  printf 'def pytest_configure(config):\n    config.args.append("tests/test_other.py")\n' > "$d/widen.py"
  # Exported and unset around the call: an assignment before a function call
  # stays set afterwards in some shells.
  case $how in
    env) export PYTEST_ADDOPTS=tests; gate; unset PYTEST_ADDOPTS ;;
    plugin) export PYTEST_PLUGINS=widen PYTHONPATH=.; gate; unset PYTEST_PLUGINS PYTHONPATH ;;
    *) gate ;;
  esac
  expect "paths_ignored_$how" 1 'app/booking.py is 95.0% from its own tests, below 100%'
done

# A pytest-cov floor in addopts, which one module's tests cannot meet for the
# whole suite, does not fail the gate.
project addopts_cov_floor
module booking.py 20
module other.py 20
test_calling test_booking.py booking
sed -i.bak 's/^pythonpath = .*/&\naddopts = "--cov=app --cov-fail-under=100"/' "$d/pyproject.toml"
entry app/booking.py 95 tests/test_booking.py
gate
expect addopts_cov_floor 0 'app/booking.py 95.0% (min 95%) ok'

# Optional per-entry pytest_args passes CLI-only flags such as
# --import-mode=importlib and plugin options (e.g. pytest-django's --ds=...).
project pytest_args_importlib
module booking.py 20
mkdir -p "$d/tests/a" "$d/tests/b"
cat > "$d/tests/a/test_dup.py" <<'EOF'
import app.booking


def test_import_mode(request):
    assert request.config.getoption("--import-mode") == "importlib"
    assert app.booking.used() == 0
EOF
cat > "$d/tests/b/test_dup.py" <<'EOF'
def test_second():
    assert True
EOF
entry app/booking.py 95 tests/a/test_dup.py tests/b/test_dup.py
printf 'pytest_args = ["--import-mode=importlib"]\n' >> "$d/pyproject.toml"
gate
expect pytest_args_importlib 0 'app/booking.py 95.0% (min 95%) ok'

project pytest_args_custom_flag
module booking.py 20
cat > "$d/tests/conftest.py" <<'EOF'
def pytest_addoption(parser):
    parser.addoption("--ds", action="store", default=None)
EOF
cat > "$d/tests/test_booking.py" <<'EOF'
import app.booking


def test_ds_option(request):
    assert request.config.getoption("--ds") == "app.settings.test"
    assert app.booking.used() == 0
EOF
entry app/booking.py 95 tests/test_booking.py
printf 'pytest_args = ["--ds=app.settings.test"]\n' >> "$d/pyproject.toml"
gate
expect pytest_args_custom_flag 0 'app/booking.py 95.0% (min 95%) ok'

# pytest_args rejects non-lists, positional paths, bare --, short/bundled flags,
# whitespace in the option name, and coverage/config/override/pyargs flags.
project pytest_args_non_list
module booking.py 20
test_calling test_booking.py booking
entry app/booking.py 95 tests/test_booking.py
printf 'pytest_args = "--import-mode=importlib"\n' >> "$d/pyproject.toml"
gate
expect pytest_args_non_list 1 'FAIL: app/booking.py pytest_args must be a list of --flag strings'

for spec in \
  'positional:"tests/test_other.py":must be a --flag or --flag=value option' \
  'bare_sep:"--":must be a --flag or --flag=value option' \
  'short_flag:"-v":must be a --flag or --flag=value option' \
  'bundled_addopts:"-qoaddopts=tests":must be a --flag or --flag=value option' \
  'short_plugin:"-pwiden":must be a --flag or --flag=value option' \
  'non_string:123:must be a --flag or --flag=value option' \
  'whitespace_flag:"--ds app.settings":has whitespace in the option name' \
  'override_ini:"--override-ini=addopts=tests":pytest_args forbids --override-ini' \
  'config_file:"--config-file=other.toml":pytest_args forbids --config-file' \
  'cov:"--cov=app":pytest_args forbids --cov' \
  'cov_fail:"--cov-fail-under=0":pytest_args forbids --cov-fail-under' \
  'no_cov:"--no-cov":pytest_args forbids --no-cov' \
  'pyargs:"--pyargs":pytest_args forbids --pyargs'; do
  cname=${spec%%:*}
  rest=${spec#*:}
  val=${rest%%:*}
  want=${rest#*:}
  project "pytest_args_reject_$cname"
  module booking.py 20
  test_calling test_booking.py booking
  printf 'import app.booking\n\n\ndef test_rest():\n    assert app.booking.unused() == 1\n' > "$d/tests/test_other.py"
  entry app/booking.py 100 tests/test_booking.py
  printf 'pytest_args = [%s]\n' "$val" >> "$d/pyproject.toml"
  gate
  expect "pytest_args_reject_$cname" 1 'FAIL: app/booking.py pytest_args' "$want"
done

# A dangling option expecting a value cannot swallow a test path and widen the run.
project pytest_args_dangling_flag
module booking.py 20
test_calling test_booking.py booking
printf 'import app.booking\n\n\ndef test_rest():\n    assert app.booking.unused() == 1\n' > "$d/tests/test_other.py"
entry app/booking.py 100 tests/test_booking.py
printf 'pytest_args = ["--import-mode"]\n' >> "$d/pyproject.toml"
gate
expect pytest_args_dangling_flag 1 'FAIL: the tests for app/booking.py failed'

# A test entry starting with - is placed after -- so it cannot act as a flag and
# trigger whole-suite collection from testpaths.
project test_entry_flag_blocked
module booking.py 20
test_calling test_booking.py booking
printf 'import app.booking\n\n\ndef test_rest():\n    assert app.booking.unused() == 1\n' > "$d/tests/test_other.py"
entry app/booking.py 100 -v
gate
expect test_entry_flag_blocked 1 'FAIL: the tests for app/booking.py failed'

if [ "$failures" -gt 0 ]; then
  echo "$failures failed"
  exit 1
fi
echo "all passed"
