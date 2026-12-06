#!/bin/sh
# Fixture tests for skills/better-code-go/templates/skipped-tests.go. Each case
# builds a small Go module, pipes `go test -list` of it into the helper, and
# prints PASS or FAIL. Exits 1 if any case failed. Run from anywhere:
#   sh scripts/test-skipped-tests.sh
set -eu

here=$(cd "$(dirname "$0")" && pwd)
HELPER="$here/../skills/better-code-go/templates/skipped-tests.go"
work=$(mktemp -d)
trap 'rm -rf "$work"' EXIT
failures=0

pass() { echo "PASS $1"; }
fail() { echo "FAIL $1: $2"; failures=$((failures + 1)); }

if ! command -v go > /dev/null 2>&1; then
  echo "test-skipped-tests: go not found" >&2
  exit 1
fi

# module NAME: makes the fixture module NAME (example.com/m, go 1.21) and sets $d
# and $name.
module() {
  name=$1
  d="$work/$1"
  mkdir -p "$d/a" "$d/b"
  printf 'module example.com/m\n\ngo 1.21\n' > "$d/go.mod"
}

# helper_run: runs the helper in $d with $in as stdin; sets $status, $out, $err.
helper_run() {
  status=0
  (cd "$d" && printf '%s\n' "$in" | go run "$HELPER") > "$d/out" 2> "$d/err" || status=$?
  out=$(cat "$d/out")
  err=$(cat "$d/err")
}

# run: lists the tests of the module in $d, then runs the helper on that.
run() {
  in=$(cd "$d" && go test -list '.*' ./... 2>&1)
  helper_run
}

# expect_list WANT: exit 0 and stdout equal to WANT (newline-separated).
expect_list() {
  if [ "$status" -ne 0 ]; then
    fail "$name" "exit $status; stdout: $out; stderr: $err"
  elif [ "$out" != "$1" ]; then
    fail "$name" "stdout: '$out', want '$1'"
  else
    pass "$name"
  fi
}

# expect_error: exit 1 and a skipped-tests: message on stderr.
expect_error() {
  if [ "$status" -ne 1 ]; then
    fail "$name" "exit $status, want 1; stdout: $out; stderr: $err"
    return
  fi
  case $err in
    *"skipped-tests:"*) pass "$name" ;;
    *) fail "$name" "stderr lacks 'skipped-tests:': $err" ;;
  esac
}

# --- cases ---

module drops_unconditional
cat > "$d/a/a_test.go" <<'GO'
package a

import "testing"

func TestA_BOOK1_Plain(t *testing.T) {}

func TestA_BOOK2_Skip(t *testing.T) { t.Skip("later") }

func TestA_BOOK3_Skipf(t *testing.T) { t.Skipf("%s", "x") }

func TestA_BOOK4_SkipNow(t *testing.T) { t.SkipNow() }

func FuzzA_BOOK5(f *testing.F) { f.Skip() }

func A() {}

func ExampleA() {
	// Output:
}
GO
run
expect_list "TestA_BOOK1_Plain
ExampleA"

module keeps_conditional
cat > "$d/a/a_test.go" <<'GO'
package a

import (
	"os"
	"testing"
)

func TestA_BOOK1(t *testing.T) {
	if os.Getenv("NOPE") == "" {
		t.Skip("needs NOPE")
	}
}
GO
run
expect_list "TestA_BOOK1"

module keeps_later_skip
cat > "$d/a/a_test.go" <<'GO'
package a

import "testing"

func TestA_BOOK1(t *testing.T) {
	x := 1
	_ = x
	t.Skip()
}
GO
run
expect_list "TestA_BOOK1"

module other_param_name
cat > "$d/a/a_test.go" <<'GO'
package a

import "testing"

func TestA_BOOK6(tt *testing.T) { tt.Skip() }
GO
run
expect_list ""

# The package-level variable is never called: listing runs nothing.
module other_receiver_not_param
cat > "$d/a/a_test.go" <<'GO'
package a

import "testing"

var other testing.TB

func TestA_BOOK1(t *testing.T) { other.Skip() }
GO
run
expect_list "TestA_BOOK1"

module renamed_testing_import
cat > "$d/a/a_test.go" <<'GO'
package a

import tst "testing"

func TestA_BOOK7(t *tst.T) { t.Skip() }
GO
run
expect_list ""

module external_test_package
cat > "$d/a/a_test.go" <<'GO'
package a_test

import "testing"

func TestA_BOOK1(t *testing.T) { t.Skip() }
GO
run
expect_list ""

module same_name_two_packages
cat > "$d/a/a_test.go" <<'GO'
package a

import "testing"

func TestShared_BOOK8(t *testing.T) { t.Skip() }
GO
cat > "$d/b/b_test.go" <<'GO'
package b

import "testing"

func TestShared_BOOK8(t *testing.T) {}
GO
run
expect_list "TestShared_BOOK8"

# Only the files the build selects are read, so a stub under another tag does
# not hide the real test.
module skip_stub_under_other_tag
cat > "$d/a/real_unix_test.go" <<'GO'
//go:build unix

package a

import "testing"

func TestA_BOOK9_Tagged(t *testing.T) {}
GO
cat > "$d/a/stub_other_test.go" <<'GO'
//go:build !unix

package a

import "testing"

func TestA_BOOK9_Tagged(t *testing.T) { t.Skip("unix only") }
GO
run
expect_list "TestA_BOOK9_Tagged"

module package_outside_module
in=$(printf 'TestX\nok  \tother.com/x\t0.1s')
helper_run
expect_error

module unpaired_names
in='TestX'
helper_run
expect_error

module unparsable_test_file
printf 'func (\n' > "$d/a/bad_test.go"
in=$(printf 'TestX\nok  \texample.com/m/a\t0.1s')
helper_run
expect_error

name=no_go_mod
d="$work/no_go_mod"
mkdir -p "$d"
in=$(printf 'TestX\nok  \texample.com/m/a\t0.1s')
helper_run
expect_error

module editor_lock_file_ignored
cat > "$d/a/a_test.go" <<'GO'
package a

import "testing"

func TestA_BOOK1_Plain(t *testing.T) {}
GO
ln -s nowhere "$d/a/.#a_test.go"
run
expect_list "TestA_BOOK1_Plain"

# The other way round: the selected definition skips, and a definition the
# build leaves out does not. `go test` runs the one that skips, so the name
# covers no rule.
module selected_definition_skips
cat > "$d/a/real_unix_test.go" <<'GO'
//go:build unix

package a

import "testing"

func TestA_BOOK10_Tagged(t *testing.T) { t.Skip("not here") }
GO
cat > "$d/a/other_test.go" <<'GO'
//go:build !unix

package a

import "testing"

func TestA_BOOK10_Tagged(t *testing.T) {}
GO
run
expect_list ""

# A test behind a custom tag is read only when the helper gets the same tag.
module custom_tag_passed
cat > "$d/a/tagged_test.go" <<'GO'
//go:build integration

package a

import "testing"

func TestA_BOOK11_Integration(t *testing.T) { t.Skip("later") }
GO
cat > "$d/a/plain_test.go" <<'GO'
package a

import "testing"

func TestA_BOOK12_Plain(t *testing.T) {}
GO
in=$(cd "$d" && go test -list '.*' -tags=integration ./... 2>&1)
status=0
(cd "$d" && printf '%s\n' "$in" | go run "$HELPER" -tags=integration) > "$d/out" 2> "$d/err" || status=$?
out=$(cat "$d/out")
err=$(cat "$d/err")
expect_list "TestA_BOOK12_Plain"

# -race sets the race tag: a test file excluded under the race detector is not
# what the blocking suite runs, so the definition that is selected decides.
module race_tag_selects
cat > "$d/a/norace_test.go" <<'GO'
//go:build !race

package a

import "testing"

func TestA_BOOK13_Race(t *testing.T) {}
GO
cat > "$d/a/race_test.go" <<'GO'
//go:build race

package a

import "testing"

func TestA_BOOK13_Race(t *testing.T) { t.Skip("too slow under the race detector") }
GO
in="TestA_BOOK13_Race
ok  	example.com/m/a	0.1s"
status=0
(cd "$d" && printf '%s\n' "$in" | go run "$HELPER" -race) > "$d/out" 2> "$d/err" || status=$?
out=$(cat "$d/out")
err=$(cat "$d/err")
expect_list ""

module unknown_argument_fails
in="ok  	example.com/m/a	0.1s"
status=0
(cd "$d" && printf '%s\n' "$in" | go run "$HELPER" --tag=x) > "$d/out" 2> "$d/err" || status=$?
out=$(cat "$d/out")
err=$(cat "$d/err")
expect_error

# The Go eval fixtures carry a copy of the helper; it must match the template.
fixtures="$here/../evals/better-code-go/fixtures"
ok=1
for f in booking ci-service; do
  if ! cmp -s "$HELPER" "$fixtures/$f/scripts/skipped-tests.go"; then
    fail fixture_copies_match "$f/scripts/skipped-tests.go differs from the template or is missing"
    ok=0
  fi
done
[ "$ok" -eq 1 ] && pass fixture_copies_match

if [ "$failures" -gt 0 ]; then
  echo "$failures failed"
  exit 1
fi
echo "all passed"
