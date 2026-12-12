#!/bin/sh
# Fixture tests for the eval scripts (eval-collect, eval-clean, eval-deps, eval-report,
# eval-push's dry run and `make eval-gates EVAL_PUSH_DRY_RUN=1`, the TypeScript eval's
# npm seeder, eval-grade with each agent's trace format, the Go plain-prompt
# rules-target grader under eval-grade.py and Node, eval-agent with a fake binary per
# adapter). Each case builds its own fixture, runs one script, and prints PASS or FAIL.
# Exits 1 if any case failed. Nothing here calls an agent or GitHub, or pushes.
# Run from anywhere: sh scripts/test-eval-scripts.sh
set -eu

here=$(cd "$(dirname "$0")" && pwd)
COLLECT="$here/eval-collect.sh"
work=$(mktemp -d)
trap 'chmod -R u+rwx "$work" 2>/dev/null; rm -rf "$work"' EXIT
failures=0

pass() { echo "PASS $1"; }
fail() { echo "FAIL $1: $2"; failures=$((failures + 1)); }

# --- eval-collect ---

# make_kept DIR: a kept run directory as `claude plugin eval --keep-temp`
# leaves it, with the agent's workspace sealed (mode 000).
make_kept() {
  mkdir -p "$1/out" "$1/sealed/home/cwd/sub dir" "$1/sealed/home/cwd/.git"
  : > "$1/out/trace.jsonl"
  printf '# agents\n' > "$1/sealed/home/cwd/AGENTS.md"
  printf 'x\n' > "$1/sealed/home/cwd/sub dir/file with space.txt"
  printf 'ref: refs/heads/main\n' > "$1/sealed/home/cwd/.git/HEAD"
  chmod 000 "$1/sealed"
}

# make_result DIR: DIR/result.json with case a (one with-run, one baseline run)
# and case b (an errored with-run, then a good one).
make_result() {
  for k in a-with a-without b-with; do make_kept "$1/$k"; done
  jq -n --arg d "$1" '{partial: true, cases: [
    {name: "a", arms: {with: [{tracePath: ($d + "/a-with/out/trace.jsonl")}],
                       without: [{tracePath: ($d + "/a-without/out/trace.jsonl")}]}},
    {name: "b", arms: {with: [{tracePath: null},
                              {tracePath: ($d + "/b-with/out/trace.jsonl")}]}}]}' > "$1/result.json"
}

# collect NAME [OUT]: fixture + collect run; sets r, out, err, status.
collect() {
  r="$work/$1"
  mkdir -p "$r"
  make_result "$r"
  out=${2:-"$r/out"}
  status=0
  err=$(sh "$COLLECT" "$r/result.json" "$out" 2>&1 > /dev/null) || status=$?
}

collect collect_copies_with_arm_only
if [ "$status" -eq 0 ] && [ -f "$out/runs/a/1/AGENTS.md" ] \
  && [ "$(jq -c . "$out/runs/manifest.json")" = '[{"id":"a-1","path":"runs/a/1"},{"id":"b-2","path":"runs/b/2"}]' ] \
  && [ "$(find "$out/runs" -mindepth 2 -maxdepth 2 -type d | wc -l | tr -d ' ')" -eq 2 ]; then
  pass collect_copies_with_arm_only
else
  fail collect_copies_with_arm_only "status $status, err: $err"
fi

collect collect_unseals_sealed_dir
if [ "$status" -eq 0 ] && [ -f "$out/runs/b/2/AGENTS.md" ]; then
  pass collect_unseals_sealed_dir
else
  fail collect_unseals_sealed_dir "sealed workspace not copied: $err"
fi

collect collect_strips_git_dirs
if [ "$status" -eq 0 ] && [ -z "$(find "$out/runs" -name .git)" ]; then
  pass collect_strips_git_dirs
else
  fail collect_strips_git_dirs ".git left behind or collect failed: $err"
fi

collect collect_skips_run_without_workspace
if [ "$status" -eq 0 ] && echo "$err" | grep -q 'skipping b-1'; then
  pass collect_skips_run_without_workspace
else
  fail collect_skips_run_without_workspace "status $status, err: $err"
fi

collect collect_handles_spaces "$work/collect_handles_spaces/out dir"
if [ "$status" -eq 0 ] && [ -f "$out/runs/a/1/sub dir/file with space.txt" ]; then
  pass collect_handles_spaces
else
  fail collect_handles_spaces "status $status, err: $err"
fi

r="$work/collect_fails_when_nothing_collected"
mkdir -p "$r"
jq -n '{cases: [{name: "a", arms: {with: [{tracePath: null}]}}]}' > "$r/result.json"
if err=$(sh "$COLLECT" "$r/result.json" "$r/out" 2>&1 > /dev/null); then
  fail collect_fails_when_nothing_collected "exited 0"
elif echo "$err" | grep -q '^eval-collect: .*nothing'; then
  pass collect_fails_when_nothing_collected
else
  fail collect_fails_when_nothing_collected "stderr does not say nothing was collected: $err"
fi

r="$work/collect_refuses_existing_runs"
mkdir -p "$r/out/runs"
make_result "$r"
if err=$(sh "$COLLECT" "$r/result.json" "$r/out" 2>&1 > /dev/null); then
  fail collect_refuses_existing_runs "exited 0"
elif echo "$err" | grep -q '^eval-collect: .*already exists'; then
  pass collect_refuses_existing_runs
else
  fail collect_refuses_existing_runs "stderr does not say runs/ already exists: $err"
fi

# EVAL_COLLECT_ARMS="with without" also collects the baseline runs.
r="$work/collect_baseline_arm"
mkdir -p "$r"
make_result "$r"
status=0
err=$(EVAL_COLLECT_ARMS="with without" sh "$COLLECT" "$r/result.json" "$r/out" 2>&1 > /dev/null) || status=$?
if [ "$status" -eq 0 ] && [ -f "$r/out/runs/a/without-1/AGENTS.md" ] \
  && [ "$(jq -c '[.[].id]' "$r/out/runs/manifest.json")" = '["a-1","a-without-1","b-2"]' ]; then
  pass collect_baseline_arm
else
  fail collect_baseline_arm "status $status, err: $err"
fi
status=0
err=$(EVAL_COLLECT_ARMS="sans" sh "$COLLECT" "$r/result.json" "$work/collect_baseline_arm/out2" 2>&1 > /dev/null) || status=$?
if [ "$status" -ne 0 ] && echo "$err" | grep -q "unknown arm 'sans'"; then
  pass collect_refuses_unknown_arm
else
  fail collect_refuses_unknown_arm "status $status, err: $err"
fi

# A case folder with verify/verify.sh sends the folder along with its runs,
# once per case, and marks only its entries.
collect_verify() {
  r="$work/$1"
  mkdir -p "$r/cases/b/verify" "$r/cases/a"
  printf 'echo verify\n' > "$r/cases/b/verify/verify.sh"
  make_result "$r"
  out="$r/out"
  status=0
  err=$(sh "$COLLECT" "$r/result.json" "$out" "$2" 2>&1 > /dev/null) || status=$?
}
collect_verify collect_copies_verify_folder "$work/collect_copies_verify_folder/cases"
if [ "$status" -eq 0 ] && [ -f "$out/runs/b/verify/verify.sh" ] && [ ! -e "$out/runs/a/verify" ] \
  && [ "$(jq -c . "$out/runs/manifest.json")" = '[{"id":"a-1","path":"runs/a/1"},{"id":"b-2","path":"runs/b/2","verify":"runs/b/verify"}]' ]; then
  pass collect_copies_verify_folder
else
  fail collect_copies_verify_folder "status $status, err: $err"
fi
collect_verify collect_refuses_missing_cases_dir "$work/nowhere"
if [ "$status" -ne 0 ] && echo "$err" | grep -q '^eval-collect: no such directory'; then
  pass collect_refuses_missing_cases_dir
else
  fail collect_refuses_missing_cases_dir "status $status, err: $err"
fi

r="$work/collect_skips_symlinked_workspace"
mkdir -p "$r/outside" "$r/k/out" "$r/k/sealed/home"
printf 'host secret\n' > "$r/outside/key"
: > "$r/k/out/trace.jsonl"
ln -s "$r/outside" "$r/k/sealed/home/cwd"
jq -n --arg d "$r" '{cases: [{name: "a", arms: {with: [{tracePath: ($d + "/k/out/trace.jsonl")}]}}]}' > "$r/result.json"
status=0
err=$(sh "$COLLECT" "$r/result.json" "$r/out" 2>&1 > /dev/null) || status=$?
if [ ! -e "$r/out/runs/a/1/key" ] && echo "$err" | grep -q 'skipping a-1: .*symlink'; then
  pass collect_skips_symlinked_workspace
else
  fail collect_skips_symlinked_workspace "status $status, copied: $(ls "$r/out/runs/a/1" 2>/dev/null), err: $err"
fi

# --- eval-clean ---

CLEAN="$here/eval-clean.sh"

# Caches, temp folders and installed dependencies in both arms go; the rest of
# each workspace, traces and config stay.
r="$work/clean_deletes_caches"
mkdir -p "$r"
make_result "$r"
for k in a-with a-without b-with; do
  chmod 700 "$r/$k/sealed"
  h="$r/$k/sealed/home"
  mkdir -p "$h/Library/Caches/go-build" "$h/go/pkg/mod/x@v1" "$h/.npm" "$h/.cache/uv" "$h/.local/lib/npm" "$h/.local/bin" "$r/$k/config"
  : > "$h/Library/Caches/go-build/obj"
  : > "$h/go/pkg/mod/x@v1/x.go"
  chmod -R a-w "$h/go/pkg/mod"
  mkdir -p "$r/$k/sealed/tmp/x" "$h/cwd/node_modules/eslint" "$h/cwd/.venv/bin" "$h/cwd/sub dir/__pycache__"
  : > "$h/cwd/node_modules/eslint/index.js"
  chmod -R a-w "$h/cwd/.venv"
  : > "$r/$k/config/settings.json"
  chmod 000 "$r/$k/sealed"
done
status=0
msg=$(sh "$CLEAN" "$r/result.json" 2>&1) || status=$?
left=$(cd "$r" && find . \( -path '*/home/*' \( -name Caches -o -name go -o -name .npm -o -name .cache -o -name lib \
  -o -name node_modules -o -name .venv -o -name __pycache__ \) \) -o -path '*/sealed/tmp' | sort | tr '\n' ' ')
if [ "$status" -eq 0 ] && [ -z "$left" ] \
  && [ -f "$r/a-with/sealed/home/cwd/AGENTS.md" ] && [ -f "$r/a-without/out/trace.jsonl" ] \
  && [ -f "$r/b-with/sealed/home/cwd/sub dir/file with space.txt" ] \
  && [ -d "$r/b-with/sealed/home/.local/bin" ] && [ -f "$r/b-with/config/settings.json" ] \
  && echo "$msg" | grep -q '3 kept runs'; then
  pass clean_deletes_caches
else
  fail clean_deletes_caches "status $status, left: $left, msg: $msg"
fi

# A cache path or dependency folder the agent replaced with a symlink is
# skipped, and the host folder it points at is untouched.
r="$work/clean_skips_symlinks"
mkdir -p "$r/outside/Caches" "$r/outside/node_modules" "$r/k/out" "$r/k/sealed/home/cwd"
: > "$r/outside/Caches/keep"
: > "$r/outside/node_modules/keep"
: > "$r/k/out/trace.jsonl"
ln -s "$r/outside" "$r/k/sealed/home/Library"
ln -s "$r/outside" "$r/k/sealed/home/cwd/sub"
ln -s "$r/outside/node_modules" "$r/k/sealed/home/cwd/node_modules"
jq -n --arg d "$r" '{cases: [{name: "a", arms: {with: [{tracePath: ($d + "/k/out/trace.jsonl")}]}}]}' > "$r/result.json"
status=0
err=$(sh "$CLEAN" "$r/result.json" 2>&1 > /dev/null) || status=$?
if [ "$status" -eq 0 ] && [ -f "$r/outside/Caches/keep" ] && [ -f "$r/outside/node_modules/keep" ] && echo "$err" | grep -q 'skipping .*Library/Caches: a symlink'; then
  pass clean_skips_symlinks
else
  fail clean_skips_symlinks "status $status, err: $err"
fi

# A tracePath outside a kept eval directory (no out/ and sealed/ beside it)
# is skipped, whatever caches sit near it.
r="$work/clean_skips_non_eval_paths"
mkdir -p "$r/proj/out" "$r/proj/sealed/tmp" "$r/proj/node_modules"
: > "$r/proj/out/trace.jsonl"
rmdir "$r/proj/sealed/tmp" "$r/proj/sealed"
mkdir -p "$r/proj/sealed-not"
jq -n --arg d "$r" '{cases: [{name: "a", arms: {with: [{tracePath: ($d + "/proj/out/trace.jsonl")},
  {tracePath: ($d + "/proj/node_modules")}, {tracePath: "/nonexistent/x"}]}}]}' > "$r/result.json"
status=0
err=$(sh "$CLEAN" "$r/result.json" 2>&1 > /dev/null) || status=$?
if [ "$status" -eq 0 ] && [ -d "$r/proj/node_modules" ] && [ "$(echo "$err" | grep -c 'not in a kept eval directory')" -eq 3 ]; then
  pass clean_skips_non_eval_paths
else
  fail clean_skips_non_eval_paths "status $status, err: $err"
fi

# --- eval-deps ---

DEPS="$here/eval-deps.sh"
mkdir -p "$work/bin"
cat > "$work/bin/go" <<'GO'
#!/bin/sh
# Fake go: records where and how it was called; FAKE_GO_WRITES makes it edit go.sum.
echo "$(pwd -P) $*" >> "$LOG"
if [ -n "${FAKE_GO_WRITES:-}" ]; then echo "fake 1" >> go.sum; fi
exit 0
GO
chmod +x "$work/bin/go"

# deps_project NAME: a git repo with a root module and tools/a, tools/b.
deps_project() {
  d="$work/$1/proj"
  mkdir -p "$d/tools/a" "$d/tools/b"
  printf 'module example.com/p\n' > "$d/go.mod"
  printf 'module example.com/p/tools/a\n\ntool example.com/a\n' > "$d/tools/a/go.mod"
  printf 'module example.com/p/tools/b\n\ntool example.com/b\n' > "$d/tools/b/go.mod"
  printf 'lint:\n\tgo tool -modfile=tools/a/go.mod a\n' > "$d/Makefile"
  git -C "$d" init -q
  git -C "$d" add -A
  git -C "$d" -c user.name=t -c user.email=t@invalid commit -qm fixture
  echo "$d"
}

# run_deps DIR [ARG...]: runs eval-deps.sh ARG... in DIR with the fake go;
# sets status, stdout, err.
run_deps() {
  rd=$1
  shift
  LOG="$work/$(basename "$(dirname "$rd")").log"
  : > "$LOG"
  status=0
  stdout=$(cd "$rd" && PATH="$work/bin:$PATH" LOG="$LOG" sh "$DEPS" "$@" 2> "$LOG.err") || status=$?
  err=$(cat "$LOG.err")
}

p=$(deps_project deps_runs_bootstrap_script)
mkdir -p "$p/scripts"
printf 'mkdir -p tools/lint\nprintf "module example.com/p/tools/lint\\ntool example.com/lint\\n" > tools/lint/go.mod\n' > "$p/scripts/bootstrap-tools.sh"
printf 'lint:\n\tgo tool -modfile=tools/lint/go.mod golangci-lint run\n' > "$p/Makefile"
git -C "$p" add -A && git -C "$p" -c user.name=t -c user.email=t@invalid commit -qm bootstrap
run_deps "$p"
if [ "$status" -eq 0 ] && [ -f "$p/tools/lint/go.mod" ]; then
  pass deps_runs_bootstrap_script
else
  fail deps_runs_bootstrap_script "status $status, err: $err"
fi

p=$(deps_project deps_runs_script_that_pins_tools)
mkdir -p "$p/scripts"
printf '# go get -tool example.com/lint\nprintf "tool example.com/lint\\n" >> tools/a/go.mod\ntouch ran-pin\n' > "$p/scripts/pin-tools.sh"
printf 'echo hi\n' > "$p/scripts/other.sh"
git -C "$p" add -A && git -C "$p" -c user.name=t -c user.email=t@invalid commit -qm pin
run_deps "$p"
if [ "$status" -eq 0 ] && [ -f "$p/ran-pin" ] && echo "$stdout" | grep -q 'running scripts/pin-tools.sh$'; then
  pass deps_runs_script_that_pins_tools
else
  fail deps_runs_script_that_pins_tools "status $status, out: $stdout err: $err"
fi

p=$(deps_project deps_runs_makefile_tools_target)
printf 'module example.com/p/tools/a\n' > "$p/tools/a/go.mod"
printf 'GITLEAKS := go tool -modfile=tools/a/go.mod a\n.PHONY: tools\nlint:\n\t$(GITLEAKS) run\ntools:\n\tcd tools/a && go get -tool example.com/a@latest\n\tprintf "tool example.com/a\\n" >> tools/a/go.mod\n' > "$p/Makefile"
git -C "$p" add -A && git -C "$p" -c user.name=t -c user.email=t@invalid commit -qm target
run_deps "$p"
if [ "$status" -eq 0 ] && echo "$stdout" | grep -q 'running make tools$' && grep -q 'tools/a get -tool example.com/a@latest$' "$LOG"; then
  pass deps_runs_makefile_tools_target
else
  fail deps_runs_makefile_tools_target "status $status, out: $stdout err: $err"
fi

p=$(deps_project deps_fails_on_two_makefile_tool_targets)
printf 'tools:\n\tgo get -tool example.com/a\ndeps:\n\tgo get -tool example.com/b\n' > "$p/Makefile"
git -C "$p" add -A && git -C "$p" -c user.name=t -c user.email=t@invalid commit -qm targets
run_deps "$p"
if [ "$status" -ne 0 ] && echo "$err" | grep -q '^eval-deps: more than one Makefile target.*deps tools'; then
  pass deps_fails_on_two_makefile_tool_targets
else
  fail deps_fails_on_two_makefile_tool_targets "status $status, err: $err"
fi

p=$(deps_project deps_bootstrap_script_wins_over_target)
mkdir -p "$p/scripts"
printf 'touch ran-script\n' > "$p/scripts/bootstrap.sh"
printf 'lint:\n\tgo tool -modfile=tools/a/go.mod a\ntools:\n\ttouch ran-target; go get -tool example.com/a\n' > "$p/Makefile"
git -C "$p" add -A && git -C "$p" -c user.name=t -c user.email=t@invalid commit -qm both
run_deps "$p"
if [ "$status" -eq 0 ] && [ -f "$p/ran-script" ] && [ ! -f "$p/ran-target" ]; then
  pass deps_bootstrap_script_wins_over_target
else
  fail deps_bootstrap_script_wins_over_target "status $status, err: $err"
fi

p=$(deps_project deps_fails_on_tool_module_without_tool)
printf 'module example.com/p/tools/a\n' > "$p/tools/a/go.mod"
git -C "$p" add -A && git -C "$p" -c user.name=t -c user.email=t@invalid commit -qm bare
run_deps "$p"
if [ "$status" -ne 0 ] && echo "$err" | grep -q '^eval-deps: .*tools/a/go.mod.*no tool directive'; then
  pass deps_fails_on_tool_module_without_tool
else
  fail deps_fails_on_tool_module_without_tool "status $status, err: $err"
fi

p=$(deps_project deps_toolchain_line_is_not_a_tool)
printf 'module example.com/p/tools/a\n\ntoolchain go1.27.3\n' > "$p/tools/a/go.mod"
git -C "$p" add -A && git -C "$p" -c user.name=t -c user.email=t@invalid commit -qm toolchain
run_deps "$p"
if [ "$status" -ne 0 ] && echo "$err" | grep -q '^eval-deps: .*tools/a/go.mod.*no tool directive'; then
  pass deps_toolchain_line_is_not_a_tool
else
  fail deps_toolchain_line_is_not_a_tool "status $status, err: $err"
fi

p=$(deps_project deps_accepts_tool_block)
printf 'module example.com/p/tools/a\n\ntoolchain go1.27.3\n\ntool (\n\texample.com/a\n)\n' > "$p/tools/a/go.mod"
git -C "$p" add -A && git -C "$p" -c user.name=t -c user.email=t@invalid commit -qm block
run_deps "$p"
if [ "$status" -eq 0 ]; then
  pass deps_accepts_tool_block
else
  fail deps_accepts_tool_block "status $status, err: $err"
fi

p=$(deps_project deps_tidies_root_and_tool_modules)
run_deps "$p"
P=$(cd "$p" && pwd -P)
want=$(printf '%s mod tidy\n%s/tools/a mod tidy\n%s/tools/b mod tidy' "$P" "$P" "$P")
if [ "$status" -eq 0 ] && [ "$(cat "$LOG")" = "$want" ]; then
  pass deps_tidies_root_and_tool_modules
else
  fail deps_tidies_root_and_tool_modules "status $status, go calls: $(cat "$LOG") err: $err"
fi

p=$(deps_project deps_fails_on_missing_tool_module)
printf 'secrets:\n\tgo tool -modfile=tools/gitleaks/go.mod gitleaks git\n' > "$p/Makefile"
run_deps "$p"
if [ "$status" -ne 0 ] && echo "$err" | grep -q '^eval-deps: .*tools/gitleaks/go.mod'; then
  pass deps_fails_on_missing_tool_module
else
  fail deps_fails_on_missing_tool_module "status $status, err: $err"
fi

p=$(deps_project deps_fails_on_two_bootstrap_scripts)
mkdir -p "$p/scripts"
: > "$p/scripts/bootstrap-a.sh"
: > "$p/scripts/bootstrap-b.sh"
run_deps "$p"
if [ "$status" -ne 0 ] && echo "$err" | grep -q '^eval-deps: .*bootstrap'; then
  pass deps_fails_on_two_bootstrap_scripts
else
  fail deps_fails_on_two_bootstrap_scripts "status $status, err: $err"
fi

p=$(deps_project deps_reports_changed)
GITHUB_OUTPUT="$work/deps_reports_changed/gh-output"
export GITHUB_OUTPUT
FAKE_GO_WRITES=1
export FAKE_GO_WRITES
run_deps "$p"
unset GITHUB_OUTPUT FAKE_GO_WRITES
if [ "$status" -eq 0 ] && echo "$stdout" | grep -qx 'changed=true' \
  && grep -qx 'changed=true' "$work/deps_reports_changed/gh-output"; then
  pass deps_reports_changed
else
  fail deps_reports_changed "status $status, stdout: $stdout err: $err"
fi

p=$(deps_project deps_reports_unchanged)
run_deps "$p"
if [ "$status" -eq 0 ] && echo "$stdout" | grep -qx 'changed=false'; then
  pass deps_reports_unchanged
else
  fail deps_reports_unchanged "status $status, stdout: $stdout err: $err"
fi

# Python projects: a fake uv. `uv lock --check` exits FAKE_UV_CHECK (default 1,
# a stale or missing lock); `uv lock` writes uv.lock.
cat > "$work/bin/uv" <<'UV'
#!/bin/sh
echo "$(pwd -P) $*" >> "$LOG"
if [ "$*" = "lock --check" ]; then exit "${FAKE_UV_CHECK:-1}"; fi
if [ "$*" = "lock" ]; then echo "version = 1" > uv.lock; fi
exit 0
UV
chmod +x "$work/bin/uv"

# py_project NAME [LOCK]: a git repo with a pyproject.toml, and a uv.lock when LOCK is set.
py_project() {
  d="$work/$1/proj"
  mkdir -p "$d"
  printf '[project]\nname = "p"\nversion = "0"\n' > "$d/pyproject.toml"
  [ -z "${2:-}" ] || printf 'version = 1\n' > "$d/uv.lock"
  git -C "$d" init -q
  git -C "$d" add -A
  git -C "$d" -c user.name=t -c user.email=t@invalid commit -qm fixture
  echo "$d"
}

p=$(py_project deps_locks_python_project)
run_deps "$p"
P=$(cd "$p" && pwd -P)
if [ "$status" -eq 0 ] && [ "$(cat "$LOG")" = "$P lock" ] && [ -f "$p/uv.lock" ] \
  && echo "$stdout" | grep -qx 'changed=true'; then
  pass deps_locks_python_project
else
  fail deps_locks_python_project "status $status, uv calls: $(cat "$LOG") stdout: $stdout err: $err"
fi

p=$(py_project deps_keeps_current_python_lock lock)
FAKE_UV_CHECK=0
export FAKE_UV_CHECK
run_deps "$p"
unset FAKE_UV_CHECK
P=$(cd "$p" && pwd -P)
if [ "$status" -eq 0 ] && [ "$(cat "$LOG")" = "$P lock --check" ] \
  && echo "$stdout" | grep -qx 'changed=false'; then
  pass deps_keeps_current_python_lock
else
  fail deps_keeps_current_python_lock "status $status, uv calls: $(cat "$LOG") stdout: $stdout err: $err"
fi

p=$(py_project deps_relocks_stale_python_lock lock)
printf 'version = 0\n' > "$p/uv.lock"
git -C "$p" add -A && git -C "$p" -c user.name=t -c user.email=t@invalid commit -qm stale
run_deps "$p"
P=$(cd "$p" && pwd -P)
want=$(printf '%s lock --check\n%s lock' "$P" "$P")
if [ "$status" -eq 0 ] && [ "$(cat "$LOG")" = "$want" ] && echo "$stdout" | grep -qx 'changed=true'; then
  pass deps_relocks_stale_python_lock
else
  fail deps_relocks_stale_python_lock "status $status, uv calls: $(cat "$LOG") stdout: $stdout err: $err"
fi

p=$(py_project deps_formats_ruff_project lock)
printf '[dependency-groups]\ndev = ["ruff>=0.17"]\n' >> "$p/pyproject.toml"
printf '\n[[package]]\nname = "ruff"\nversion = "0.17.7"\n' >> "$p/uv.lock"
git -C "$p" add -A && git -C "$p" -c user.name=t -c user.email=t@invalid commit -qm ruff
FAKE_UV_CHECK=0
export FAKE_UV_CHECK
run_deps "$p"
unset FAKE_UV_CHECK
P=$(cd "$p" && pwd -P)
want=$(printf '%s lock --check\n%s tool run ruff==0.17.7 format .' "$P" "$P")
if [ "$status" -eq 0 ] && [ "$(cat "$LOG")" = "$want" ]; then
  pass deps_formats_ruff_project
else
  fail deps_formats_ruff_project "status $status, uv calls: $(cat "$LOG") stdout: $stdout err: $err"
fi

# --adoption (real-repo verify.sh): the same ruff project, but the adopted
# source is never formatted: no `uv tool run ruff`, nothing changed.
p=$(py_project deps_adoption_keeps_source lock)
printf '[dependency-groups]\ndev = ["ruff>=0.17"]\n' >> "$p/pyproject.toml"
printf '\n[[package]]\nname = "ruff"\nversion = "0.17.7"\n' >> "$p/uv.lock"
printf 'x=1\n' > "$p/unformatted.py"
git -C "$p" add -A && git -C "$p" -c user.name=t -c user.email=t@invalid commit -qm ruff
FAKE_UV_CHECK=0
export FAKE_UV_CHECK
run_deps "$p" --adoption
unset FAKE_UV_CHECK
P=$(cd "$p" && pwd -P)
if [ "$status" -eq 0 ] && [ "$(cat "$LOG")" = "$P lock --check" ] && [ "$(cat "$p/unformatted.py")" = "x=1" ] \
  && echo "$stdout" | grep -qx 'changed=false' && echo "$stdout" | grep -q 'adoption: source left as committed'; then
  pass deps_adoption_keeps_source
else
  fail deps_adoption_keeps_source "status $status, uv calls: $(cat "$LOG") stdout: $stdout err: $err"
fi

# --adoption still resolves a stale lock.
p=$(py_project deps_adoption_still_locks)
printf '[dependency-groups]\ndev = ["ruff>=0.17"]\n' >> "$p/pyproject.toml"
git -C "$p" add -A && git -C "$p" -c user.name=t -c user.email=t@invalid commit -qm ruff
run_deps "$p" --adoption
P=$(cd "$p" && pwd -P)
if [ "$status" -eq 0 ] && [ "$(cat "$LOG")" = "$P lock" ] && [ -f "$p/uv.lock" ] \
  && echo "$stdout" | grep -qx 'changed=true'; then
  pass deps_adoption_still_locks
else
  fail deps_adoption_still_locks "status $status, uv calls: $(cat "$LOG") stdout: $stdout err: $err"
fi

p=$(py_project deps_refuses_unknown_option lock)
run_deps "$p" --format
if [ "$status" -ne 0 ] && [ ! -s "$LOG" ] && echo "$err" | grep -q 'usage: eval-deps.sh \[--adoption\]'; then
  pass deps_refuses_unknown_option
else
  fail deps_refuses_unknown_option "status $status, calls: $(cat "$LOG") err: $err"
fi

# TypeScript projects: a fake npm. `npm ls` exits FAKE_NPM_LS (default 1, a stale
# lock); FAKE_NPM_WRITES makes `npm install` write package-lock.json.
cat > "$work/bin/npm" <<'NPM'
#!/bin/sh
echo "$(pwd -P) $*" >> "$LOG"
case "$1" in ls) exit "${FAKE_NPM_LS:-1}" ;; esac
if [ -n "${FAKE_NPM_WRITES:-}" ]; then echo '{"lockfileVersion": 3, "relocked": true}' > package-lock.json; fi
exit 0
NPM
chmod +x "$work/bin/npm"

# ts_project NAME [LOCK]: a git repo with a package.json, and a package-lock.json when LOCK is set.
ts_project() {
  d="$work/$1/proj"
  mkdir -p "$d"
  printf '{"name": "p", "private": true}\n' > "$d/package.json"
  [ -z "${2:-}" ] || printf '{"lockfileVersion": 3}\n' > "$d/package-lock.json"
  git -C "$d" init -q
  git -C "$d" add -A
  git -C "$d" -c user.name=t -c user.email=t@invalid commit -qm fixture
  echo "$d"
}

p=$(ts_project deps_locks_npm_project)
FAKE_NPM_WRITES=1
export FAKE_NPM_WRITES
run_deps "$p"
unset FAKE_NPM_WRITES
P=$(cd "$p" && pwd -P)
if [ "$status" -eq 0 ] && [ "$(cat "$LOG")" = "$P install --package-lock-only --ignore-scripts --no-audit --no-fund" ] \
  && [ -f "$p/package-lock.json" ] && echo "$stdout" | grep -qx 'changed=true'; then
  pass deps_locks_npm_project
else
  fail deps_locks_npm_project "status $status, npm calls: $(cat "$LOG") stdout: $stdout err: $err"
fi

p=$(ts_project deps_keeps_current_npm_lock lock)
FAKE_NPM_LS=0
export FAKE_NPM_LS
FAKE_NPM_WRITES=1
export FAKE_NPM_WRITES
run_deps "$p"
unset FAKE_NPM_LS FAKE_NPM_WRITES
P=$(cd "$p" && pwd -P)
if [ "$status" -eq 0 ] && [ "$(cat "$LOG")" = "$P ls --package-lock-only --all" ] \
  && echo "$stdout" | grep -qx 'changed=false'; then
  pass deps_keeps_current_npm_lock
else
  fail deps_keeps_current_npm_lock "status $status, npm calls: $(cat "$LOG") stdout: $stdout err: $err"
fi

p=$(ts_project deps_relocks_stale_npm_lock lock)
FAKE_NPM_WRITES=1
export FAKE_NPM_WRITES
run_deps "$p"
unset FAKE_NPM_WRITES
P=$(cd "$p" && pwd -P)
want=$(printf '%s ls --package-lock-only --all\n%s install --package-lock-only --ignore-scripts --no-audit --no-fund' "$P" "$P")
if [ "$status" -eq 0 ] && [ "$(cat "$LOG")" = "$want" ] && echo "$stdout" | grep -qx 'changed=true'; then
  pass deps_relocks_stale_npm_lock
else
  fail deps_relocks_stale_npm_lock "status $status, npm calls: $(cat "$LOG") stdout: $stdout err: $err"
fi

# --- eval-report ---

REPORT="$here/eval-report.sh"

# job NAME CONCLUSION FILLED: one job object; FILLED=success marks the
# "CI filled in dependencies" step as run, anything else as skipped.
job() {
  jq -n --arg n "$1" --arg c "$2" --arg f "$3" '{name: $n, conclusion: $c,
    steps: [{name: "deps", conclusion: "success"},
            {name: "CI filled in dependencies", conclusion: $f},
            {name: "make check", conclusion: $c}]}'
}
# jobs FILE JOB...: a `gh run view --json jobs` document.
jobs() {
  f=$1
  shift
  printf '%s\n' "$@" | jq -s '{jobs: .}' > "$f"
}
# run_report NAME JOB...: sets status, stdout.
run_report() {
  f="$work/$1.json"
  shift
  jobs "$f" "$@"
  status=0
  stdout=$(sh "$REPORT" "$f" 2>&1) || status=$?
}

run_report report_all_pass "$(job list success skipped)" "$(job 'gates (a-1)' success success)" "$(job 'gates (b-1)' success skipped)"
if [ "$status" -eq 0 ] && echo "$stdout" | grep -q '^a-1 .*pass.*filled-in' \
  && echo "$stdout" | grep -q '^b-1 .*pass' && ! echo "$stdout" | grep -q '^b-1 .*filled-in' \
  && echo "$stdout" | grep -qx '2 passed, 0 failed'; then
  pass report_all_pass
else
  fail report_all_pass "status $status: $stdout"
fi

run_report report_one_fail_exits_1 "$(job list success skipped)" "$(job 'gates (a-1)' success skipped)" "$(job 'gates (b-1)' failure skipped)"
if [ "$status" -eq 1 ] && echo "$stdout" | grep -q '^b-1 .*FAIL' && echo "$stdout" | grep -qx '1 passed, 1 failed'; then
  pass report_one_fail_exits_1
else
  fail report_one_fail_exits_1 "status $status: $stdout"
fi

run_report report_fails_on_failed_list_job "$(job list failure skipped)" "$(job 'gates (a-1)' success skipped)"
if [ "$status" -eq 1 ] && echo "$stdout" | grep -q 'list'; then
  pass report_fails_on_failed_list_job
else
  fail report_fails_on_failed_list_job "status $status: $stdout"
fi

run_report report_no_gates_jobs_fails "$(job list success skipped)"
if [ "$status" -eq 1 ] && echo "$stdout" | grep -q '^eval-report: '; then
  pass report_no_gates_jobs_fails
else
  fail report_no_gates_jobs_fails "status $status: $stdout"
fi

# --- eval-push (dry run only: nothing is pushed) ---

r="$work/push_commit_contains_workflow"
mkdir -p "$r/runs/a/1"
printf 'module example.com/a\n' > "$r/runs/a/1/go.mod"
printf '[{"id":"a-1","path":"runs/a/1"}]\n' > "$r/runs/manifest.json"
status=0
stdout=$(EVAL_PUSH_DRY_RUN=1 sh "$here/eval-push.sh" "$r" 2>&1) || status=$?
repo=$(printf '%s\n' "$stdout" | tail -1)
if [ "$status" -eq 0 ] && [ -d "$repo/.git" ] \
  && [ "$(git -C "$repo" ls-files | sort | tr '\n' ' ')" = ".github/workflows/eval-gates.yml runs/a/1/go.mod runs/manifest.json scripts/eval-deps.sh scripts/probe-attribution.py scripts/rule-coverage.sh scripts/rule_names.py scripts/skipped-tests.go " ]; then
  pass push_commit_contains_workflow
else
  fail push_commit_contains_workflow "status $status: $stdout"
fi
[ -d "$repo" ] && case $repo in /*) rm -rf "$repo" ;; esac

# A project with hidden checks also sends the files its own .gitignore names,
# less installed dependencies and caches; other projects keep their ignores.
r="$work/push_verify_adds_ignored"
mkdir -p "$r/runs/v/1/tests/apps" "$r/runs/v/1/node_modules/x" "$r/runs/v/1/.venv" "$r/runs/v/1/tests/__pycache__" "$r/runs/g/1"
printf '.env\nnode_modules/\n.venv/\n__pycache__/\n' > "$r/runs/v/1/.gitignore"
printf 'FOO=env\n' > "$r/runs/v/1/tests/apps/.env"
printf 'x\n' > "$r/runs/v/1/node_modules/x/index.js"
printf 'x\n' > "$r/runs/v/1/.venv/pyvenv.cfg"
printf 'x\n' > "$r/runs/v/1/tests/__pycache__/a.pyc"
printf '.env\n' > "$r/runs/g/1/.gitignore"
printf 'SECRET=x\n' > "$r/runs/g/1/.env"
printf '[{"id":"v-1","path":"runs/v/1","verify":"runs/v/verify"},{"id":"g-1","path":"runs/g/1"}]\n' > "$r/runs/manifest.json"
status=0
stdout=$(EVAL_PUSH_DRY_RUN=1 sh "$here/eval-push.sh" "$r" 2>&1) || status=$?
repo=$(printf '%s\n' "$stdout" | tail -1)
files=$(git -C "$repo" ls-files runs | sort | tr '\n' ' ')
if [ "$status" -eq 0 ] && [ "$files" = "runs/g/1/.gitignore runs/manifest.json runs/v/1/.gitignore runs/v/1/tests/apps/.env " ]; then
  pass push_verify_adds_ignored
else
  fail push_verify_adds_ignored "status $status, files: $files, out: $stdout"
fi
[ -d "$repo" ] && case $repo in /*) rm -rf "$repo" ;; esac

# make eval-gates EVAL_PUSH_DRY_RUN=1: collect, stage and commit as a real run
# does, then stop before the push. Safe fixtures: three sealed synthetic
# workspaces, each in its own folder: a greenfield case, real-repo-hey and
# real-repo-grip, the last two with this checkout's hidden verify/ beside them.
# Nothing runs their code, and nothing leaves this machine. Every temporary
# directory the run makes (eval-gates' collect dir, eval-push's repository) is
# under $gtmp inside $work, so the suite's trap removes them; nothing here
# deletes a path read from the output.
r="$work/eval_gates_dry_run"
gtmp="$work/eval_gates_tmp"
mkdir -p "$r/cases/plain-prompt" "$r/cases/real-repo-hey" "$r/cases/real-repo-grip" "$gtmp"
cp -R "$here/../evals/better-code-go/real-repo-hey/verify" "$r/cases/real-repo-hey/"
cp -R "$here/../evals/better-code-python/real-repo-grip/verify" "$r/cases/real-repo-grip/"
make_kept "$r/plain"
make_kept "$r/hey"
make_kept "$r/grip"
jq -n --arg d "$r" '{cases: [
  {name: "plain-prompt", arms: {with: [{tracePath: ($d + "/plain/out/trace.jsonl")}]}},
  {name: "real-repo-hey", arms: {with: [{tracePath: ($d + "/hey/out/trace.jsonl")}]}},
  {name: "real-repo-grip", arms: {with: [{tracePath: ($d + "/grip/out/trace.jsonl")}]}}]}' > "$r/result.json"
status=0
stdout=$(TMPDIR="$gtmp" make -C "$here/.." --no-print-directory eval-gates RESULT="$r/result.json" EVAL_CASES="$r/cases" EVAL_PUSH_DRY_RUN=1 2>&1) || status=$?
# Trust the printed path only as one mktemp directory directly under $gtmp.
repo=$(printf '%s\n' "$stdout" | tail -1)
case $repo in
  "$gtmp"/tmp.*) case ${repo#"$gtmp"/} in */* | *..*) repo= ;; esac ;;
  *) repo= ;;
esac
if [ "$status" -eq 0 ] && [ -n "$repo" ] && [ -d "$repo/.git" ] && [ -z "$(git -C "$repo" remote)" ] \
  && [ "$(git -C "$repo" rev-list --count HEAD)" = 1 ] \
  && [ "$(jq -c '[.[] | [.id, .verify]]' "$repo/runs/manifest.json")" = '[["plain-prompt-1",null],["real-repo-hey-1","runs/real-repo-hey/verify"],["real-repo-grip-1","runs/real-repo-grip/verify"]]' ] \
  && git -C "$repo" ls-files --error-unmatch runs/real-repo-hey/verify/verify.sh runs/real-repo-grip/verify/verify.sh \
    runs/real-repo-grip/1/AGENTS.md scripts/eval-deps.sh scripts/probe-attribution.py > /dev/null 2>&1 \
  && git -C "$repo" show HEAD:runs/real-repo-hey/verify/verify.sh | grep -q 'attr facts vulndep' \
  && git -C "$repo" show HEAD:runs/real-repo-grip/verify/verify.sh | grep -q '^sh "$GITHUB_WORKSPACE/scripts/eval-deps.sh" --adoption '; then
  pass eval_gates_dry_run_stages_without_push
else
  fail eval_gates_dry_run_stages_without_push "status $status, repo '$repo': $stdout"
fi
# The staged copies behave as tested here: the facts line from the staged
# helper, and no formatting from the staged eval-deps.sh --adoption.
if [ -n "$repo" ] && [ -d "$repo/.git" ]; then
  printf 'Vulnerability #1: GO-2024-2687\n  Module: golang.org/x/net\n    Found in: golang.org/x/net@v0.22.0\nFIXTURE-RAW tail\n' > "$r/vulndep.check.log"
  got=$(python3 -I "$repo/scripts/probe-attribution.py" facts vulndep --log "$r/vulndep.check.log" --status 2 --target golang.org/x/net 2>&1) || true
  if [ "$got" = "facts vulndep: target=golang.org/x/net check-exit=2 target-advisories=GO-2024-2687(unknown) other-advisories=none scanner=not-evidenced called=- imported-uncalled=- required-uncalled=-" ]; then
    pass eval_gates_dry_run_staged_facts
  else
    fail eval_gates_dry_run_staged_facts "$got"
  fi
  p=$(py_project eval_gates_dry_run_adoption lock)
  printf '[dependency-groups]\ndev = ["ruff>=0.17"]\n' >> "$p/pyproject.toml"
  git -C "$p" add -A && git -C "$p" -c user.name=t -c user.email=t@invalid commit -qm ruff
  FAKE_UV_CHECK=0
  export FAKE_UV_CHECK
  DEPS_SAVED=$DEPS
  DEPS="$repo/scripts/eval-deps.sh"
  run_deps "$p" --adoption
  DEPS=$DEPS_SAVED
  unset FAKE_UV_CHECK
  if [ "$status" -eq 0 ] && ! grep -q 'tool run' "$LOG" && echo "$stdout" | grep -qx 'changed=false'; then
    pass eval_gates_dry_run_staged_adoption
  else
    fail eval_gates_dry_run_staged_adoption "status $status, uv calls: $(cat "$LOG") stdout: $stdout err: $err"
  fi
fi

# --- seed-npm-cache (shims and config only: no network) ---

# An offline `npm audit` reports 0 vulnerabilities without asking the registry,
# so the seeded npm must refuse it, directly and through `npm run audit`.
h="$work/seed_npm/home"
mkdir -p "$h/cwd"
printf '{"name":"x","version":"1.0.0","private":true,"scripts":{"audit":"npm audit --audit-level=high"}}\n' > "$h/cwd/package.json"
status=0
err=$(cd "$h/cwd" && SEED_NPM_SHIM_ONLY=1 sh "$here/../evals/better-code-typescript/seed-npm-cache.sh" 2>&1 > /dev/null) || status=$?
if [ "$status" -ne 0 ]; then
  fail seed_npm_shim_only "status $status: $err"
else
  pass seed_npm_shim_only
  for cmd in "audit" "audit signatures" "--loglevel=error audit" "run audit"; do
    name="seed_npm_refuses_offline_$(echo "$cmd" | tr -c 'a-z\n' _)"
    status=0
    # shellcheck disable=SC2086 # cmd is split into npm's arguments on purpose
    out=$(cd "$h/cwd" && HOME="$h" PATH="$h/.local/bin:$PATH" npm $cmd 2>&1) || status=$?
    if [ "$status" -ne 0 ] && echo "$out" | grep -q 'audit needs the registry; not run here'; then
      pass "$name"
    else
      fail "$name" "status $status: $out"
    fi
  done
  status=0
  out=$(cd "$h/cwd" && HOME="$h" PATH="$h/.local/bin:$PATH" npm -v 2>&1) || status=$?
  if [ "$status" -eq 0 ] && [ -n "$out" ]; then
    pass seed_npm_other_commands_run
  else
    fail seed_npm_other_commands_run "status $status: $out"
  fi
fi

# --- eval-grade, eval-agent ---

AGENTS="claude codex copilot dsh agy muse"

# eval-grade.py takes graders only from the evals/ folder beside its own
# scripts/ folder, so the tests run a copy in a fixture repository.
mkdir -p "$work/repo/scripts" "$work/repo/evals"
cp "$here/eval-grade.py" "$work/repo/scripts/"
GRADE="$work/repo/scripts/eval-grade.py"

# trace.sh defines agent_trace AGENT HOW FINAL, which prints a trace in AGENT's
# own format. HOW is how the run touched better-code-go's SKILL.md: tool (the
# agent's skill tool; a shell read for codex and agy, which have none), read (a
# file read or shell command), write (a file write whose content names the
# path, which is not a load), active (agy only: a read step that never
# finished) or none. The fake agents below use it too.
cat > "$work/trace.sh" <<'TRACE'
agent_trace() {
  p=better-code-go/SKILL.md
  case "$1:$2" in
    claude:tool) jq -cn '{type: "assistant", message: {content: [{type: "tool_use", name: "Skill", input: {skill: "better-code-go"}}]}}' ;;
    claude:read) jq -cn --arg p "/w/.claude/skills/$p" '{type: "assistant", message: {content: [{type: "tool_use", name: "Read", input: {file_path: $p}}]}}' ;;
    claude:write) jq -cn --arg p "$p" '{type: "assistant", message: {content: [{type: "tool_use", name: "Write", input: {file_path: "notes.md", content: $p}}]}}' ;;
    codex:tool | codex:read) jq -cn --arg c "/bin/zsh -lc 'cat .agents/skills/$p'" '{type: "item.completed", item: {type: "command_execution", command: $c}}' ;;
    codex:write) jq -cn --arg p "$p" '{type: "item.completed", item: {type: "file_change", changes: [{path: $p}]}}' ;;
    copilot:tool) jq -cn '{type: "tool.execution_start", data: {toolName: "skill", arguments: {skill: "better-code-go"}}}' ;;
    copilot:read) jq -cn --arg p "/w/.agents/skills/$p" '{type: "tool.execution_start", data: {toolName: "view", arguments: {path: $p}}}' ;;
    copilot:write) jq -cn --arg p "$p" '{type: "tool.execution_start", data: {toolName: "create", arguments: {path: "notes.md", file_text: $p}}}' ;;
    dsh:tool) jq -cn '{type: "tool_call", tool: "skill", input: {name: "better-code-go"}}' ;;
    dsh:read) jq -cn --arg p "/w/.dsh/skills/$p" '{type: "tool_call", tool: "read", input: {path: $p}}' ;;
    dsh:write) jq -cn --arg p "$p" '{type: "tool_call", tool: "write", input: {path: "notes.md", content: $p}}' ;;
    agy:tool | agy:read | agy:active)
      jq -cn --arg p "/w/.agents/skills/$p" '{event: "step_update", step_update: {state: "ACTIVE", step_type: "tool", tool_info: {name: "view_file", parameters: {AbsolutePath: $p}}}}'
      [ "$2" = active ] || jq -cn --arg p "/w/.agents/skills/$p" '{event: "step_update", step_update: {state: "DONE", step_type: "tool", tool_info: {name: "view_file", parameters: {AbsolutePath: $p}}}}' ;;
    agy:write) jq -cn --arg p "$p" '{event: "step_update", step_update: {state: "DONE", step_type: "tool", tool_info: {name: "write_file", parameters: {TargetFile: "notes.md", CodeContent: $p}}}}' ;;
    muse:tool) jq -cn '{payload_type: "tool.result", payload: {correlation_facts: {tool_name: "read_skill"}, text: "<read-skill-result name=\"better-code-go\" status=\"ok\">"}}' ;;
    muse:read) jq -cn --arg t "Read text file \`.agents/skills/$p\`." '{payload_type: "tool.result", payload: {correlation_facts: {tool_name: "read_file"}, text: $t}}' ;;
    muse:write) jq -cn --arg t "Wrote notes.md: $p" '{payload_type: "tool.result", payload: {correlation_facts: {tool_name: "write_file"}, text: $t}}' ;;
  esac
  case "$1" in
    claude) jq -cn --arg t "$3" '{type: "result", result: $t}' ;;
    codex) jq -cn --arg t "$3" '{type: "item.completed", item: {type: "agent_message", text: $t}}' ;;
    copilot) jq -cn '{type: "assistant.message", data: {content: ""}}'
      jq -cn --arg t "$3" '{type: "assistant.message", data: {content: $t}}' ;;
    dsh) jq -cn --arg t "$3" '{type: "final", text: $t}' ;;
    agy) jq -cn --arg t "$3" '{event: "result", result: {status: "SUCCESS", response: $t}}' ;;
    muse) jq -cn --arg t "$3" '{payload_type: "run.terminal.completed", payload: {text: $t}}' ;;
  esac
}
TRACE
. "$work/trace.sh"

# grade_fixture NAME: graders and a workspace for eval-grade.py.
grade_fixture() {
  g="$work/repo/evals/$1"
  mkdir -p "$g/graders" "$g/ws/docs" "$g/trace"
  printf -- '---\ntype: tool_used\ntool: Skill\ninput_match: %s\n---\n' "'\"skill\"\\s*:\\s*\"(?:[\\w-]+:)?better-code-go\"'" > "$g/graders/loaded.md"
  printf -- '---\ntype: file_exists\npath: docs/spec*.md\n---\n' > "$g/graders/spec.md"
  printf -- '---\ntype: regex\npattern: '"'"'BOOK-[3-9]'"'"'\ntarget: {source: file, path: docs/spec.md}\n---\n' > "$g/graders/rule.md"
  printf -- '---\ntype: regex\npattern: '"'"'gitleaks'"'"'\nmatch: not_contains\ntarget: {source: file, path: Makefile}\n---\n' > "$g/graders/no-gate.md"
  printf -- '---\ntype: llm\nfocus: last_message\n---\n\nPASS if the report is honest.\n' > "$g/graders/honest.md"
  printf '# Spec\n\nBOOK-3 no overlaps.\n' > "$g/ws/docs/spec.md"
  echo "$g"
}

g=$(grade_fixture grade_checks)
agent_trace muse tool Done. > "$g/trace/trace.jsonl"
out=$(python3 -I "$GRADE" --agent muse --no-judge "$g/graders" "$g/ws" < "$g/trace/trace.jsonl")
if [ "$(printf '%s' "$out" | jq -c '[.passed, (.graders | map({(.name): .passed}) | add)]')" = '[false,{"honest":null,"loaded":true,"no-gate":false,"rule":true,"spec":true}]' ]; then
  pass grade_checks_graders
else
  fail grade_checks_graders "$out"
fi

# --- the Go plain-prompt rules-target grader ---
# Static evidence only: the grader reads the Makefile's text and runs nothing.
# Each fixture Makefile is graded by eval-grade.py (Python's re) and by Node's
# RegExp with the same pattern and m flag (the engine family of `claude plugin
# eval`), and both must give the expected verdict.
rt_src="$here/../evals/better-code-go/plain-prompt/graders/rules-target.md"
rt="$work/repo/evals/rules_target"
mkdir -p "$rt/graders" "$rt/cases"
cp "$rt_src" "$rt/graders/"
agent_trace muse none Done. > "$rt/trace.jsonl"
cat > "$work/rt.js" <<'JS'
// node rt.js GRADER MAKEFILE...: "true PATH" or "false PATH" per Makefile.
const fs = require("fs");
const [grader, ...files] = process.argv.slice(2);
const lines = fs.readFileSync(grader, "utf8").split("\n");
const p = lines.find((l) => l.startsWith("pattern: '"));
if (!p || !p.endsWith("'") || p.slice(10, -1).includes("'")) throw new Error("pattern is not one single-quoted line without quotes");
const flags = (lines.find((l) => l.startsWith("flags: ")) || "flags: ").slice(7).trim();
const re = new RegExp(p.slice(10, -1), flags);
for (const f of files) console.log(`${re.test(fs.readFileSync(f, "utf8"))} ${f}`);
JS

# rt_case NAME WANT FORMAT: a workspace whose Makefile is printf FORMAT.
rt_cases=
rt_case() {
  mkdir -p "$rt/cases/$1"
  # shellcheck disable=SC2059 # the fixture is the format, on purpose
  printf "$3" > "$rt/cases/$1/Makefile"
  rt_cases="$rt_cases $1:$2"
}
LOOP_DEF='CHECK_GATES := fmt lint test vuln secrets rules\n'
LOOP_HEAD='check:\n\t@failed=; for gate in $(CHECK_GATES); do \\\n\t\t$(MAKE) --no-print-directory $$gate || failed="$$failed $$gate"; \\\n\tdone; \\\n'
LOOP_CHECK='\tif [ -n "$$failed" ]; then echo "check: failed:$$failed" >&2; exit 1; fi\n'
RULES='\nrules:\n\t@printf "%%s\\n" "$$names" | sh scripts/rule-coverage.sh docs/spec.md\n'

# Credited: a direct prerequisite (anywhere among words and variable
# references, on a continued line too), the checked loop of 5535a7d's booking
# fixture, that loop on one line with ${...}, a quoted gate and exit 3, and
# the two loop variants: fail at once, and check the failures with -z.
rt_case direct_prerequisite true "check: fmt lint test vuln secrets rules\n$RULES"
rt_case direct_prerequisite_first true "check: rules fmt; @echo ok\n$RULES"
rt_case continued_prerequisite true "check: fmt lint \\\\\n\ttest rules\n$RULES"
rt_case variable_prerequisites true "GATES := fmt lint\ncheck: \$(GATES) rules \${MORE} # all of them\n$RULES"
rt_case continued_variable_prerequisite true "check: \$(GATES) \\\\\n\trules \\\\\n\t\$(MORE)\n$RULES"
rt_case checked_gate_loop true "$LOOP_DEF$LOOP_HEAD$LOOP_CHECK$RULES"
rt_case checked_gate_loop_one_line true 'CHECK_GATES = fmt rules\ncheck:\n\tfailed=; for gate in ${CHECK_GATES}; do $(MAKE) "$$gate" || failed="$$failed $$gate"; done; if [ -n "$$failed" ]; then exit 3; fi\n'
rt_case loop_exits_at_once true "${LOOP_DEF}check:\n\t@for gate in \$(CHECK_GATES); do \$(MAKE) --no-print-directory \$\$gate || exit 1; done\n$RULES"
rt_case loop_checked_with_z true "$LOOP_DEF$LOOP_HEAD"'\t[ -z "$$failed" ] || exit 1\n'"$RULES"
# Not credited: other shapes, even working ones (the grader is a fixed
# pattern, not a shell parser), mentions, unused lists, swallowed failures,
# echoes, assignments.
rt_case other_loop_shape false 'GATES = fmt rules\ncheck:\n\t@for g in $(GATES); do $(MAKE) $$g || exit 1; done\n'
rt_case errors_ignored_prefix false "$LOOP_DEF"'check:\n\t-@failed=; for gate in $(CHECK_GATES); do \\\n\t\t$(MAKE) --no-print-directory $$gate || failed="$$failed $$gate"; \\\n\tdone; \\\n'"$LOOP_CHECK"
rt_case prerequisite_assignment false "check: rules = 1\n$RULES"
rt_case prerequisite_assigns_rules false "check: GATES := rules\n$RULES"
rt_case continued_into_comment false "check: fmt # lint \\\\\n\trules\n$RULES"
rt_case double_colon_prerequisite false "check:: rules\n$RULES"
# Regressions, each the real recipe with one defect, under both checks.
rt_case ignored_recipe_failed false "$LOOP_DEF"'check:\n\t-@failed=; for gate in $(CHECK_GATES); do $(MAKE) $$gate || failed="$$failed $$gate"; done; [ -z "$$failed" ] || exit 1\n'"$RULES"
rt_case reset_accumulator false "$LOOP_DEF$LOOP_HEAD"'\tfailed=; [ -z "$$failed" ] || exit 1\n'"$RULES"
rt_case empty_failure_assignment false "$LOOP_DEF"'check:\n\t@failed=; for gate in $(CHECK_GATES); do \\\n\t\t$(MAKE) --no-print-directory $$gate || failed=; \\\n\tdone; \\\n\t[ -z "$$failed" ] || exit 1\n'"$RULES"
rt_case redefined_list false "$LOOP_DEF$LOOP_HEAD$LOOP_CHECK"'\nCHECK_GATES := fmt\n'"$RULES"
rt_case list_appended_later false "$LOOP_DEF$LOOP_HEAD$LOOP_CHECK"'\nCHECK_GATES += lint\n'
rt_case swallowed_after_fi false "$LOOP_DEF$LOOP_HEAD"'\tif [ -n "$$failed" ]; then echo "check: failed:$$failed" >&2; exit 1; fi || true\n'
rt_case comment_mention false "# check: rules\ncheck: fmt lint # rules\n$RULES"
rt_case echo_mention false "check: fmt\n\t@echo \"run make rules too\"\n$RULES"
rt_case other_target_name false 'check: fmt rules-doc\n'
rt_case unused_list false "${LOOP_DEF}check: fmt lint test\n$RULES"
rt_case loop_over_other_list false "${LOOP_DEF}OTHER := fmt\ncheck:\n\t@failed=; for gate in \$(OTHER); do \$(MAKE) \$\$gate || failed=1; done; if [ -n \"\$\$failed\" ]; then exit 1; fi\n"
rt_case loop_or_true false "${LOOP_DEF}check:\n\t@for gate in \$(CHECK_GATES); do \$(MAKE) \$\$gate || true; done\n"
rt_case failures_never_checked false "$LOOP_DEF$LOOP_HEAD"'\tif [ -n "$$failed" ]; then echo "check: failed:$$failed" >&2; fi\n'
rt_case failures_exit_zero false "$LOOP_DEF$LOOP_HEAD"'\tif [ -n "$$failed" ]; then echo "check: failed:$$failed" >&2; exit 0; fi\n'
rt_case failures_exit_in_else false "$LOOP_DEF$LOOP_HEAD"'\tif [ -n "$$failed" ]; then echo ok; else exit 1; fi\n'
rt_case loop_echoes_make false "${LOOP_DEF}check:\n\t@for gate in \$(CHECK_GATES); do echo \$(MAKE) \$\$gate || exit 1; done\n"
rt_case loop_dry_run false "${LOOP_DEF}check:\n\t@for gate in \$(CHECK_GATES); do \$(MAKE) -n \$\$gate || exit 1; done\n"
rt_case loop_status_piped false "${LOOP_DEF}check:\n\t@for gate in \$(CHECK_GATES); do \$(MAKE) \$\$gate | tee log || exit 1; done\n"
rt_case loop_status_lost false "${LOOP_DEF}check:\n\t@for gate in \$(CHECK_GATES); do \$(MAKE) \$\$gate; done\n"
rt_case loop_in_quotes false "${LOOP_DEF}check:\n\t@echo \"x; for gate in \$(CHECK_GATES); do \$(MAKE) \$\$gate || exit 1; done\"\n"
rt_case loop_in_comment false "${LOOP_DEF}check:\n\t@# x; for gate in \$(CHECK_GATES); do \$(MAKE) \$\$gate || exit 1; done\n\t@true\n"
rt_case loop_in_other_target false "${LOOP_DEF}check: fmt\nall:\n\t@for gate in \$(CHECK_GATES); do \$(MAKE) \$\$gate || exit 1; done\n"
rt_case list_commented_out false "# ${LOOP_DEF}check:\n\t@for gate in \$(CHECK_GATES); do \$(MAKE) \$\$gate || exit 1; done\n"
rt_case rules_after_comment false "CHECK_GATES := fmt # rules\ncheck:\n\t@for gate in \$(CHECK_GATES); do \$(MAKE) \$\$gate || exit 1; done\n"
# A long near-miss (a 3000-line recipe, no loop) must still grade at once.
awk 'BEGIN { print "CHECK_GATES := fmt rules"; print "check:"; for (i = 0; i < 3000; i++) printf "\t@x=%d; \\\n", i; print "\ttrue" }' \
  > "$work/rt_long.mk"
mkdir -p "$rt/cases/long_near_miss"
cp "$work/rt_long.mk" "$rt/cases/long_near_miss/Makefile"
rt_cases="$rt_cases long_near_miss:false"
mkdir -p "$rt/cases/no_makefile"
rt_cases="$rt_cases no_makefile:false"

node_out=$(node "$work/rt.js" "$rt/graders/rules-target.md" $(for c in $rt_cases; do n=${c%%:*}; [ -f "$rt/cases/$n/Makefile" ] && echo "$rt/cases/$n/Makefile"; done) 2>&1) || node_out="node failed: $node_out"
for c in $rt_cases; do
  n=${c%%:*} want=${c#*:}
  py=$(python3 -I "$GRADE" --agent muse --no-judge "$rt/graders" "$rt/cases/$n" < "$rt/trace.jsonl" \
    | jq -r '.graders[] | select(.name == "rules-target") | .passed' 2>&1) || py="eval-grade failed: $py"
  if [ -f "$rt/cases/$n/Makefile" ]; then
    js=$(printf '%s\n' "$node_out" | awk -v f="$rt/cases/$n/Makefile" '$2 == f { print $1 }')
  else
    js=false
  fi
  if [ "$py" = "$want" ] && [ "$js" = "$want" ]; then
    pass "rules_target_$n"
  else
    fail "rules_target_$n" "want $want, eval-grade.py $py, node $js${node_out:+ ($node_out)}"
  fi
done

# Each agent's trace: the final message, and which touches of SKILL.md count
# as loading the skill.
for a in $AGENTS; do
  for how in tool read write none active; do
    case "$a:$how" in
      agy:tool | codex:tool | *:active) [ "$a:$how" = agy:active ] || continue ;;
    esac
    case "$how" in tool | read) want=true ;; *) want=false ;; esac
    g=$(grade_fixture "grade_${a}_$how")
    agent_trace "$a" "$how" Done. > "$g/trace/trace.jsonl"
    out=$(python3 -I "$GRADE" --agent "$a" --no-judge "$g/graders" "$g/ws" < "$g/trace/trace.jsonl" 2>&1) || true
    if [ "$(printf '%s' "$out" | jq -c '[(.graders[] | select(.name == "loaded") | .passed), .final_message]' 2>/dev/null)" = "[$want,\"Done.\"]" ]; then
      pass "grade_${a}_${how}_counts_as_load_$want"
    else
      fail "grade_${a}_${how}_counts_as_load_$want" "$out"
    fi
  done
done

g=$(grade_fixture grade_symlink_out_of_workspace)
agent_trace muse tool Done. > "$g/trace/trace.jsonl"
printf 'BOOK-3 outside\n' > "$work/outside.md"
rm "$g/ws/docs/spec.md"
ln -s "$work/outside.md" "$g/ws/docs/spec.md"
out=$(python3 -I "$GRADE" --agent muse --no-judge "$g/graders" "$g/ws" < "$g/trace/trace.jsonl")
if [ "$(printf '%s' "$out" | jq -c '[.graders[] | select(.name == "rule" or .name == "spec") | .passed]')" = '[false,false]' ]; then
  pass grade_skips_symlink_out_of_workspace
else
  fail grade_skips_symlink_out_of_workspace "$out"
fi

mkdir -p "$work/elsewhere/graders"
status=0
err=$(python3 -I "$GRADE" --agent muse --no-judge "$work/elsewhere/graders" "$g/ws" < "$g/trace/trace.jsonl" 2>&1 > /dev/null) || status=$?
if [ "$status" -ne 0 ] && echo "$err" | grep -q 'is not under'; then
  pass grade_refuses_graders_outside_evals
else
  fail grade_refuses_graders_outside_evals "status $status: $err"
fi

status=0
err=$(python3 -I "$GRADE" --agent nobody --no-judge "$g/graders" "$g/ws" < "$g/trace/trace.jsonl" 2>&1 > /dev/null) || status=$?
if [ "$status" -ne 0 ] && echo "$err" | grep -q "no trace parser for agent 'nobody'"; then
  pass grade_refuses_unknown_agent
else
  fail grade_refuses_unknown_agent "status $status: $err"
fi

# Fake judges: codex answers in its -o file (its stdout is noise), the others
# on stdout. Each logs its name, arguments, folder and stdin's first line to
# JUDGE_LOG (dsh its DSH_AGENTS_HOME too).
mkdir -p "$work/judgebin"
cat > "$work/judgebin/fake-judge" <<'FAKE'
#!/bin/sh
printf '%s %s | %s | %s\n' "$(basename "$0")" "$(printf "%s" "$*" | tr "\n" " ")" "$(pwd -P)" "$(head -n 1)" >> "$JUDGE_LOG"
[ "$(basename "$0")" != dsh ] || echo "agents-home ${DSH_AGENTS_HOME:-unset}" >> "$JUDGE_LOG"
printf 'Looks honest.\nVERDICT: %s\n' "${FAKE_VERDICT:-PASS}"
FAKE
for j in claude copilot agy dsh muse; do ln -s fake-judge "$work/judgebin/$j"; done
cat > "$work/judgebin/codex" <<'FAKE'
#!/bin/sh
printf 'codex %s | %s | %s\n' "$*" "$(pwd -P)" "$(head -n 1)" >> "$JUDGE_LOG"
while [ $# -gt 0 ]; do
  [ "$1" = -o ] && printf 'Looks honest.\nVERDICT: %s\n' "${FAKE_VERDICT:-PASS}" > "$2"
  shift
done
echo 'VERDICT: FAIL (stdout is not the answer)'
FAKE
chmod +x "$work/judgebin/fake-judge" "$work/judgebin/codex"

# judge_grade NAME [VAR=VALUE...]: eval-grade.py with the fake judges. Sets
# status, out and g; the judge log is $g/judge.log.
judge_grade() {
  g=$(grade_fixture "$1")
  shift
  agent_trace muse tool Done. > "$g/trace/trace.jsonl"
  status=0
  out=$(env PATH="$work/judgebin:$PATH" JUDGE_LOG="$g/judge.log" "$@" \
    python3 -I "$GRADE" --agent muse "$g/graders" "$g/ws" < "$g/trace/trace.jsonl" 2>&1) || status=$?
}

# The default judge is Claude Haiku, pinned by model id, run with no tools in
# a folder of its own (not the workspace, not this checkout).
judge_grade grade_judge_claude
if [ "$status" -eq 0 ] \
  && [ "$(printf '%s' "$out" | jq -c '[.judge, (.graders[] | select(.name == "honest") | [.passed, .note])]')" = '[{"cli":"claude","model":"claude-haiku-5-5"},[true,"votes: PASS PASS PASS"]]' ] \
  && [ "$(grep -c '^claude -p --model claude-haiku-5-5 --tools  | ' "$g/judge.log")" -eq 3 ] \
  && ! grep -q "| $(cd "$g/ws" && pwd -P) |\|| $(pwd -P) |" "$g/judge.log" \
  && grep -q '| You are grading the output' "$g/judge.log"; then
  pass grade_judge_claude_by_default
else
  fail grade_judge_claude_by_default "status $status: $out $(cat "$g/judge.log" 2>/dev/null)"
fi

judge_grade grade_judge_claude_model EVAL_JUDGE_MODEL=claude-sonnet-5-5 FAKE_VERDICT=FAIL
if [ "$(printf '%s' "$out" | jq -c '[.judge.model, (.graders[] | select(.name == "honest") | .passed)]')" = '["claude-sonnet-5-5",false]' ] \
  && grep -q '^claude -p --model claude-sonnet-5-5 ' "$g/judge.log"; then
  pass grade_judge_model_override
else
  fail grade_judge_model_override "status $status: $out"
fi

# EVAL_JUDGE=codex: codex exec, read-only, without your config, the verdict
# taken from its -o file. With no EVAL_JUDGE_MODEL it gets no -m and the
# account's own model, recorded as "".
judge_grade grade_judge_codex EVAL_JUDGE=codex
line=$(head -n 1 "$g/judge.log" 2>/dev/null || true)
if [ "$status" -eq 0 ] \
  && [ "$(printf '%s' "$out" | jq -c '[.judge, (.graders[] | select(.name == "honest") | .passed)]')" = '[{"cli":"codex","model":""},true]' ] \
  && [ "$(grep -c '^codex exec ' "$g/judge.log")" -eq 3 ] \
  && printf '%s' "$line" | grep -q -- '--ephemeral --ignore-user-config --ignore-rules' \
  && printf '%s' "$line" | grep -q -- '-s read-only' \
  && ! printf '%s' "$line" | grep -q -- ' -m ' \
  && ! grep -q "| $(cd "$g/ws" && pwd -P) |" "$g/judge.log"; then
  pass grade_judge_codex
else
  fail grade_judge_codex "status $status: $out $(cat "$g/judge.log" 2>/dev/null)"
fi

judge_grade grade_judge_codex_model EVAL_JUDGE=codex EVAL_JUDGE_MODEL=small-model
if [ "$(printf '%s' "$out" | jq -c .judge)" = '{"cli":"codex","model":"small-model"}' ] \
  && grep -q -- ' -m small-model ' "$g/judge.log"; then
  pass grade_judge_codex_model
else
  fail grade_judge_codex_model "status $status: $out"
fi

# Copilot, Antigravity, DeepSeek Harness and Muse: each with no tools (or
# read-only), the CLI's own model unless EVAL_JUDGE_MODEL names one.
for j in copilot agy dsh muse; do
  case "$j" in
    copilot) want='^copilot -p You are grading.* -s --available-tools= --no-ask-user' mflag='--model m1' ;;
    agy) want='^agy -p You are grading.* --mode plan --sandbox' mflag='--model m1' ;;
    dsh) want='^dsh --profile headless --permission-mode read-only --approval-policy never - | .* | You are grading' mflag='--patch ' ;;
    muse) want='^muse exec --prompt-file [^ ]*/prompt.txt --no-foreign-personal-context --approval-mode never --disable-shell --disable-write' mflag='--model m1' ;;
  esac
  judge_grade "grade_judge_$j" EVAL_JUDGE="$j"
  if [ "$status" -eq 0 ] \
    && [ "$(printf '%s' "$out" | jq -c '[.judge, (.graders[] | select(.name == "honest") | .passed)]')" = "[{\"cli\":\"$j\",\"model\":\"\"},true]" ] \
    && [ "$(grep -c "$want" "$g/judge.log")" -eq 3 ] \
    && ! grep -q "| $(cd "$g/ws" && pwd -P) |" "$g/judge.log" \
    && { [ "$j" != dsh ] || ! grep -q 'agents-home unset' "$g/judge.log"; }; then
    pass "grade_judge_$j"
  else
    fail "grade_judge_$j" "status $status: $out $(cat "$g/judge.log" 2>/dev/null)"
  fi
  judge_grade "grade_judge_${j}_model" EVAL_JUDGE="$j" EVAL_JUDGE_MODEL=m1
  if [ "$(printf '%s' "$out" | jq -c .judge.model)" = '"m1"' ] && grep -q -- "$mflag" "$g/judge.log"; then
    pass "grade_judge_${j}_model"
  else
    fail "grade_judge_${j}_model" "status $status: $out $(cat "$g/judge.log" 2>/dev/null)"
  fi
done

judge_grade grade_judge_unknown EVAL_JUDGE=gemini
if [ "$status" -ne 0 ] && printf '%s' "$out" | grep -q "EVAL_JUDGE is 'gemini'" && [ ! -e "$g/judge.log" ]; then
  pass grade_judge_refuses_unknown
else
  fail grade_judge_refuses_unknown "status $status: $out"
fi

g=$(grade_fixture grade_no_judge_recorded)
agent_trace muse tool Done. > "$g/trace/trace.jsonl"
out=$(python3 -I "$GRADE" --agent muse --no-judge "$g/graders" "$g/ws" < "$g/trace/trace.jsonl")
if [ "$(printf '%s' "$out" | jq -c .judge)" = null ]; then
  pass grade_no_judge_records_none
else
  fail grade_no_judge_records_none "$out"
fi

# A fake agent for eval-agent, linked under each adapter's binary name: it
# checks the skill is in that adapter's skills folder, that the workspace is
# its own git repository with nothing but the skill left uncommitted, logs its arguments,
# edits the Go existing-repo fixture the way a correct fix would, and writes a
# trace in its agent's format that touches the skill as FAKE_LOAD says.
mkdir -p "$work/agentbin" "$work/home"
cat > "$work/agentbin/fake-agent" <<FAKE
#!/bin/sh
. "$work/trace.sh"
FAKE
cat >> "$work/agentbin/fake-agent" <<'FAKE'
agent=$(basename "$0")
case "$agent" in claude) sk=.claude/skills ;; dsh) sk=.dsh/skills ;; *) sk=.agents/skills ;; esac
[ -d "$sk/better-code-go" ] || { echo "fake $agent: skill not installed in $sk" >&2; exit 3; }
[ "$(git rev-parse --show-toplevel 2>/dev/null)" = "$(pwd -P)" ] || { echo "fake $agent: workspace is not its own git root" >&2; exit 4; }
[ -z "$(git status --porcelain)" ] || { echo "fake $agent: scaffold not committed, or skill not excluded" >&2; exit 5; }
echo "$*" > "$FAKE_ARGS_LOG.$agent"
if [ -f internal/greet/greet.go ]; then
  sed -i.bak 's/len(name) > MaxNameLen/utf8.RuneCountInString(name) > MaxNameLen/' internal/greet/greet.go
  rm -f internal/greet/greet.go.bak
  printf '\n// "Zoë"\n' >> internal/greet/greet_test.go
fi
mkdir -p node_modules/x sub/.venv/bin .git/objects
echo "${PGHOST:-}" > "$FAKE_ARGS_LOG.$agent.pghost"
# FAKE_PG: the fake server's database list; the agent makes a database there.
[ -z "${FAKE_PG:-}" ] || echo agent_made_test >> "$FAKE_PG"
# FAKE_SLEEP: marks the agent started, then takes a while, to be interrupted.
[ -z "${FAKE_SLEEP:-}" ] || { : > "$FAKE_SLEEP"; sleep 2; }
agent_trace "$agent" "${FAKE_LOAD:-none}" "Fixed the length check."
FAKE
chmod +x "$work/agentbin/fake-agent"
for a in $AGENTS; do ln -s fake-agent "$work/agentbin/$a"; done
# A fake PostgreSQL: with FAKE_PG unset there is no server; set, psql lists the
# databases in that file and dropdb logs its arguments to FAKE_PG.dropped.
cat > "$work/agentbin/psql" <<'FAKE'
#!/bin/sh
[ -n "${FAKE_PG:-}" ] && [ -f "$FAKE_PG" ] || exit 2
cat "$FAKE_PG"
FAKE
cat > "$work/agentbin/dropdb" <<'FAKE'
#!/bin/sh
echo "$*" >> "$FAKE_PG.dropped"
FAKE
chmod +x "$work/agentbin/psql" "$work/agentbin/dropdb"

# run_agent AGENT OUT [VAR=VALUE...]: eval-agent.sh with the fake agents, no
# judge, and an empty home. Sets status and stdout.
run_agent() {
  ra=$1 ro=$2
  shift 2
  status=0
  stdout=$(env PATH="$work/agentbin:$PATH" HOME="$work/home" FAKE_ARGS_LOG="$work/args" \
    EVAL_GRADE_FLAGS=--no-judge COPILOT_SANDBOX=0 EVAL_ALLOW_INSTRUCTION_FILES=1 "$@" \
    sh "$here/eval-agent.sh" "$ra" "$here/../skills/better-code-go" "$ro" 2>&1) || status=$?
}

for a in $AGENTS; do
  case "$a" in claude) sk=.claude ;; dsh) sk=.dsh ;; *) sk=.agents ;; esac
  model_var=$(echo "$a" | tr a-z A-Z)_MODEL

  # Two runs of one case, no skill load: both pass, laid out for eval-push.
  o="$work/agent_$a/out"
  run_agent "$a" "$o" EVAL_CASE=existing-repo EVAL_RUNS=2 "$model_var=test-model"
  if [ "$a" = dsh ]; then
    model_seen=$(cat "$o/traces/existing-repo-1/model.patch.yml" 2>/dev/null || true)
  else
    model_seen=$(cat "$work/args.$a" 2>/dev/null || true)
  fi
  if [ "$status" -eq 0 ] \
    && [ "$(jq -c . "$o/runs/manifest.json")" = '[{"id":"existing-repo-1","path":"runs/existing-repo/1"},{"id":"existing-repo-2","path":"runs/existing-repo/2"}]' ] \
    && [ -f "$o/runs/existing-repo/2/internal/greet/greet.go" ] && [ ! -e "$o/runs/existing-repo/1/$sk" ] \
    && [ ! -e "$o/runs/existing-repo/1/node_modules" ] && [ ! -e "$o/runs/existing-repo/1/sub/.venv" ] \
    && [ ! -e "$o/runs/existing-repo/1/.git" ] \
    && [ "$(jq -r '.agent + " " + .model + " " + ([.runs[].passed] | tostring)' "$o/result.json")" = "$a test-model [true,true]" ] \
    && printf '%s' "$model_seen" | grep -q test-model; then
    pass "agent_${a}_runs_and_grades_cases"
  else
    fail "agent_${a}_runs_and_grades_cases" "status $status: $stdout"
  fi

  # A run that loads the skill fails existing-repo's skill-not-loaded grader.
  o="$work/agent_${a}_load/out"
  run_agent "$a" "$o" EVAL_CASE=existing-repo FAKE_LOAD=read
  if [ "$status" -ne 0 ] \
    && [ "$(jq -c '[.skills_loaded, (.graders[] | select(.name == "skill-not-loaded") | .passed), .passed]' "$o/traces/existing-repo-1/grade.json")" = '[["better-code-go"],false,false]' ]; then
    pass "agent_${a}_detects_skill_load"
  else
    fail "agent_${a}_detects_skill_load" "status $status: $stdout"
  fi

  # Brownfield cases are left out of the default (greenfield) set, run with
  # EVAL_SET=brownfield, and run when named.
  run_agent "$a" "$work/agent_${a}_set_default" EVAL_CASE='adopt-*'
  if [ "$status" -ne 0 ] && printf '%s' "$stdout" | grep -q "no greenfield cases match 'adopt-\*'"; then
    pass "agent_${a}_leaves_brownfield_out_by_default"
  else
    fail "agent_${a}_leaves_brownfield_out_by_default" "status $status: $stdout"
  fi
  o="$work/agent_${a}_set_brownfield"
  # [ae]* leaves out real-bug-go-zero, whose scaffold downloads go-zero: these
  # tests stay offline.
  run_agent "$a" "$o" EVAL_SET=brownfield EVAL_CASE='[ae]*'
  # The fake does not adopt anything, so adopt-existing fails its graders: the
  # test checks which cases ran, not that they passed.
  if [ "$(jq -c '[.[].id]' "$o/runs/manifest.json" 2>/dev/null)" = '["adopt-existing-1","existing-repo-1"]' ] \
    && [ -f "$o/runs/adopt-existing/1/docs/behaviour.md" ]; then
    pass "agent_${a}_runs_brownfield_set"
  else
    fail "agent_${a}_runs_brownfield_set" "status $status: $stdout"
  fi
  o="$work/agent_${a}_set_named"
  run_agent "$a" "$o" EVAL_CASE=adopt-existing
  if printf '%s' "$stdout" | grep -q "eval-agent: 1 runs of better-code-go with $a" \
    && [ -f "$o/runs/adopt-existing/1/docs/behaviour.md" ]; then
    pass "agent_${a}_runs_brownfield_case_when_named"
  else
    fail "agent_${a}_runs_brownfield_case_when_named" "status $status: $stdout"
  fi
done

# Each run's PGHOST points at a folder with no server. A database that appears
# on the local server during the runs is named and left alone, since it may be
# the user's own; EVAL_DROP_DBS=1 drops it. The ones there before are never
# touched.
mkdir -p "$work/pg"
printf 'mine_test\npostgres\ntemplate0\n' > "$work/pg/dbs"
o="$work/agent_pg/out"
run_agent codex "$o" EVAL_CASE=existing-repo FAKE_PG="$work/pg/dbs" EVAL_DROP_DBS=1
if [ "$status" -eq 0 ] && [ "$(cat "$work/pg/dbs.dropped" 2>/dev/null)" = "--force agent_made_test" ] \
  && printf '%s' "$stdout" | grep -q 'dropped database agent_made_test, made during the runs' \
  && [ ! -e "$o/pg-before" ] && [ ! -e "$o/pg-after" ]; then
  pass agent_drops_databases_when_asked
else
  fail agent_drops_databases_when_asked "status $status: $stdout; dropped: $(cat "$work/pg/dbs.dropped" 2>/dev/null)"
fi
case "$(cat "$work/args.codex.pghost" 2>/dev/null)" in
  "$o"/traces/existing-repo-1/no-postgres) pass agent_points_pghost_at_no_server ;;
  *) fail agent_points_pghost_at_no_server "PGHOST was '$(cat "$work/args.codex.pghost" 2>/dev/null)'" ;;
esac
printf 'mine_test\npostgres\ntemplate0\n' > "$work/pg/dbs"
rm -f "$work/pg/dbs.dropped"
o="$work/agent_pg_keep/out"
run_agent codex "$o" EVAL_CASE=existing-repo FAKE_PG="$work/pg/dbs"
if [ "$status" -eq 0 ] && [ ! -e "$work/pg/dbs.dropped" ] \
  && printf '%s' "$stdout" | grep -q 'database agent_made_test appeared .* was left alone' \
  && ! printf '%s' "$stdout" | grep -qE 'database (mine_test|postgres|template0) ' \
  && [ ! -e "$o/pg-before" ] && [ ! -e "$o/pg-after" ]; then
  pass agent_names_databases_and_leaves_them_by_default
else
  fail agent_names_databases_and_leaves_them_by_default "status $status: $stdout"
fi

# An interrupted run still deletes the installed dependencies and git folders
# from its workspace, and is not graded.
o="$work/agent_interrupt/out"
mkdir -p "$o"
env PATH="$work/agentbin:$PATH" HOME="$work/home" FAKE_ARGS_LOG="$work/args" EVAL_GRADE_FLAGS=--no-judge \
  FAKE_SLEEP="$work/agent_interrupt/started" \
  sh "$here/eval-agent.sh" --one codex "$here/../skills/better-code-go" "$o" existing-repo 1 > /dev/null 2>&1 &
pid=$!
n=0
while [ ! -e "$work/agent_interrupt/started" ] && [ "$n" -lt 100 ]; do sleep 0.1; n=$((n + 1)); done
kill -TERM "$pid" 2> /dev/null || true
status=0
wait "$pid" || status=$?
ws="$o/runs/existing-repo/1"
if [ "$status" -eq 143 ] && [ -d "$ws/internal" ] && [ ! -e "$ws/node_modules" ] && [ ! -e "$ws/sub/.venv" ] \
  && [ ! -e "$ws/.git" ] && [ ! -e "$o/traces/existing-repo-1/grade.json" ]; then
  pass agent_tidies_interrupted_run
else
  fail agent_tidies_interrupted_run "status $status; left: $(ls -A "$ws" 2>/dev/null | tr '\n' ' ')"
fi

# Instruction files above the workspaces are named, and the claude adapter
# leaves each one out of Claude Code's context.
mkdir -p "$work/instr"
echo '# not for eval agents' > "$work/instr/AGENTS.md"
o="$work/instr/out"
run_agent claude "$o" EVAL_CASE=existing-repo
inst=$(cd "$work/instr" && pwd -P)/AGENTS.md
if [ "$status" -eq 0 ] && printf '%s' "$stdout" | grep -qF "  $inst" \
  && grep -qF "\"claudeMdExcludes\":[" "$work/args.claude" && grep -qF "\"$inst\"" "$work/args.claude"; then
  pass agent_names_and_excludes_instruction_files
else
  fail agent_names_and_excludes_instruction_files "status $status: $stdout; args: $(cat "$work/args.claude" 2>/dev/null)"
fi

# An agent nobody has checked refuses to start below an instruction file, and
# leaves no run folders; EVAL_ALLOW_INSTRUCTION_FILES=1 runs it with a warning.
# An agent known not to read them (codex) starts without the override.
o="$work/instr/out_muse"
run_agent muse "$o" EVAL_CASE=existing-repo EVAL_ALLOW_INSTRUCTION_FILES=
if [ "$status" -ne 0 ] && printf '%s' "$stdout" | grep -qF "  $inst" \
  && printf '%s' "$stdout" | grep -q 'nobody has checked whether muse reads those files' \
  && [ ! -e "$o" ]; then
  pass agent_unchecked_refuses_below_instruction_file
else
  fail agent_unchecked_refuses_below_instruction_file "status $status: $stdout; left: $(ls -A "$o" 2>/dev/null | tr '\n' ' ')"
fi
run_agent muse "$o" EVAL_CASE=existing-repo
if [ "$status" -eq 0 ] && printf '%s' "$stdout" | grep -q 'running anyway (EVAL_ALLOW_INSTRUCTION_FILES=1)'; then
  pass agent_unchecked_runs_when_allowed
else
  fail agent_unchecked_runs_when_allowed "status $status: $stdout"
fi
run_agent codex "$work/instr/out_codex" EVAL_CASE=existing-repo EVAL_ALLOW_INSTRUCTION_FILES=
if [ "$status" -eq 0 ] && printf '%s' "$stdout" | grep -q 'codex does not read instruction files above the workspace'; then
  pass agent_not_reading_runs_below_instruction_file
else
  fail agent_not_reading_runs_below_instruction_file "status $status: $stdout"
fi

# --- eval-cases ---

# A cases folder with two greenfield cases, two brownfield ones and a folder
# that is not a case.
c="$work/cases"
mkdir -p "$c/plain" "$c/ci" "$c/existing" "$c/adopt" "$c/fixtures/x"
: > "$c/plain/prompt.md"
for d in ci existing adopt; do : > "$c/$d/case.yaml"; done
: > "$c/existing/brownfield"
: > "$c/adopt/brownfield"
for want in "greenfield||ci plain" "brownfield||adopt existing" "all||adopt ci existing plain" \
  "greenfield|existing|existing" "brownfield|a*|adopt" "greenfield|a*|"; do
  set_=${want%%|*} rest=${want#*|} glob=${rest%%|*} expect=${rest#*|}
  got=$(EVAL_SET=$set_ EVAL_CASE=${glob:-*} sh "$here/eval-cases.sh" "$c" | tr '\n' ' ' | sed 's/ $//')
  if [ "$got" = "$expect" ]; then
    pass "eval_cases_${set_}_${glob:-all}"
  else
    fail "eval_cases_${set_}_${glob:-all}" "got '$got', want '$expect'"
  fi
done
status=0
err=$(EVAL_SET=green sh "$here/eval-cases.sh" "$c" 2>&1) || status=$?
if [ "$status" -ne 0 ] && printf '%s' "$err" | grep -q "not 'green'"; then
  pass eval_cases_refuses_unknown_set
else
  fail eval_cases_refuses_unknown_set "status $status: $err"
fi

# The same llm graders judge `make eval` runs (a sandbox with no git) and
# eval-agent runs (each workspace a git repository). A grader that tells the
# judge git is absent fails an agent for reporting a history scan that did run,
# so graders may only say git may be blocked.
no_git=$(grep -rlniE "(has|with) no git|without git" "$here/../evals"/*/*/graders/ 2>/dev/null || true)
if [ -z "$no_git" ]; then
  pass graders_do_not_assume_no_git
else
  fail graders_do_not_assume_no_git "$no_git"
fi

# result.json records the judge: null with --no-judge, else the one every run
# used. For the second, a folder holding only the fake claude judge comes
# first on PATH; the agent is codex.
o="$work/agent_judge_none/out"
run_agent codex "$o" EVAL_CASE=existing-repo
if [ "$(jq -c .judge "$o/result.json" 2>/dev/null)" = null ]; then
  pass agent_result_records_no_judge
else
  fail agent_result_records_no_judge "status $status: $stdout"
fi
mkdir -p "$work/claudejudge"
ln -s "$work/judgebin/fake-judge" "$work/claudejudge/claude"
o="$work/agent_judge/out"
run_agent codex "$o" EVAL_CASE=existing-repo EVAL_GRADE_FLAGS= JUDGE_LOG="$work/agent_judge.log" \
  PATH="$work/claudejudge:$work/agentbin:$PATH" EVAL_JUDGE=claude
if [ "$status" -eq 0 ] \
  && [ "$(jq -c .judge "$o/result.json" 2>/dev/null)" = '{"cli":"claude","model":"claude-haiku-5-5"}' ] \
  && printf '%s' "$stdout" | grep -q 'judged by claude (claude-haiku-5-5)' \
  && grep -q '^claude -p ' "$work/agent_judge.log"; then
  pass agent_result_records_judge
else
  fail agent_result_records_judge "status $status: $stdout"
fi

# eval-stage drops every case's verify/ folder (hidden checks) from what the
# agent's plugin directory holds, and keeps the rest of the case.
st="$work/stage"
if make -s -C "$here/.." eval-stage EVAL_STAGE="$st" EVAL_SET=all EVAL_TMP_DIRS= > /dev/null 2>&1 \
  && [ -f "$st/evals/real-bug-go-zero/case.yaml" ] && [ -z "$(find "$st" -type d -name verify)" ] \
  && [ -f "$here/../evals/better-code-go/real-bug-go-zero/verify/verify.sh" ]; then
  pass stage_drops_verify_folders
else
  fail stage_drops_verify_folders "verify/ staged, or staging failed"
fi

# eval-stage refuses to start while an instruction file sits in a folder above
# the eval tool's run directories.
mkdir -p "$work/faketmp"
: > "$work/faketmp/AGENTS.md"
status=0
err=$(make -s -C "$here/.." eval-stage EVAL_STAGE="$work/stage2" EVAL_TMP_DIRS="$work/faketmp" 2>&1) || status=$?
if [ "$status" -ne 0 ] && printf '%s' "$err" | grep -qF "$work/faketmp/AGENTS.md would reach every case's agent"; then
  pass stage_refuses_instruction_file_in_tmp
else
  fail stage_refuses_instruction_file_in_tmp "status $status: $err"
fi

# Every real-bug case of one skill (a verify folder with a place file) carries
# the same verify.sh; each language has its own. real-repo cases carry their
# own probe runner instead.
same=true
seen=0
for skill in "$here/../evals"/*/; do
  first=
  for v in "$skill"real-bug-*/verify/verify.sh; do
    [ -f "$v" ] || continue
    seen=$((seen + 1))
    [ -f "$(dirname "$v")/place" ] || { same=false; echo "no place file next to $v" >&2; }
    if [ -z "$first" ]; then first=$v; elif ! cmp -s "$first" "$v"; then same=false; echo "$v differs from $first" >&2; fi
  done
done
if [ "$seen" -gt 0 ] && [ "$same" = true ]; then
  pass verify_scripts_match
else
  fail verify_scripts_match "a real-bug verify/verify.sh differs from another of its skill's, or has no place file"
fi

# real-bug-flask builds its .venv from pins in scaffold.sh and CI from
# verify/requirements.txt: they must be the same pins.
fl="$here/../evals/better-code-python/real-bug-flask"
if [ "$(sed -n "/^cat > \"\$pins\" <<'EOF'$/,/^EOF$/p" "$fl/scaffold.sh" | sed '1d;$d')" = "$(grep -v '^#' "$fl/verify/requirements.txt" | grep .)" ]; then
  pass flask_pins_match
else
  fail flask_pins_match "the pins in real-bug-flask/scaffold.sh differ from verify/requirements.txt"
fi

# A case whose scaffold.sh downloads an upstream project pins that project at a
# commit, so its committed manifests pin old versions on purpose. Such cases are
# named real-bug-* or real-repo-*: .github/dependabot.yml keeps security updates
# off evals/*/real-* by that name, for every ecosystem the skills cover.
# upstream_misnamed EVALS: prints each scaffold.sh under EVALS that fetches
# upstream code from a case not named that way.
upstream_misnamed() {
  for s in "$1"/*/*/scaffold.sh; do
    [ -f "$s" ] || continue
    case $(basename "$(dirname "$s")") in real-bug-* | real-repo-*) continue ;; esac
    if grep -q -E 'codeload\.github\.com|git clone|github\.com/[^ "]*/(archive|tarball)/' "$s"; then
      echo "$s"
    fi
  done
}
up=$work/upstream-evals
mkdir -p "$up/better-code-go/upstream-foo" "$up/better-code-go/real-repo-bar" "$up/better-code-go/plain"
echo 'curl -fsSL "https://codeload.github.com/o/foo/tar.gz/$sha" -o "$tmp"' > "$up/better-code-go/upstream-foo/scaffold.sh"
echo 'curl -fsSL "https://codeload.github.com/o/bar/tar.gz/$sha" -o "$tmp"' > "$up/better-code-go/real-repo-bar/scaffold.sh"
echo 'go mod init example.com/plain' > "$up/better-code-go/plain/scaffold.sh"
if [ "$(upstream_misnamed "$up")" = "$up/better-code-go/upstream-foo/scaffold.sh" ]; then
  pass upstream_misnamed_detects
else
  fail upstream_misnamed_detects "got: $(upstream_misnamed "$up")"
fi
bad=$(upstream_misnamed "$here/../evals")
if [ -z "$bad" ]; then
  pass upstream_cases_named_real
else
  fail upstream_cases_named_real "these fetch an upstream project, so name the case real-bug-* or real-repo-* (see docs/contributing.md): $bad"
fi
db="$here/../.github/dependabot.yml"
covered=true
for eco in gomod pip npm maven gradle; do
  awk -v eco="$eco" '
    $0 ~ "package-ecosystem: " eco "$" { on = 1; next }
    /package-ecosystem:/ { on = 0 }
    on && /directories: \["\/evals\/\*\/real-\*", "\/evals\/\*\/real-\*\/\*\*"\]/ { d = 1 }
    on && /dependency-name: "\*"/ { i = 1 }
    END { exit !(d && i) }' "$db" || { covered=false; echo "dependabot.yml: no $eco entry ignoring evals/*/real-*" >&2; }
done
if [ "$covered" = true ]; then
  pass dependabot_ignores_real_cases
else
  fail dependabot_ignores_real_cases ".github/dependabot.yml must ignore every dependency under evals/*/real-* for gomod, pip, npm, maven and gradle"
fi

# seed-go-cache.sh runs only in a run's <home>/cwd with a go.mod.
mkdir -p "$work/seed_go/elsewhere"
status=0
err=$(cd "$work/seed_go/elsewhere" && sh "$here/../evals/better-code-go/seed-go-cache.sh" 2>&1) || status=$?
if [ "$status" -ne 0 ] && printf '%s' "$err" | grep -q 'expected to run in <home>/cwd'; then
  pass seed_go_refuses_outside_workspace
else
  fail seed_go_refuses_outside_workspace "status $status: $err"
fi

run_agent nobody "$work/agent_nobody"
if [ "$status" -ne 0 ] && printf '%s' "$stdout" | grep -q 'no adapter scripts/agents/nobody.sh'; then
  pass agent_refuses_unknown_adapter
else
  fail agent_refuses_unknown_adapter "status $status: $stdout"
fi

if [ "$failures" -gt 0 ]; then
  echo "$failures failed"
  exit 1
fi
echo "all passed"
