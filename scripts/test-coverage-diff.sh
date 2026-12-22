#!/bin/sh
# Run the diff gate against disposable Git repositories and synthetic LCOV.
# Also run the test command from adoption.md with a Vitest double.
#   sh scripts/test-coverage-diff.sh
set -eu

here=$(cd "$(dirname "$0")" && pwd)
GATE=$here/../skills/better-code-typescript/templates/coverage-diff.mjs
[ -f "$GATE" ] || { echo "test-coverage-diff: gate not found at $GATE" >&2; exit 1; }
command -v node > /dev/null 2>&1 || { echo "test-coverage-diff: node not found" >&2; exit 1; }
command -v git > /dev/null 2>&1 || { echo "test-coverage-diff: git not found" >&2; exit 1; }

work=$(mktemp -d "${TMPDIR:-/tmp}/test-coverage-diff.XXXXXX")
trap 'rm -rf "$work"' EXIT
trap 'exit 1' HUP INT TERM
unset CI GITHUB_EVENT_NAME GITHUB_BASE_REF COVERAGE_DIFF_BASE COVERAGE_DIFF_MIN
failures=0

pass() { echo "PASS $1"; }
fail() { echo "FAIL $1: $2"; failures=$((failures + 1)); }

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

git_in() {
  _gd=$1
  shift
  git -C "$_gd" -c user.name=test -c user.email=test@example.invalid -c commit.gpgsign=false -c core.hooksPath=/dev/null "$@"
}

# init_repo NAME: creates a git repo on branch main with an initial src/legacy.ts
# commit and copies coverage-diff.mjs into scripts/.
init_repo() {
  d=$work/$1
  mkdir -p "$d/src" "$d/scripts" "$d/coverage"
  cp "$GATE" "$d/scripts/coverage-diff.mjs"
  git_in "$d" init -q -b main
  printf 'export function legacy(x: number): number {\n  return x;\n}\n' > "$d/src/legacy.ts"
  git_in "$d" add src/legacy.ts scripts/coverage-diff.mjs
  git_in "$d" commit -q -m "initial"
}

# run_gate [ARGS...]: runs coverage-diff.mjs inside $d with clean CI/GITHUB/COVERAGE env.
run_gate() {
  status=0
  out=$(cd "$d" && node scripts/coverage-diff.mjs "$@" 2>&1) || status=$?
}

# write_lines FILE COUNT: writes COUNT lines to FILE.
write_lines() {
  awk -v n="$2" 'BEGIN { for (i = 1; i <= n; i++) printf "export const line_%d = %d;\n", i, i }' > "$1"
}

# write_lcov FILE SF LINES_COVERED LINES_TOTAL BRANCH_COVERED BRANCH_TOTAL
write_lcov() {
  awk -v sf="$2" -v lc="$3" -v lt="$4" -v bc="$5" -v bt="$6" 'BEGIN {
    print "TN:"
    print "SF:" sf
    for (i = 1; i <= lt; i++) printf "DA:%d,%d\n", i, (i <= lc ? 1 : 0)
    for (i = 1; i <= bt; i++) printf "BRDA:%d,0,%d,%s\n", (i <= lt ? i : 1), i, (i <= bc ? "1" : "0")
    print "end_of_record"
  }' > "$1"
}

# 1. The exact floor passes for both metrics.
init_repo at_floor
write_lines "$d/src/new.ts" 10
write_lcov "$d/coverage/lcov.info" "src/new.ts" 8 10 4 5
run_gate
expect at_floor 0 'lines 80.0% (8/10), branches 80.0% (4/5)' '(min 80%/80%, base HEAD) ok'

# 2. Below floor (lines) fails and prints file breakdown + uncovered line ranges.
init_repo below_lines
write_lines "$d/src/new.ts" 10
write_lcov "$d/coverage/lcov.info" "src/new.ts" 7 10 5 5
run_gate
expect below_lines 0 'BELOW the floor (reported, not enforced)' 'lines 70.0% (7/10), branches 100.0% (5/5)' 'FAIL' 'src/new.ts:' 'uncovered lines: 8-10'

# 3. Rounding trap: 7999/10000 = 79.99% (displays as 80.0%) must still fall below 80%.
init_repo rounding_trap
write_lines "$d/src/big.ts" 10000
write_lcov "$d/coverage/lcov.info" "src/big.ts" 7999 10000 0 0
run_gate
expect rounding_trap 0 'BELOW the floor (reported, not enforced)' '7999/10000' 'FAIL'

# 3b. A decimal threshold is exact: 161/250 is exactly 64.4%.
init_repo decimal_floor
write_lines "$d/src/new.ts" 250
write_lcov "$d/coverage/lcov.info" src/new.ts 161 250 0 0
run_gate --min-lines 64.4
expect decimal_floor_exact 0 'lines 64.4% (161/250)' '(min 64.4%/80%'
write_lcov "$d/coverage/lcov.info" src/new.ts 160 250 0 0
run_gate --min-lines 64.4
expect decimal_floor_below 0 'BELOW the floor (reported, not enforced)' 'lines 64.0% (160/250)' 'FAIL'

# 4. Below floor (branches only): 100% lines, 60% branches -> reported with uncovered branch lines.
init_repo below_branches
write_lines "$d/src/branchy.ts" 10
write_lcov "$d/coverage/lcov.info" "src/branchy.ts" 10 10 3 5
run_gate
expect below_branches 0 'BELOW the floor (reported, not enforced)' 'lines 100.0% (10/10), branches 60.0% (3/5)' 'FAIL' 'uncovered branches on lines: 4-5'

# 5. No branches -> branches n/a, passes.
init_repo no_branches
write_lines "$d/src/plain.ts" 6
write_lcov "$d/coverage/lcov.info" "src/plain.ts" 6 6 0 0
run_gate
expect no_branches 0 'lines 100.0% (6/6), branches n/a' 'ok'

# 6. Tiny diff (< 5 executable lines) skipped, even at 0% coverage; --min-changed 1 catches it.
init_repo tiny_diff
write_lines "$d/src/small.ts" 4
write_lcov "$d/coverage/lcov.info" "src/small.ts" 0 4 0 0
run_gate
expect tiny_diff_skipped 0 '4 executable changed lines (< 5, base HEAD), skipped'
run_gate --min-changed 1
expect tiny_diff_enforced 0 'BELOW the floor (reported, not enforced)' 'lines 0.0% (0/4)' 'FAIL'

# 7. Staged + unstaged edits in an existing file both count against HEAD.
init_repo staged_and_unstaged
printf 'export function legacy(x: number): number {\n  const a = x + 1;\n  const b = a + 1;\n  const c = b + 1;\n  return c;\n}\n' > "$d/src/legacy.ts"
git_in "$d" add src/legacy.ts
printf 'export function legacy(x: number): number {\n  const a = x + 1;\n  const b = a + 1;\n  const c = b + 1;\n  const d = c + 1;\n  const e = d + 1;\n  const f = e + 1;\n  return f;\n}\n' > "$d/src/legacy.ts"
write_lcov "$d/coverage/lcov.info" src/legacy.ts 4 8 0 0
run_gate
expect staged_and_unstaged 0 'BELOW the floor (reported, not enforced)' 'lines 42.9% (3/7)' 'FAIL' 'uncovered lines: 5-8'

# 8. Feature branch: committed changes + uncommitted edits measured against main.
init_repo feature_branch
git_in "$d" checkout -q -b feat/widget
write_lines "$d/src/widget.ts" 6
git_in "$d" add src/widget.ts
git_in "$d" commit -q -m "add widget"
write_lcov "$d/coverage/lcov.info" "src/widget.ts" 3 6 0 0
run_gate
expect feature_branch_committed 0 'BELOW the floor (reported, not enforced)' 'lines 50.0% (3/6)' 'base main' 'FAIL'
write_lcov "$d/coverage/lcov.info" "src/widget.ts" 6 6 0 0
run_gate
expect feature_branch_covered 0 'lines 100.0% (6/6)' 'base main' 'ok'

# 9. PR CI (GITHUB_BASE_REF=main) with diverged origin/main: only PR changes count.
init_repo pr_ci
git_in "$d" checkout -q -b pr-branch
write_lines "$d/src/pr.ts" 6
git_in "$d" add src/pr.ts
git_in "$d" commit -q -m "pr work"
git_in "$d" checkout -q main
write_lines "$d/src/other.ts" 10
git_in "$d" add src/other.ts
git_in "$d" commit -q -m "unrelated main commit"
git_in "$d" update-ref refs/remotes/origin/main HEAD
git_in "$d" checkout -q pr-branch
# PR file is 100% covered; unrelated main file is 0% covered -> PR must PASS!
write_lcov "$d/coverage/lcov.info" src/pr.ts 6 6 0 0
write_lcov "$d/second.info" src/other.ts 0 10 0 0
cat "$d/second.info" >> "$d/coverage/lcov.info"
status=0
out=$(cd "$d" && CI=true GITHUB_BASE_REF=main node scripts/coverage-diff.mjs 2>&1) || status=$?
expect pr_ci_pass 0 'lines 100.0% (6/6)' 'base origin/main' 'ok'

# Also test synthetic GitHub PR merge commit (merge origin/main into pr-branch)
git_in "$d" merge -q --no-edit origin/main
status=0
out=$(cd "$d" && CI=true GITHUB_BASE_REF=main node scripts/coverage-diff.mjs 2>&1) || status=$?
expect pr_ci_merge_commit 0 'lines 100.0% (6/6)' 'base origin/main' 'ok'

# 9b. An inherited COVERAGE_DIFF_BASE cannot replace the PR base.
init_repo pr_env_base
git_in "$d" checkout -q -b pr-branch
write_lines "$d/src/pr.ts" 6
git_in "$d" add src/pr.ts
git_in "$d" commit -q -m "pr work"
git_in "$d" update-ref refs/remotes/origin/main main
write_lcov "$d/coverage/lcov.info" src/pr.ts 0 6 0 0
status=0
out=$(cd "$d" && CI=true GITHUB_EVENT_NAME=pull_request GITHUB_BASE_REF=main COVERAGE_DIFF_BASE=HEAD node scripts/coverage-diff.mjs 2>&1) || status=$?
expect pr_ignores_env_base 0 'BELOW the floor (reported, not enforced)' 'lines 0.0% (0/6)' 'base origin/main'
status=0
out=$(cd "$d" && CI=true GITHUB_EVENT_NAME=pull_request COVERAGE_DIFF_BASE=HEAD node scripts/coverage-diff.mjs 2>&1) || status=$?
expect pr_event_ignores_env_base 1 'pull_request is missing GITHUB_BASE_REF'

# 10. PR CI with missing base ref (shallow clone) fails loudly naming fetch-depth: 0.
init_repo pr_shallow
write_lcov "$d/coverage/lcov.info" "src/legacy.ts" 1 1 0 0
status=0
out=$(cd "$d" && CI=true GITHUB_BASE_REF=nonexistent-base node scripts/coverage-diff.mjs 2>&1) || status=$?
expect pr_shallow_fails 1 'fetch-depth: 0'

# 11. PR CI with unrelated history (no merge-base) fails loudly naming fetch-depth: 0.
init_repo pr_unrelated
git_in "$d" checkout -q --orphan other
git_in "$d" rm -rf -q .
printf 'x\n' > "$d/README.md"
git_in "$d" add README.md
git_in "$d" commit -q -m "orphan"
git_in "$d" update-ref refs/remotes/origin/orphan HEAD
git_in "$d" checkout -q main
write_lcov "$d/coverage/lcov.info" "src/legacy.ts" 1 1 0 0
status=0
out=$(cd "$d" && CI=true GITHUB_BASE_REF=orphan node scripts/coverage-diff.mjs 2>&1) || status=$?
expect pr_no_merge_base 1 'fetch-depth: 0'

# 12. Non-PR CI (push to main / schedule): skips with valid lcov, fails with missing lcov.
init_repo non_pr_ci
write_lcov "$d/coverage/lcov.info" "src/legacy.ts" 1 1 0 0
status=0
out=$(cd "$d" && CI=true node scripts/coverage-diff.mjs 2>&1) || status=$?
expect non_pr_ci_skips 0 'skipped (no PR base ref in CI)'
rm -f "$d/coverage/lcov.info"
status=0
out=$(cd "$d" && CI=true node scripts/coverage-diff.mjs 2>&1) || status=$?
expect non_pr_ci_missing_lcov 1 'coverage/lcov.info not found'

# 13. Pure git rename of an untested legacy file causes 0 added lines (no false positive).
init_repo pure_rename
write_lines "$d/src/big-legacy.ts" 20
git_in "$d" add src/big-legacy.ts
git_in "$d" commit -q -m "legacy"
git_in "$d" mv src/big-legacy.ts src/big-renamed.ts
write_lcov "$d/coverage/lcov.info" "src/big-renamed.ts" 0 20 0 0
run_gate
expect pure_rename 0 '0 executable changed lines (< 5, base HEAD), skipped'

# 14. Path with spaces + user diff.noprefix=true + diff.mnemonicPrefix=true.
init_repo spaces_and_git_config
git_in "$d" config diff.noprefix true
git_in "$d" config diff.mnemonicPrefix true
write_lines "$d/src/my file.ts" 6
git_in "$d" add "src/my file.ts"
git_in "$d" commit -q -m "add spaced"
write_lines "$d/src/my file.ts" 12
write_lcov "$d/coverage/lcov.info" "src/my file.ts" 6 12 0 0
run_gate
expect spaces_and_git_config 0 'BELOW the floor (reported, not enforced)' 'lines 0.0% (0/6)' 'src/my file.ts:' 'FAIL'

# 15. Diff body containing literal +++ b/ and @@ headers does not corrupt parsing.
init_repo diff_literal_markers
cat > "$d/src/fixture.ts" <<'EOF'
/* simulated patch content
++ b/src/fake.ts
@@ -1,1 +1,10 @@
  "line 4",
  "line 5",
  "line 6",
*/
EOF
git_in "$d" add src/fixture.ts
write_lcov "$d/coverage/lcov.info" src/fixture.ts 6 6 0 0
write_lcov "$d/second.info" src/fake.ts 0 6 0 0
cat "$d/second.info" >> "$d/coverage/lcov.info"
run_gate
expect diff_literal_markers 0 'lines 100.0% (6/6)' 'ok'

# 16. Absolute SF paths + subdirectory cwd + merged duplicate SF blocks.
init_repo subdir_abs_merged
mkdir -p "$d/pkg/src" "$d/pkg/coverage"
write_lines "$d/pkg/src/mod.ts" 6
abs_mod=$(cd "$d/pkg/src" && pwd -P)/mod.ts
cat > "$d/pkg/coverage/lcov.info" <<EOF
TN:
SF:$abs_mod
DA:1,1
DA:2,1
DA:3,0
DA:4,0
DA:5,0
DA:6,0
BRDA:1,0,0,1
BRDA:1,0,1,-
end_of_record
SF:src/mod.ts
DA:3,1
DA:4,1
DA:5,1
DA:6,1
BRDA:1,0,1,2
end_of_record
EOF
status=0
out=$(cd "$d/pkg" && node "$d/scripts/coverage-diff.mjs" 2>&1) || status=$?
expect subdir_abs_merged 0 'lines 100.0% (6/6), branches 100.0% (2/2)' 'ok'

# A second package using its own report is outside the missing-file guard.
write_lines "$d/src/sibling.ts" 5
git_in "$d" add pkg/src/mod.ts src/sibling.ts
status=0
out=$(cd "$d/pkg" && node "$d/scripts/coverage-diff.mjs" 2>&1) || status=$?
expect staged_subdir 0 'lines 100.0% (6/6)' 'ok'

# 17. Malformed / missing / empty lcov fails closed.
init_repo bad_lcov
rm -f "$d/coverage/lcov.info"
run_gate
expect lcov_missing 1 'coverage/lcov.info not found'
: > "$d/coverage/lcov.info"
run_gate
expect lcov_empty 1 'has no executable line records'
printf 'TN:\nSF:src/legacy.ts\nend_of_record\n' > "$d/coverage/lcov.info"
run_gate
expect lcov_no_da 1 'has no executable line records'
printf 'DA:1,1\n' > "$d/coverage/lcov.info"
run_gate
expect lcov_da_outside 1 'DA record outside SF block'
printf 'SF:src/legacy.ts\nDA:0,1\nend_of_record\n' > "$d/coverage/lcov.info"
run_gate
expect lcov_bad_da 1 'malformed DA record'
printf 'SF:src/legacy.ts\nDA:1,1\nBRDA:1,0,0,oops\nend_of_record\n' > "$d/coverage/lcov.info"
run_gate
expect lcov_bad_brda 1 'malformed BRDA record'
# A block that declares lines or branches must list them; LF:0 is fine.
printf 'SF:src/legacy.ts\nDA:1,1\nend_of_record\nSF:src/add.ts\nLF:5\nLH:0\nend_of_record\n' > "$d/coverage/lcov.info"
run_gate
expect lcov_lf_without_da 1 'src/add.ts declares LF:5 but lists 0 DA records'
printf 'SF:src/legacy.ts\nDA:1,1\nBRF:2\nBRH:0\nend_of_record\n' > "$d/coverage/lcov.info"
run_gate
expect lcov_brf_without_brda 1 'src/legacy.ts declares BRF:2 but lists 0 BRDA records'
# A partly stripped block fails too; listing more than declared does not.
printf 'SF:src/legacy.ts\nDA:1,1\nLF:3\nLH:1\nend_of_record\n' > "$d/coverage/lcov.info"
run_gate
expect lcov_da_partial 1 'src/legacy.ts declares LF:3 but lists 1 DA records'
printf 'SF:src/legacy.ts\nDA:1,1\nLF:1\nLH:1\nBRDA:1,0,0,1\nBRF:2\nBRH:1\nend_of_record\n' > "$d/coverage/lcov.info"
run_gate
expect lcov_brda_partial 1 'src/legacy.ts declares BRF:2 but lists 1 BRDA records'
printf 'SF:src/legacy.ts\nDA:1,1\nDA:1,1\nLF:1\nLH:1\nend_of_record\n' > "$d/coverage/lcov.info"
run_gate
expect lcov_listed_more_ok 0 'skipped'
printf 'SF:src/legacy.ts\nDA:1,1\nLF:1\nLH:1\nend_of_record\nSF:src/types.ts\nLF:0\nLH:0\nend_of_record\n' > "$d/coverage/lcov.info"
run_gate
expect lcov_zero_lf_ok 0 'skipped'

# 18. Bad CLI flags and invalid numbers fail closed.
init_repo bad_args
write_lcov "$d/coverage/lcov.info" "src/legacy.ts" 1 1 0 0
run_gate --bogus 1
expect bad_flag 1 'unknown argument'
run_gate --min
expect missing_value 1 '--min requires a value'
run_gate --head HEAD
expect head_without_base 1 '--head requires --base'
for m in -1 101 NaN Infinity; do
  run_gate --min "$m"
  expect "bad_min_$m" 1 'is not a number from 0 to 100'
done
for n in -1 1.5 abc; do
  run_gate --min-changed "$n"
  expect "bad_min_changed_$n" 1 'must be a non-negative integer'
done
run_gate --base no-such-ref
expect bad_base_ref 1 'base ref "no-such-ref" not found'

# 19. Non-git directory: skips locally, fails in CI or with --base.
d=$work/not_git
mkdir -p "$d/scripts" "$d/coverage"
cp "$GATE" "$d/scripts/coverage-diff.mjs"
write_lcov "$d/coverage/lcov.info" "src/a.ts" 1 1 0 0
run_gate
expect non_git_local 0 'skipped (not a git repository)'
status=0
out=$(cd "$d" && CI=true node scripts/coverage-diff.mjs 2>&1) || status=$?
expect non_git_ci 1 'not a git repository'
run_gate --base main
expect non_git_base 1 'not a git repository'
# Any other Git error fails instead of skipping.
init_repo broken_git_config
write_lcov "$d/coverage/lcov.info" src/legacy.ts 1 1 0 0
printf '[broken\n' > "$d/bad.gitconfig"
status=0
out=$(cd "$d" && GIT_CONFIG_GLOBAL="$d/bad.gitconfig" node scripts/coverage-diff.mjs 2>&1) || status=$?
expect git_error_fails 1 'git rev-parse failed'
status=0
out=$(cd "$d" && GIT_DIR="$work/no-such-dir" node scripts/coverage-diff.mjs 2>&1) || status=$?
expect git_dir_broken_fails 1 'git rev-parse failed'

# 20. Explicit --base + --head ignores untracked working-tree files.
init_repo explicit_range
c1=$(git_in "$d" rev-parse HEAD)
write_lines "$d/src/r1.ts" 6
git_in "$d" add src/r1.ts
git_in "$d" commit -q -m "r1"
c2=$(git_in "$d" rev-parse HEAD)
write_lines "$d/src/untracked.ts" 6
write_lcov "$d/coverage/lcov.info" src/r1.ts 6 6 0 0
write_lcov "$d/second.info" src/untracked.ts 0 6 0 0
cat "$d/second.info" >> "$d/coverage/lcov.info"
run_gate --base "$c1" --head "$c2"
expect explicit_range_ignores_untracked 0 'lines 100.0% (6/6)' 'ok'

# A supplied base applies even on a CI provider without GITHUB_BASE_REF.
status=0
out=$(cd "$d" && CI=true COVERAGE_DIFF_BASE="$c1" node scripts/coverage-diff.mjs 2>&1) || status=$?
expect explicit_base_vs_worktree 0 'BELOW the floor (reported, not enforced)' 'lines 50.0% (6/12)' 'src/untracked.ts'
run_gate --base "$c1" --head bad-ref
expect missing_head 1 'head ref "bad-ref" not found'

# 21. Unborn HEAD (no commits yet) still measures working tree files.
d=$work/unborn
mkdir -p "$d/src" "$d/scripts" "$d/coverage"
cp "$GATE" "$d/scripts/coverage-diff.mjs"
git_in "$d" init -q -b main
write_lines "$d/src/first.ts" 6
write_lcov "$d/coverage/lcov.info" "src/first.ts" 3 6 0 0
run_gate
expect unborn_head 0 'BELOW the floor (reported, not enforced)' 'lines 50.0% (3/6)' 'unborn HEAD' 'FAIL'

# 22. Thresholds come only from flags: an inherited variable cannot lower them.
init_repo split_thresholds
write_lines "$d/src/s.ts" 10
write_lcov "$d/coverage/lcov.info" "src/s.ts" 9 10 7 10
run_gate --min 95
expect min_flag_fails 0 'BELOW the floor (reported, not enforced)' 'min 95%/95%' 'FAIL'
run_gate --min 95 --min-lines 90 --min-branches 70
expect split_flags_override 0 'min 90%/70%' 'ok'
status=0
out=$(cd "$d" && COVERAGE_DIFF_MIN=0 node scripts/coverage-diff.mjs 2>&1) || status=$?
expect env_min_ignored 0 'BELOW the floor (reported, not enforced)' 'min 80%/80%' 'FAIL'

# Even a single defensive branch matters once the line minimum applies.
init_repo few_branches
write_lines "$d/src/menu.ts" 5
write_lcov "$d/coverage/lcov.info" src/menu.ts 5 5 1 4
run_gate
expect few_branches 0 'BELOW the floor (reported, not enforced)' 'lines 100.0% (5/5)' '1/4' 'uncovered branches on lines: 2-4'
write_lcov "$d/coverage/lcov.info" src/menu.ts 5 5 1 2
run_gate
expect defensive_branch 0 'BELOW the floor (reported, not enforced)' 'branches 50.0% (1/2)' 'FAIL src/menu.ts:'
run_gate --min-branches 50
expect branch_override 0 'branches 50.0% (1/2)' 'ok'
write_lcov "$d/coverage/lcov.info" src/menu.ts 3 5 1 4
run_gate
expect few_branches_still_checks_lines 0 'BELOW the floor (reported, not enforced)' 'lines 60.0% (3/5)' 'FAIL'

# Passing totals must not hide a new file or an edit in an existing file.
init_repo masked
write_lines "$d/src/tested.ts" 20
write_lcov "$d/tested.info" src/tested.ts 20 20 8 8
write_lines "$d/src/new.ts" 5
write_lcov "$d/coverage/lcov.info" src/new.ts 0 5 0 0
cat "$d/tested.info" >> "$d/coverage/lcov.info"
run_gate
expect masked_new 0 'BELOW the floor (reported, not enforced)' 'overall PASS' '20/25' 'FAIL src/new.ts:' 'uncovered lines: 1-5' 'PASS src/tested.ts:'
run_gate --min-changed 6
expect custom_file_minimum 0 '20/25' 'ok'
rm "$d/src/new.ts"
write_lines "$d/src/legacy.ts" 5
git_in "$d" add src/legacy.ts src/tested.ts
git_in "$d" commit -q -m feature
write_lcov "$d/coverage/lcov.info" src/legacy.ts 3 5 0 0
cat "$d/tested.info" >> "$d/coverage/lcov.info"
run_gate --base HEAD^ --head HEAD
expect masked_edit 0 'BELOW the floor (reported, not enforced)' 'overall PASS' 'FAIL src/legacy.ts:' 'uncovered lines: 4-5'
run_gate --base HEAD^ --min-lines 60
expect file_line_override 0 '23/25' 'ok'
write_lcov "$d/coverage/lcov.info" src/legacy.ts 5 5 1 2
cat "$d/tested.info" >> "$d/coverage/lcov.info"
run_gate --base HEAD^
expect masked_branch 0 'BELOW the floor (reported, not enforced)' 'overall PASS' '9/10' 'FAIL src/legacy.ts:' 'uncovered branches on lines: 2'
run_gate --base HEAD^ --min-branches 50
expect file_branch_override 0 '9/10' 'ok'

# Most of this legacy file is untouched and uncovered. Only the five edits count.
init_repo legacy
write_lines "$d/src/legacy.ts" 100
git_in "$d" add src/legacy.ts
git_in "$d" commit -q -m legacy
sed '1,5s/export const/export let/' "$d/src/legacy.ts" > "$d/edited"
mv "$d/edited" "$d/src/legacy.ts"
write_lcov "$d/coverage/lcov.info" src/legacy.ts 5 100 5 100
run_gate
expect untouched_legacy 0 'lines 100.0% (5/5), branches 100.0% (5/5)' 'ok'

# Every measured source participates, including modules outside src/.
init_repo aggregate
mkdir -p "$d/lib/views"
write_lines "$d/lib/views/card.tsx" 3
write_lines "$d/src/menu.ts" 3
write_lcov "$d/coverage/lcov.info" lib/views/card.tsx 1 3 1 2
write_lcov "$d/other" src/menu.ts 3 3 2 3
cat "$d/other" >> "$d/coverage/lcov.info"
run_gate
expect aggregate 0 'BELOW the floor (reported, not enforced)' 'lines 66.7% (4/6)' 'branches 60.0% (3/5)' 'lib/views/card.tsx' 'src/menu.ts'
write_lcov "$d/coverage/lcov.info" lib/views/card.tsx 2 3 2 2
cat "$d/other" >> "$d/coverage/lcov.info"
run_gate
expect aggregate_pass 0 'lines 83.3% (5/6)' 'branches 80.0% (4/5)' 'ok'
write_lcov "$d/coverage/lcov.info" lib/views/card.tsx 3 3 1 2
write_lcov "$d/other" src/menu.ts 3 3 0 0
cat "$d/other" >> "$d/coverage/lcov.info"
run_gate
expect small_files_branch 0 'BELOW the floor (reported, not enforced)' 'overall FAIL' 'branches 50.0% (1/2)' 'aggregate only' 'uncovered branches on lines: 2'
write_lcov "$d/coverage/lcov.info" lib/views/card.tsx 1 3 0 0
cat "$d/other" >> "$d/coverage/lcov.info"
run_gate
expect small_files_lines 0 'BELOW the floor (reported, not enforced)' 'overall FAIL' 'lines 66.7% (4/6)' 'aggregate only'

# A valid report for other files cannot hide a missing source file.
init_repo absent
write_lcov "$d/coverage/lcov.info" src/legacy.ts 1 1 0 0
write_lines "$d/src/calendar.ts" 6
run_gate
expect missing_source 1 'src/calendar.ts' 'missing from'
git_in "$d" add src/calendar.ts
run_gate
expect missing_staged 1 'src/calendar.ts' 'missing from'
printf 'SF:src/calendar.ts\nLF:0\nend_of_record\n' >> "$d/coverage/lcov.info"
printf 'export type Name = string;\n' > "$d/src/calendar.ts"
touch "$d/src/types.d.ts" "$d/src/sample.test.ts" "$d/docs.md"
run_gate
expect type_only_and_non_source 0 '0 executable changed lines'

# A local branch of the same name is not the fetched PR base.
init_repo missing_remote
write_lcov "$d/coverage/lcov.info" src/legacy.ts 1 1 0 0
status=0
out=$(cd "$d" && CI=true GITHUB_BASE_REF=main node scripts/coverage-diff.mjs 2>&1) || status=$?
expect missing_remote 1 'origin/main' 'fetch-depth: 0'

init_repo config
git_in "$d" config color.ui always
git_in "$d" config diff.interHunkContext 8
write_lines "$d/src/other.ts" 10
git_in "$d" add src/other.ts
git_in "$d" commit -q -m "before"
sed 's/= 2;/= 20;/;s/= 9;/= 90;/' "$d/src/other.ts" > "$d/new"
mv "$d/new" "$d/src/other.ts"
write_lcov "$d/coverage/lcov.info" src/other.ts 8 10 0 0
run_gate --min-changed 1
expect isolated_hunks 0 'BELOW the floor (reported, not enforced)' 'lines 50.0% (1/2)' 'uncovered lines: 9'

init_repo quoted
write_lines "$d/src/a\"b.ts" 6
git_in "$d" add src
write_lcov "$d/coverage/lcov.info" 'src/a"b.ts' 1 6 0 0
run_gate
expect quoted_name 0 'BELOW the floor (reported, not enforced)' 'lines 16.7% (1/6)' 'FAIL'

init_repo truncated
printf 'SF:src/legacy.ts\nDA:1,1\n' > "$d/coverage/lcov.info"
run_gate
expect truncated_lcov 1 'end_of_record'

init_repo missing_pr_event_base
write_lcov "$d/coverage/lcov.info" src/legacy.ts 1 1 0 0
status=0
out=$(cd "$d" && CI=true GITHUB_EVENT_NAME=pull_request node scripts/coverage-diff.mjs 2>&1) || status=$?
expect missing_pr_event_base 1 'missing GITHUB_BASE_REF'

# A source marked -diff in .gitattributes still shows its changed lines.
init_repo binary_attribute
printf 'src/generated.ts -diff\n' > "$d/.gitattributes"
write_lines "$d/src/generated.ts" 1
git_in "$d" add .gitattributes src/generated.ts
git_in "$d" commit -q -m generated
write_lines "$d/src/generated.ts" 6
write_lcov "$d/coverage/lcov.info" src/generated.ts 1 6 0 0
run_gate
expect diff_attribute_counted 0 'BELOW the floor (reported, not enforced)' 'lines 0.0% (0/5)' 'uncovered lines: 2-6'

# Exercise the test script from the reference, including failure ordering.
# The Vitest double can fail with or without producing a fresh LCOV report.
init_repo wiring
script=$(sed -n '/^   "test": /p' "$here/../skills/better-code-typescript/references/adoption.md")
test_cmd=$(printf '{%s}\n' "$script" | jq -er .test)
cat > "$d/vitest" <<'EOF'
#!/bin/sh
[ "$*" = "run --coverage" ] || exit 8
if [ -f next.info ]; then cp next.info coverage/lcov.info; fi
exit "$VITEST_STATUS"
EOF
chmod +x "$d/vitest"
cat > "$d/scripts/coverage-critical.mjs" <<'EOF'
console.log("critical ran");
process.exit(Number(process.env.CRITICAL_STATUS));
EOF
run_test() {
  status=0
  out=$(cd "$d" && PATH="$d:$PATH" VITEST_STATUS=$1 CRITICAL_STATUS=$2 sh -c "$test_cmd" 2>&1) || status=$?
}
write_lines "$d/src/policy.ts" 5
write_lcov "$d/coverage/lcov.info" src/policy.ts 5 5 0 0
run_test 1 0
expect failed_vitest 1 'critical ran'
case $out in *coverage-diff:*) fail stale_report "$out";; *) pass stale_report;; esac
run_test 0 0
expect missing_fresh_report 1 'coverage/lcov.info not found' 'critical ran'
write_lcov "$d/next.info" src/policy.ts 0 5 0 0
run_test 0 0
expect diff_below_floor_passes_test 0 'BELOW the floor (reported, not enforced)' 'lines 0.0% (0/5)' 'critical ran'
write_lcov "$d/next.info" src/policy.ts 5 5 0 0
run_test 1 0
expect global_failure_preserved 1 'lines 100.0% (5/5)' 'ok' 'critical ran'
run_test 0 1
expect critical_failure_preserved 1 'lines 100.0% (5/5)' 'ok' 'critical ran'
run_test 0 0
expect all_green 0 'lines 100.0% (5/5)' 'ok' 'critical ran'

if [ "$failures" -gt 0 ]; then
  echo "$failures failed"
  exit 1
fi
echo "all passed"
