#!/bin/sh
# Tests for the Python rules gate: skills/better-code-python/templates/rule_names.py
# and the `rules` recipe of both Python eval fixtures' Makefiles. Each case
# builds a small pytest project in a fresh directory with a fixture's Makefile
# and the shipped scripts, runs its real `make rules`, and prints PASS or FAIL.
# Exits 1 if any case failed.
#
# pytest, pytest-cov and coverage are real, from the locked environment in
# scripts/gate-tests, installed into the temporary directory. The only double
# is `uv`: `uv run CMD ARGS` runs CMD from that environment, so the projects
# need no lock file and no network. Needs uv and make; a missing one fails.
# Run from anywhere:
#   sh scripts/test-python-rules.sh
set -eu

here=$(cd "$(dirname "$0")" && pwd)
root=$(cd "$here/.." && pwd)
templates=$root/skills/better-code-python/templates
work=$(mktemp -d "${TMPDIR:-/tmp}/test-python-rules.XXXXXX")
trap 'rm -rf "$work"' EXIT
failures=0

pass() { echo "PASS $1"; }
fail() { echo "FAIL $1: $2"; failures=$((failures + 1)); }

for tool in uv make; do
  command -v "$tool" > /dev/null 2>&1 || { echo "test-python-rules: $tool not found" >&2; exit 1; }
done

venv=$work/venv
UV_PROJECT_ENVIRONMENT=$venv uv sync --locked --quiet --project "$here/gate-tests" || {
  echo "test-python-rules: could not install scripts/gate-tests" >&2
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
unset PYTEST_ADDOPTS

# project NAME FIXTURE ADDOPTS: a pytest project in $d with FIXTURE's Makefile,
# the shipped scripts, and ADDOPTS as its pytest addopts. Cases add tests/ and
# docs/spec.md.
project() {
  name=$1
  d=$work/$2/$1
  mkdir -p "$d/scripts" "$d/tests" "$d/docs" "$d/tools/gitleaks"
  cp "$root/evals/better-code-python/fixtures/$2/Makefile" "$d/Makefile"
  cp "$templates/rule-coverage.sh" "$templates/rule_names.py" "$d/scripts/"
  : > "$d/tools/gitleaks/Dockerfile"
  cat > "$d/pyproject.toml" <<EOF
[tool.pytest.ini_options]
testpaths = ["tests"]
pythonpath = ["."]
markers = ["fast: quick tests", "slow: slow tests"]
addopts = '$3'
EOF
}

# spec IDS...: docs/spec.md with one list rule per ID.
spec() {
  for id in "$@"; do printf -- '- **%s** a rule\n' "$id"; done > "$d/docs/spec.md"
}

# rules [MAKE ARGS...]: runs `make rules` in $d; sets $status and $out
# (stdout and stderr together).
rules() {
  status=0
  out=$(cd "$d" && make -s rules "$@" 2>&1) || status=$?
}

# suite [PYTEST ARGS...]: runs the real pytest in $d, as `make test` would.
suite() {
  status=0
  out=$(cd "$d" && "$venv/bin/pytest" -p no:cacheprovider "$@" 2>&1) || status=$?
}

# old_rules: the recipe before this change (baseline 63588b1), kept to show
# the false pass it allowed.
old_rules() {
  status=0
  out=$(cd "$d" && {
    o=$("$venv/bin/pytest" -p no:cacheprovider --collect-only -q -o addopts= -m "not skip") &&
      printf '%s\n' "$o" | grep '::' | sed -e 's/\[.*$//' -e 's/.*:://' | sh scripts/rule-coverage.sh docs/spec.md
  } 2>&1) || status=$?
}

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

# expect_nonzero CASE SUBSTRING...: as expect, for any non-zero exit.
expect_nonzero() {
  c=$1
  shift
  if [ "$status" -eq 0 ]; then
    fail "$c" "exit 0, want non-zero; output: $out"
    return
  fi
  status=1
  expect "$c" 1 "$@"
}

# expect_absent CASE SUBSTRING: the last run's output lacks SUBSTRING.
expect_absent() {
  case $out in
    *"$2"*) fail "$1" "output has '$2': $out" ;;
    *) ;;
  esac
}

for fixture in booking ci-service; do
  # --- deselected_rule: addopts deselects the only test for BOOK-2 ---
  project deselected_rule "$fixture" '-k "not slow"'
  spec BOOK-1 BOOK-2
  cat > "$d/tests/test_book.py" <<'PY'
def test_book1():
    assert True


def test_book2_slow():
    assert False
PY
  suite
  expect "deselected_rule_suite_$fixture" 0 '1 passed, 1 deselected'
  rules
  expect_nonzero "deselected_rule_$fixture" 'rule-coverage: 2 rules, 1 covered' 'BOOK-2 has no test'
  old_rules
  expect "deselected_rule_old_recipe_false_pass_$fixture" 0 'rule-coverage: 2 rules, 2 covered'
  # The control: selection restored and the second test passing.
  sed -i.bak "s/^addopts = .*/addopts = ''/" "$d/pyproject.toml"
  sed -i.bak 's/assert False/assert True/' "$d/tests/test_book.py"
  suite
  expect "deselected_rule_control_suite_$fixture" 0 '2 passed'
  rules
  expect "deselected_rule_control_$fixture" 0 'rule-coverage: 2 rules, 2 covered'

  # --- marker_and_skip: a configured -m survives, skip markers drop out ---
  project marker_and_skip "$fixture" '-m fast'
  spec BOOK-1 BOOK-2 BOOK-3 BOOK-4 BOOK-5 BOOK-6 BOOK-7
  cat > "$d/tests/test_a.py" <<'PY'
import pytest


@pytest.mark.fast
def test_book1():
    pass


def test_book2():
    pass


@pytest.mark.fast
@pytest.mark.skip(reason="later")
def test_book3():
    pass


@pytest.mark.fast
class TestGroup:
    pytestmark = pytest.mark.skip(reason="inherited from the class")

    def test_book4(self):
        pass


@pytest.mark.fast
@pytest.mark.skipif(True, reason="conditional: still counts")
def test_book5():
    pass


@pytest.mark.fast
def test_book7_needs_db():
    pass
PY
  cat > "$d/tests/test_b.py" <<'PY'
import pytest

pytestmark = [pytest.mark.fast, pytest.mark.skip(reason="inherited from the module")]


def test_book6():
    pass
PY
  cat > "$d/tests/conftest.py" <<'PY'
import pytest


def pytest_collection_modifyitems(items):
    for item in items:
        if "needs_db" in item.name:
            item.add_marker(pytest.mark.skip(reason="no database"))
PY
  rules
  expect_nonzero "marker_and_skip_$fixture" 'rule-coverage: 7 rules, 2 covered' \
    'BOOK-2 has no test' 'BOOK-3 has no test' 'BOOK-4 has no test' 'BOOK-6 has no test' 'BOOK-7 has no test'
  expect_absent "marker_and_skip_$fixture" 'BOOK-1 has no test'
  expect_absent "marker_and_skip_$fixture" 'BOOK-5 has no test'

  # --- cli_exclusion: PYTEST_SELECT, shared with `make test`, deselects ---
  project cli_exclusion "$fixture" ''
  spec BOOK-1 BOOK-2
  printf 'def test_book1():\n    pass\n\n\ndef test_book2():\n    pass\n' > "$d/tests/test_x.py"
  rules
  expect "cli_exclusion_control_$fixture" 0 'rule-coverage: 2 rules, 2 covered'
  rules 'PYTEST_SELECT=-k "not book2"'
  expect_nonzero "cli_exclusion_$fixture" 'rule-coverage: 2 rules, 1 covered' 'BOOK-2 has no test'
  status=0
  grep -q '^	uv run pytest $(PYTEST_SELECT)' "$d/Makefile" || status=$?
  out="Makefile test recipe: $(grep -n 'uv run pytest' "$d/Makefile" || true)"
  expect "cli_exclusion_shared_with_test_$fixture" 0

  # --- pytest_addopts: the environment's PYTEST_ADDOPTS applies too ---
  status=0
  out=$(cd "$d" && PYTEST_ADDOPTS='-k "not book2"' make -s rules 2>&1) || status=$?
  expect_nonzero "pytest_addopts_$fixture" 'rule-coverage: 2 rules, 1 covered' 'BOOK-2 has no test'

  # --- last_failed: a configured --lf selects as in the suite, which needs ---
  # --- pytest's cache provider, and the listing leaves the cache alone ---
  project last_failed "$fixture" '--lf'
  spec BOOK-1 BOOK-2
  printf 'def test_book1():\n    pass\n\n\ndef test_book2():\n    assert False\n' > "$d/tests/test_l.py"
  rules
  expect "last_failed_no_cache_$fixture" 0 'rule-coverage: 2 rules, 2 covered'
  status=0
  out=$(cd "$d" && "$venv/bin/pytest" 2>&1) || status=$?
  expect_nonzero "last_failed_suite_records_$fixture" '1 failed, 1 passed'
  rules
  expect_nonzero "last_failed_$fixture" 'rule-coverage: 2 rules, 1 covered' 'BOOK-1 has no test'
  status=0
  out=$(cd "$d" && "$venv/bin/pytest" -v 2>&1) || status=$?
  expect_nonzero "last_failed_cache_kept_$fixture" '1 failed' 'tests/test_l.py::test_book2 FAILED'
  expect_absent "last_failed_cache_kept_$fixture" 'test_book1'
  sed -i.bak "s/^addopts = .*/addopts = ''/" "$d/pyproject.toml"
  rules PYTEST_SELECT=--lf
  expect_nonzero "last_failed_select_$fixture" 'rule-coverage: 2 rules, 1 covered' 'BOOK-1 has no test'

  # --- param_id: an ID only in a class name or a parameter id covers nothing ---
  project param_id "$fixture" ''
  spec BOOK-1 BOOK-2
  cat > "$d/tests/test_p.py" <<'PY'
import pytest


@pytest.mark.parametrize("n", [1, 2], ids=["book2-a", "book2-b"])
def test_book1_param(n):
    assert n


class TestBook2:
    def test_other(self):
        pass
PY
  rules
  expect_nonzero "param_id_$fixture" 'rule-coverage: 2 rules, 1 covered' 'BOOK-2 has no test'

  # --- collection_error: an import error fails the listing itself ---
  project collection_error "$fixture" ''
  spec BOOK-1
  printf 'def test_book1():\n    pass\n' > "$d/tests/test_ok.py"
  printf 'import missing_module_for_the_test\n\n\ndef test_book2():\n    pass\n' > "$d/tests/test_bad.py"
  rules
  expect_nonzero "collection_error_$fixture" 'missing_module_for_the_test' 'rules: pytest listing failed'
  expect_absent "collection_error_$fixture" 'rule-coverage:'

  # --- no_selection: nothing selected, or everything skipped, is a failure ---
  project no_selection "$fixture" '-k nothing_matches'
  spec BOOK-1
  printf 'def test_book1():\n    pass\n' > "$d/tests/test_x.py"
  rules
  expect_nonzero "no_selection_$fixture" 'the selection leaves no test' 'rules: pytest listing failed'
  project all_skipped "$fixture" ''
  spec BOOK-1
  printf 'import pytest\n\n\n@pytest.mark.skip\ndef test_book1():\n    pass\n' > "$d/tests/test_x.py"
  rules
  expect_nonzero "all_skipped_$fixture" 'the selection leaves no test' 'rules: pytest listing failed'

  # --- coverage_floor: a floor in addopts neither breaks the listing nor ---
  # --- changes the real suite's floor ---
  project coverage_floor "$fixture" '--cov=app --cov-report=term-missing --cov-fail-under=100'
  spec BOOK-1 BOOK-2
  printf 'def used():\n    return 1\n\n\ndef unused():\n    return 2\n' > "$d/app.py"
  printf 'import app\n\n\ndef test_book1():\n    assert app.used() == 1\n\n\ndef test_book2():\n    assert app.used()\n' > "$d/tests/test_app.py"
  rules
  expect "coverage_floor_rules_$fixture" 0 'rule-coverage: 2 rules, 2 covered'
  suite
  expect_nonzero "coverage_floor_suite_still_fails_$fixture" 'Required test coverage of 100% not reached'
done

# The fixtures carry a copy of each shipped script; each must match its template.
ok=1
for f in booking ci-service; do
  for s in rule_names.py rule-coverage.sh; do
    if ! cmp -s "$templates/$s" "$root/evals/better-code-python/fixtures/$f/scripts/$s"; then
      fail fixture_copies_match "$f/scripts/$s differs from the template or is missing"
      ok=0
    fi
  done
done
[ "$ok" -eq 1 ] && pass fixture_copies_match

if [ "$failures" -gt 0 ]; then
  echo "$failures failed"
  exit 1
fi
echo "all passed"
