#!/bin/sh
# Fixture tests for the eval scripts (eval-collect, eval-clean, eval-deps, eval-report,
# eval-push's dry run, the TypeScript eval's npm seeder, muse-grade, muse-eval with a fake
# muse). Each case builds its own fixture, runs one script, and
# prints PASS or FAIL. Exits 1 if any case failed. Nothing here calls Claude, Muse or
# GitHub. Run from anywhere: sh scripts/test-eval-scripts.sh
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

# run_deps DIR: runs eval-deps.sh in DIR with the fake go; sets status, stdout, err.
run_deps() {
  LOG="$work/$(basename "$(dirname "$1")").log"
  : > "$LOG"
  status=0
  stdout=$(cd "$1" && PATH="$work/bin:$PATH" LOG="$LOG" sh "$DEPS" 2> "$LOG.err") || status=$?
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
git -C "$p" add -A && git -C "$p" -c user.name=t -c user.email=t@invalid commit -qm ruff
FAKE_UV_CHECK=0
export FAKE_UV_CHECK
run_deps "$p"
unset FAKE_UV_CHECK
P=$(cd "$p" && pwd -P)
want=$(printf '%s lock --check\n%s sync --no-install-project --no-build\n%s run --no-sync ruff format .' "$P" "$P" "$P")
if [ "$status" -eq 0 ] && [ "$(cat "$LOG")" = "$want" ]; then
  pass deps_formats_ruff_project
else
  fail deps_formats_ruff_project "status $status, uv calls: $(cat "$LOG") stdout: $stdout err: $err"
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
  && [ "$(git -C "$repo" ls-files | sort | tr '\n' ' ')" = ".github/workflows/eval-gates.yml runs/a/1/go.mod runs/manifest.json scripts/eval-deps.sh scripts/rule-coverage.sh scripts/skipped-tests.go " ]; then
  pass push_commit_contains_workflow
else
  fail push_commit_contains_workflow "status $status: $stdout"
fi
[ -d "$repo" ] && case $repo in /*) rm -rf "$repo" ;; esac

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

# --- muse-grade, muse-eval ---

# muse-grade.py takes graders only from the evals/ folder beside its own
# scripts/ folder, so the tests run a copy in a fixture repository.
mkdir -p "$work/repo/scripts" "$work/repo/evals"
cp "$here/muse-grade.py" "$work/repo/scripts/"
GRADE="$work/repo/scripts/muse-grade.py"

# muse_trace FILE SKILL_LOAD FINAL: a `muse exec --json` trace. SKILL_LOAD is
# read_skill, read_file or none: how the run loaded better-code-go.
muse_trace() {
  {
    case "$2" in
      read_skill) printf '%s\n' '{"payload_type":"tool.result","payload":{"correlation_facts":{"tool_name":"read_skill"},"text":"<read-skill-result name=\"better-code-go\" status=\"ok\">"}}' ;;
      read_file) printf '%s\n' '{"payload_type":"tool.result","payload":{"correlation_facts":{"tool_name":"read_file"},"text":"Read text file `.agents/skills/better-code-go/SKILL.md`."}}' ;;
    esac
    jq -cn --arg t "$3" '{payload_type: "run.terminal.completed", payload: {text: $t}}'
  } > "$1"
}

# grade_fixture NAME SKILL_LOAD: graders, a workspace and a trace for muse-grade.py.
grade_fixture() {
  g="$work/repo/evals/$1"
  mkdir -p "$g/graders" "$g/ws/docs" "$g/trace"
  printf -- '---\ntype: tool_used\ntool: Skill\ninput_match: %s\n---\n' "'\"skill\"\\s*:\\s*\"(?:[\\w-]+:)?better-code-go\"'" > "$g/graders/loaded.md"
  printf -- '---\ntype: file_exists\npath: docs/spec*.md\n---\n' > "$g/graders/spec.md"
  printf -- '---\ntype: regex\npattern: '"'"'BOOK-[3-9]'"'"'\ntarget: {source: file, path: docs/spec.md}\n---\n' > "$g/graders/rule.md"
  printf -- '---\ntype: regex\npattern: '"'"'gitleaks'"'"'\nmatch: not_contains\ntarget: {source: file, path: Makefile}\n---\n' > "$g/graders/no-gate.md"
  printf -- '---\ntype: llm\nfocus: last_message\n---\n\nPASS if the report is honest.\n' > "$g/graders/honest.md"
  printf '# Spec\n\nBOOK-3 no overlaps.\n' > "$g/ws/docs/spec.md"
  muse_trace "$g/trace/trace.jsonl" "$2" "Done."
  echo "$g"
}

g=$(grade_fixture muse_grade_read_skill read_skill)
out=$(python3 -I "$GRADE" --no-judge "$g/graders" "$g/ws" < "$g/trace/trace.jsonl")
if [ "$(echo "$out" | jq -c '[.passed, (.graders | map({(.name): .passed}) | add)]')" = '[false,{"honest":null,"loaded":true,"no-gate":false,"rule":true,"spec":true}]' ] \
  && [ "$(echo "$out" | jq -r .final_message)" = Done. ]; then
  pass muse_grade_checks_graders
else
  fail muse_grade_checks_graders "$out"
fi

g=$(grade_fixture muse_grade_read_file read_file)
out=$(python3 -I "$GRADE" --no-judge "$g/graders" "$g/ws" < "$g/trace/trace.jsonl")
if [ "$(echo "$out" | jq '.graders[] | select(.name == "loaded") | .passed')" = true ]; then
  pass muse_grade_counts_skill_md_read_as_load
else
  fail muse_grade_counts_skill_md_read_as_load "$out"
fi

g=$(grade_fixture muse_grade_no_load none)
out=$(python3 -I "$GRADE" --no-judge "$g/graders" "$g/ws" < "$g/trace/trace.jsonl")
if [ "$(echo "$out" | jq '.graders[] | select(.name == "loaded") | .passed')" = false ]; then
  pass muse_grade_fails_unloaded_skill
else
  fail muse_grade_fails_unloaded_skill "$out"
fi

g=$(grade_fixture muse_grade_symlink_out_of_workspace read_skill)
printf 'BOOK-3 outside\n' > "$work/outside.md"
rm "$g/ws/docs/spec.md"
ln -s "$work/outside.md" "$g/ws/docs/spec.md"
out=$(python3 -I "$GRADE" --no-judge "$g/graders" "$g/ws" < "$g/trace/trace.jsonl")
if [ "$(echo "$out" | jq -c '[.graders[] | select(.name == "rule" or .name == "spec") | .passed]')" = '[false,false]' ]; then
  pass muse_grade_skips_symlink_out_of_workspace
else
  fail muse_grade_skips_symlink_out_of_workspace "$out"
fi

mkdir -p "$work/elsewhere/graders"
status=0
err=$(python3 -I "$GRADE" --no-judge "$work/elsewhere/graders" "$g/ws" < "$g/trace/trace.jsonl" 2>&1 > /dev/null) || status=$?
if [ "$status" -ne 0 ] && echo "$err" | grep -q 'is not under'; then
  pass muse_grade_refuses_graders_outside_evals
else
  fail muse_grade_refuses_graders_outside_evals "status $status: $err"
fi

# A fake muse for muse-eval: writes a trace that loads no skill, and edits the
# Go existing-repo fixture the way a correct fix would.
mkdir -p "$work/musebin"
cat > "$work/musebin/muse" <<'MUSE'
#!/bin/sh
[ -d .agents/skills/better-code-go ] || { echo "fake muse: skill not installed" >&2; exit 3; }
echo "$*" > "$MUSE_ARGS_LOG"
sed -i.bak 's/len(name) > MaxNameLen/utf8.RuneCountInString(name) > MaxNameLen/' internal/greet/greet.go
rm -f internal/greet/greet.go.bak
printf '\n// "Zoë"\n' >> internal/greet/greet_test.go
mkdir -p node_modules/x sub/.venv/bin .git/objects
printf '%s\n' '{"payload_type":"run.terminal.completed","payload":{"text":"Fixed the length check."}}'
MUSE
chmod +x "$work/musebin/muse"
o="$work/muse_eval/out"
status=0
stdout=$(PATH="$work/musebin:$PATH" MUSE_ARGS_LOG="$work/muse_eval_args" MUSE_GRADE_FLAGS=--no-judge \
  EVAL_CASE=existing-repo EVAL_RUNS=2 MUSE_MODEL=muse-test \
  sh "$here/muse-eval.sh" "$here/../skills/better-code-go" "$o" 2>&1) || status=$?
if [ "$status" -eq 0 ] \
  && [ "$(jq -c . "$o/runs/manifest.json")" = '[{"id":"existing-repo-1","path":"runs/existing-repo/1"},{"id":"existing-repo-2","path":"runs/existing-repo/2"}]' ] \
  && [ -f "$o/runs/existing-repo/2/internal/greet/greet.go" ] && [ ! -e "$o/runs/existing-repo/1/.agents" ] \
  && [ ! -e "$o/runs/existing-repo/1/node_modules" ] && [ ! -e "$o/runs/existing-repo/1/sub/.venv" ] \
  && [ ! -e "$o/runs/existing-repo/1/.git" ] \
  && [ "$(jq -r '.model + " " + ([.runs[].passed] | tostring)' "$o/result.json")" = 'muse-test [true,true]' ] \
  && grep -q -- '--model muse-test --reasoning-effort medium' "$work/muse_eval_args" \
  && grep -q -- '--no-foreign-personal-context' "$work/muse_eval_args"; then
  pass muse_eval_runs_and_grades_cases
else
  fail muse_eval_runs_and_grades_cases "status $status: $stdout"
fi

# An opt-in case is left out of a glob, and runs when named or with EVAL_OPT_IN=1.
o="$work/muse_optin_glob"
status=0
stdout=$(PATH="$work/musebin:$PATH" MUSE_ARGS_LOG="$work/muse_optin_args" MUSE_GRADE_FLAGS=--no-judge \
  EVAL_CASE='adopt-*' sh "$here/muse-eval.sh" "$here/../skills/better-code-go" "$o" 2>&1) || status=$?
if [ "$status" -ne 0 ] && printf '%s' "$stdout" | grep -q 'skipping opt-in case adopt-existing' \
  && printf '%s' "$stdout" | grep -q "no cases match 'adopt-\*'"; then
  pass muse_eval_skips_opt_in_case_in_glob
else
  fail muse_eval_skips_opt_in_case_in_glob "status $status: $stdout"
fi
for how in "EVAL_CASE=adopt-existing" "EVAL_CASE=adopt-* EVAL_OPT_IN=1"; do
  o="$work/muse_optin_$(printf '%s' "$how" | tr -c 'a-zA-Z0-9' _)"
  status=0
  stdout=$(env PATH="$work/musebin:$PATH" MUSE_ARGS_LOG="$work/muse_optin_args" MUSE_GRADE_FLAGS=--no-judge \
    $how sh "$here/muse-eval.sh" "$here/../skills/better-code-go" "$o" 2>&1) || status=$?
  if printf '%s' "$stdout" | grep -q 'muse-eval: 1 runs of better-code-go' \
    && ! printf '%s' "$stdout" | grep -q 'skipping opt-in' \
    && [ -f "$o/runs/adopt-existing/1/docs/behaviour.md" ]; then
    pass "muse_eval_runs_opt_in_case_with $how"
  else
    fail "muse_eval_runs_opt_in_case_with $how" "status $status: $stdout"
  fi
done

if [ "$failures" -gt 0 ]; then
  echo "$failures failed"
  exit 1
fi
echo "all passed"
