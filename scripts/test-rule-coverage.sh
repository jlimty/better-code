#!/bin/sh
# Fixture tests for shared/templates/rule-coverage.sh. Each case writes a spec
# and a list of test names into a fresh directory, runs the script, and prints
# PASS or FAIL. Exits 1 if any case failed. Run from anywhere:
#   sh scripts/test-rule-coverage.sh
set -eu

here=$(cd "$(dirname "$0")" && pwd)
RC="$here/../shared/templates/rule-coverage.sh"
work=$(mktemp -d "${TMPDIR:-/tmp}/test-rule-coverage.XXXXXX")
trap 'rm -rf "$work"' EXIT
failures=0

pass() { echo "PASS $1"; }
fail() { echo "FAIL $1: $2"; failures=$((failures + 1)); }

# run NAME SPEC NAMES: writes SPEC (printf format) to NAME/spec.md and NAMES
# (printf format) to NAME/names, runs the script, and sets $status, $out (stdout)
# and $err (stderr).
run() {
  d="$work/$1"
  mkdir -p "$d"
  printf '%b' "$2" > "$d/spec.md"
  printf '%b' "$3" > "$d/names"
  status=0
  sh "$RC" "$d/spec.md" < "$d/names" > "$d/out" 2> "$d/err" || status=$?
  out=$(cat "$d/out")
  err=$(cat "$d/err")
}

# expect NAME STATUS STDOUT_SUBSTRING [STDERR_SUBSTRING...]
expect() {
  name=$1
  want=$2
  want_out=$3
  shift 3
  if [ "$status" -ne "$want" ]; then
    fail "$name" "exit $status, want $want; stdout: $out; stderr: $err"
    return
  fi
  case $out in
    *"$want_out"*) ;;
    *) fail "$name" "stdout lacks '$want_out': $out"; return ;;
  esac
  for e in "$@"; do
    case $err in
      *"$e"*) ;;
      *) fail "$name" "stderr lacks '$e': $err"; return ;;
    esac
  done
  pass "$name"
}

# expect_no_err NAME SUBSTRING: the last run's stderr lacks SUBSTRING (checked
# after expect, which reports the case's PASS or FAIL itself).
expect_no_err() {
  case $err in
    *"$2"*) fail "$1" "stderr has '$2': $err" ;;
    *) ;;
  esac
}

# --- cases ---

run list_rules_covered '# Spec\n\n- **BOOK-1** a\n- **BOOK-2** b\n' 'TestCreate_BOOK1_X\ntest_book2_y\n'
expect list_rules_covered 0 'rule-coverage: 2 rules, 2 covered'

run table_rules_covered '| ID | Rule |\n|---|---|\n| ROOM-1 | a |\n| **ROOM-2** | b |\n' 'test_room1_a\nroom2_b\n'
expect table_rules_covered 0 'rule-coverage: 2 rules, 2 covered'

run punctuation_in_bold '- **A-1:** x\n- **A-2.** x\n- **A-3**: x\n' 'a1\na2\na3\n'
expect punctuation_in_bold 0 'rule-coverage: 3 rules, 3 covered'

run separators '- **BOOK-12** a\n- **BOOK-13** b\n- **BOOK-14** c\n- **BOOK-15** d\n' 'x_BOOK12\nx_book_13\nBOOK-14: t\nbook15\n'
expect separators 0 'rule-coverage: 4 rules, 4 covered'

run uncovered_rule '- **BOOK-1** a\n- **BOOK-2** b\n' 'test_book1_a\n'
expect uncovered_rule 1 'rule-coverage: 2 rules, 1 covered' 'rule-coverage: BOOK-2 has no test named after it'

run digit_boundary '- **BOOK-1** a\n' 'test_book10_a\n'
expect digit_boundary 1 'rule-coverage: 1 rules, 0 covered' \
  'rule-coverage: BOOK-1 has no test named after it' \
  'rule-coverage: test_book10_a names BOOK-10, which'

run orphan_id '- **BOOK-1** a\n' 'test_book1_a\ntest_book7_b\n'
expect orphan_id 1 'rule-coverage: 1 rules, 1 covered' 'rule-coverage: test_book7_b names BOOK-7, which'
case $err in
  *"does not define"*) pass orphan_id_message ;;
  *) fail orphan_id_message "stderr: $err" ;;
esac

run orphan_ignores_other_prefixes '- **BOOK-1** a\n' 'test_book1_a\ntest_http2_upgrade\n'
expect orphan_ignores_other_prefixes 0 'rule-coverage: 1 rules, 1 covered'

run prefix_must_start_word '- **BOOK-6** a\n' 'createBook6Allows\nebook6\n'
expect prefix_must_start_word 1 'rule-coverage: 1 rules, 0 covered' 'rule-coverage: BOOK-6 has no test named after it'

run case_insensitive '- **AUTH-3** a\n' 'Auth3_rejects\n'
expect case_insensitive 0 'rule-coverage: 1 rules, 1 covered'

run cross_reference_not_a_rule '- **BOOK-1** a, see BOOK-9\n\nBOOK-8 is retired.\n\n## BOOK-7\n\n| BOOK-2 | see BOOK-5 |\n' 'book1\nbook2\n'
expect cross_reference_not_a_rule 0 'rule-coverage: 2 rules, 2 covered'

run duplicate_rule '- **BOOK-1** a\n- **BOOK-1** b\n' 'book1\n'
expect duplicate_rule 1 '' 'rule-coverage: BOOK-1 is defined more than once in'

run empty_spec '# Spec\n\nNo rules yet.\n' 'book1\n'
expect empty_spec 1 '' 'defines no rules'

run empty_names '- **BOOK-1** a\n' '\n  \n'
expect empty_names 1 '' 'rule-coverage: no test names on standard input'

d="$work/missing_spec"
mkdir -p "$d"
status=0
err=$(echo book1 | sh "$RC" "$d/nope.md" 2>&1 >/dev/null) || status=$?
out=
expect missing_spec 1 '' 'rule-coverage: no such file:'

status=0
err=$(sh "$RC" < /dev/null 2>&1 >/dev/null) || status=$?
out=
expect no_args 1 '' 'rule-coverage: usage: rule-coverage.sh SPEC... < test-names'

# run2 NAME SPEC1 SPEC2 NAMES: as run, with two spec files a.md and b.md.
run2() {
  d="$work/$1"
  mkdir -p "$d"
  printf '%b' "$2" > "$d/a.md"
  printf '%b' "$3" > "$d/b.md"
  printf '%b' "$4" > "$d/names"
  status=0
  sh "$RC" "$d/a.md" "$d/b.md" < "$d/names" > "$d/out" 2> "$d/err" || status=$?
  out=$(cat "$d/out")
  err=$(cat "$d/err")
}

run2 two_specs_covered '- **RATE-1** a\n' '- **HOLD-1** b\n' 'rate1\nhold1\n'
expect two_specs_covered 0 'rule-coverage: 2 rules, 2 covered'

run2 two_specs_second_uncovered '- **RATE-1** a\n' '- **HOLD-1** b\n' 'rate1\n'
expect two_specs_second_uncovered 1 'rule-coverage: 2 rules, 1 covered' 'rule-coverage: HOLD-1 has no test named after it'

run2 two_specs_orphan '- **RATE-1** a\n' '- **HOLD-1** b\n' 'rate1\nhold1\nhold2\n'
expect two_specs_orphan 1 '' 'hold2 names HOLD-2, which' 'b.md'

run2 two_specs_duplicate '- **RATE-1** a\n' '- **RATE-1** b\n' 'rate1\n'
expect two_specs_duplicate 1 '' 'rule-coverage: RATE-1 is defined more than once in' 'a.md' 'b.md'

# A fence left open in one file must not hide the next file's rules.
run2 two_specs_unclosed_fence '- **RATE-1** a\n```\n' '- **HOLD-1** b\n' 'rate1\nhold1\n'
expect two_specs_unclosed_fence 1 '' 'a.md: the code fence opened on line 2 is never closed'

# A listed note with no rules fails, even while another file has rules.
run2 two_specs_one_without_rules '# Holds\n\nOpen.\n' '- **HOLD-1** b\n' 'hold1\n'
expect two_specs_one_without_rules 1 '' 'a.md defines no rules'
expect_no_err two_specs_one_without_rules 'b.md defines no rules'

d="$work/two_specs_repeated"
mkdir -p "$d"
printf '%s\n' '- **RATE-1** a' > "$d/a.md"
status=0
err=$(echo rate1 | sh "$RC" "$d/a.md" "$d/a.md" 2>&1 >/dev/null) || status=$?
out=
expect two_specs_repeated 1 '' 'a.md is named more than once'

d="$work/two_specs_missing"
mkdir -p "$d"
printf '%s\n' '- **RATE-1** a' > "$d/a.md"
status=0
err=$(echo rate1 | sh "$RC" "$d/a.md" "$d/nope.md" 2>&1 >/dev/null) || status=$?
out=
expect two_specs_missing 1 '' 'rule-coverage: no such file:' 'nope.md'

run crlf_spec_and_names '- **BOOK-1** a\r\n' 'test_book1_a\r\n'
expect crlf_spec_and_names 0 'rule-coverage: 1 rules, 1 covered'

run title_with_spaces '- **BOOK-4** a\n' 'BOOK-4: of 40 simultaneous requests, exactly one wins\n'
expect title_with_spaces 0 'rule-coverage: 1 rules, 1 covered'

run one_name_two_rules '- **BOOK-1** a\n- **BOOK-2** b\n' 'test_book1_and_book2\n'
expect one_name_two_rules 0 'rule-coverage: 2 rules, 2 covered'

run leading_zero '- **BOOK-1** a\n' 'test_book01_a\n'
expect leading_zero 0 'rule-coverage: 1 rules, 1 covered'


# --- review fixes ---

run prefix_with_digits_longest_wins '- **BOOK-2** a\n- **BOOK2-1** b\n' 'test_book2_1\n'
expect prefix_with_digits_longest_wins 1 'rule-coverage: 2 rules, 1 covered' 'rule-coverage: BOOK-2 has no test named after it'

run digit_prefix_not_an_orphan '- **S-1** a\n- **S3-1** b\n' 'test_s1\ntest_s3_1\n'
expect digit_prefix_not_an_orphan 0 'rule-coverage: 2 rules, 2 covered'

run ordered_and_nested_lists '1. **BOOK-1** a\n10) **BOOK-2** b\n  - **BOOK-3** c\n- [ ] **BOOK-4** d\n> - **BOOK-5** e\n' 'book1\nbook2\nbook3\nbook4\n'
expect ordered_and_nested_lists 1 'rule-coverage: 5 rules, 4 covered' 'rule-coverage: BOOK-5 has no test named after it'

run table_shapes '| **BOOK-1**: | a |\n| BOOK-2: | b |\nBOOK-3 | c |\n' 'book1\nbook2\n'
expect table_shapes 1 'rule-coverage: 3 rules, 2 covered' 'rule-coverage: BOOK-3 has no test named after it'

run code_fence_not_rules '- **BOOK-1** a\n\n```md\n- **EX-1** example\n```\n~~~\n| EX-2 | example |\n~~~\n' 'book1\n'
expect code_fence_not_rules 0 'rule-coverage: 1 rules, 1 covered'

# --- fence matching ---

# A shorter fence inside a longer one is example text, not a closing fence, so
# BOOK-2 after the example is still a rule.
run shorter_fence '- **BOOK-1** first\n````markdown\n```\n````\n- **BOOK-2** second\n' 'test_book1\n'
expect shorter_fence 1 '2 rules, 1 covered' 'BOOK-2 has no test'

run tilde_fence '- **BOOK-1** a\n~~~\n- **EX-1** example\n~~~\n- **BOOK-2** b\n' 'book1\n'
expect tilde_fence 1 '2 rules, 1 covered' 'BOOK-2 has no test'

run mixed_delimiters '- **BOOK-1** a\n```\n~~~\n- **EX-1** example\n```\n- **BOOK-2** b\n' 'book1\n'
expect mixed_delimiters 1 '2 rules, 1 covered' 'BOOK-2 has no test'

run tilde_holds_backticks '- **BOOK-1** a\n~~~~\n```\n- **EX-1** example\n```\n~~~~\n- **BOOK-2** b\n' 'book1\n'
expect tilde_holds_backticks 1 '2 rules, 1 covered' 'BOOK-2 has no test'

run longer_closing_run '- **BOOK-1** a\n```\n- **EX-1** example\n`````\n- **BOOK-2** b\n' 'book1\n'
expect longer_closing_run 1 '2 rules, 1 covered' 'BOOK-2 has no test'

# A fence line with text after the run (an info string) opens, never closes.
run trailing_text_not_a_close '- **BOOK-1** a\n```\n```md\n- **EX-1** example\n```\n- **BOOK-2** b\n' 'book1\n'
expect trailing_text_not_a_close 1 '2 rules, 1 covered' 'BOOK-2 has no test'

run closing_trailing_spaces '- **BOOK-1** a\n```md\n- **EX-1** example\n```  \t\n- **BOOK-2** b\n' 'book1\n'
expect closing_trailing_spaces 1 '2 rules, 1 covered' 'BOOK-2 has no test'

run crlf_fences '- **BOOK-1** a\r\n````\r\n```\r\n- **EX-1** example\r\n````\r\n- **BOOK-2** b\r\n' 'book1\r\n'
expect crlf_fences 1 '2 rules, 1 covered' 'BOOK-2 has no test'

run rule_like_line_in_example '- **BOOK-1** a\n```md\n- **BOOK-2** example\n| BOOK-3 | example |\n```\n' 'book1\n'
expect rule_like_line_in_example 0 '1 rules, 1 covered'

run indented_fence '- **BOOK-1** a\n   ```\n- **EX-1** example\n   ```\n- **BOOK-2** b\n' 'book1\nbook2\n'
expect indented_fence 0 '2 rules, 2 covered'

run unclosed_fence '- **BOOK-1** a\n\n````md\n- **BOOK-2** b\n```\n' 'book1\nbook2\n'
expect unclosed_fence 1 '' 'the code fence opened on line 3 is never closed'

run unclosed_tilde_fence '- **BOOK-1** a\n~~~\n' 'book1\n'
expect unclosed_tilde_fence 1 '' 'opened on line 2 is never closed'

run spec_leading_zero '- **BOOK-01** a\n' 'test_book1_a\n'
expect spec_leading_zero 0 'rule-coverage: 1 rules, 1 covered'

run huge_numbers_differ '- **BOOK-12345678901234567890** a\n' 'book12345678901234567891\n'
expect huge_numbers_differ 1 'rule-coverage: 1 rules, 0 covered' 'has no test named after it'

run crlf_blank_names '- **BOOK-1** a\n' '\r\n\r\n'
expect crlf_blank_names 1 '' 'rule-coverage: no test names on standard input'

d="$work/unreadable_spec"
mkdir -p "$d"
printf -- '- **BOOK-1** a\n' > "$d/spec.md"
chmod 000 "$d/spec.md"
status=0
err=$(echo book1 | sh "$RC" "$d/spec.md" 2>&1 >/dev/null) || status=$?
out=
chmod 644 "$d/spec.md"
expect unreadable_spec 1 '' 'rule-coverage: cannot read'

d="$work/spec_path_with_equals"
mkdir -p "$d"
printf -- '- **BOOK-1** a\n' > "$d/spec=v2.md"
status=0
out=$(cd "$d" && echo book1 | sh "$RC" 'spec=v2.md' 2>/dev/null) || status=$?
err=
expect spec_path_with_equals 0 'rule-coverage: 1 rules, 1 covered'

# --- final review fixes ---

run wide_bold_label_is_a_rule '- **BOOK-1 Overlap:** a\n- **BOOK-2** b\n' 'book2\n'
expect wide_bold_label_is_a_rule 1 'rule-coverage: 2 rules, 1 covered' 'rule-coverage: BOOK-1 has no test named after it'

run wide_label_shapes '- **BOOK-1 — No overlaps.** a\n- **BOOK-2: No overlaps** b\n| BOOK-3 — Overlap | c |\n| **BOOK-4** (draft) | d |\n' 'book1\nbook2\nbook3\nbook4\n'
expect wide_label_shapes 0 'rule-coverage: 4 rules, 4 covered'

run id_glued_to_text_is_not_a_rule '- **BOOK-1** a\n- **BOOK-2x** b\n| BOOK-3x | c |\nBOOK-4 is retired | see the log |\n' 'book1\n'
expect id_glued_to_text_is_not_a_rule 0 'rule-coverage: 1 rules, 1 covered'

# --- deferred minors ---

# Windows editors write a UTF-8 byte-order mark before the first line.
run bom_before_first_rule '\357\273\277- **BOOK-1** a\n- **BOOK-2** b\n' 'book2\n'
expect bom_before_first_rule 1 'rule-coverage: 2 rules, 1 covered' 'rule-coverage: BOOK-1 has no test named after it'

run bom_before_table_rule '\357\273\277| BOOK-1 | a |\n' 'book1\n'
expect bom_before_table_rule 0 'rule-coverage: 1 rules, 1 covered'

# --- skipped tests ---

run hint_when_uncovered '- **BOOK-1** a\n- **BOOK-2** b\n' 'book1\n'
expect hint_when_uncovered 1 'rule-coverage: 2 rules, 1 covered' 'rule-coverage: BOOK-2 has no test named after it' 'is not listed, so it covers no rule'

run no_hint_when_covered '- **BOOK-1** a\n' 'book1\n'
expect no_hint_when_covered 0 'rule-coverage: 1 rules, 1 covered'
expect_no_err no_hint_when_covered 'covers no rule'

run no_hint_for_orphan_only '- **BOOK-1** a\n' 'book1\nbook2\n'
expect no_hint_for_orphan_only 1 'rule-coverage: 1 rules, 1 covered' 'BOOK-2, which'
expect_no_err no_hint_for_orphan_only 'covers no rule'

# --- copies ---

# Every skill and every eval fixture carries a copy; each must match the
# template, so the tests above cover what projects actually run.
ok=1
for copy in "$here"/../skills/*/templates/rule-coverage.sh \
  "$here"/../evals/better-code-go/fixtures/booking/scripts/rule-coverage.sh \
  "$here"/../evals/better-code-go/fixtures/ci-service/scripts/rule-coverage.sh \
  "$here"/../evals/better-code-python/fixtures/booking/scripts/rule-coverage.sh \
  "$here"/../evals/better-code-python/fixtures/ci-service/scripts/rule-coverage.sh \
  "$here"/../evals/better-code-typescript/fixtures/booking/scripts/rule-coverage.sh \
  "$here"/../evals/better-code-typescript/fixtures/ci-service/scripts/rule-coverage.sh; do
  if ! cmp -s "$RC" "$copy"; then
    fail copies_match "${copy#"$here"/../} differs from shared/templates/rule-coverage.sh or is missing"
    ok=0
  fi
done
[ "$ok" -eq 1 ] && pass copies_match

# Every fixture spec still parses: its fences close and it defines rules.
for spec in "$here"/../evals/*/fixtures/*/docs/spec.md; do
  [ -f "$spec" ] || continue
  status=0
  err=$(echo x | sh "$RC" "$spec" 2>&1 >/dev/null) || status=$?
  case $err in
    *"never closed"* | *"defines no rules"*) fail fixture_spec_parses "${spec#"$here"/../}: $err" ;;
    *) pass "fixture_spec_parses ${spec#"$here"/../evals/}" ;;
  esac
done

if [ "$failures" -gt 0 ]; then
  echo "$failures failed"
  exit 1
fi
echo "all passed"
