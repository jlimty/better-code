#!/bin/sh
# Tests for skills/better-code-typescript/templates/rules.sh and secrets.sh.
# Each case runs the shipped wrapper in a fresh directory and prints PASS or
# FAIL; exits 1 if any case failed.
#
#   - rules.sh runs with a Vitest double at node_modules/.bin/vitest that
#     prints noise to stdout, writes $VITEST_JSON (printf format) to the
#     --json=FILE it is given, and exits $VITEST_STATUS. The real
#     rule-coverage.sh reads the names.
#   - secrets.sh runs in a disposable Git repository (and a linked worktree of
#     it) with a `docker` double on PATH that records each call and fails the
#     scan named in $DOCKER_FAIL (git or dir). No real credentials are used.
# Needs node and git; a missing one fails. Run from anywhere:
#   sh scripts/test-typescript-gates.sh
set -eu

here=$(cd "$(dirname "$0")" && pwd)
root=$(cd "$here/.." && pwd)
T=$root/skills/better-code-typescript/templates
work=$(mktemp -d "${TMPDIR:-/tmp}/test-typescript-gates.XXXXXX")
work=$(cd "$work" && pwd -P)
trap 'rm -rf "$work"' EXIT
failures=0

pass() { echo "PASS $1"; }
fail() { echo "FAIL $1: $2"; failures=$((failures + 1)); }

for tool in node git; do
  command -v "$tool" > /dev/null 2>&1 || { echo "test-typescript-gates: $tool not found" >&2; exit 1; }
done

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

# --- rules.sh ---

# rules NAME STATUS JSON: runs rules.sh in a fresh project whose spec has
# BOOK-1, with the Vitest double exiting STATUS after writing JSON.
rules() {
  d=$work/rules-$1
  mkdir -p "$d/scripts" "$d/docs" "$d/node_modules/.bin"
  cp "$T/rules.sh" "$T/rule-coverage.sh" "$d/scripts/"
  printf -- '- **BOOK-1** a rule\n' > "$d/docs/spec.md"
  cat > "$d/node_modules/.bin/vitest" <<'SH'
#!/bin/sh
# Vitest double: `vitest list --json=FILE`.
[ "$1" = list ] || { echo "vitest double: expected list, got $*" >&2; exit 97; }
case $2 in --json=*) file=${2#--json=} ;; *) echo "vitest double: no --json=FILE" >&2; exit 97 ;; esac
echo "[dotenv] injecting env (0) from .env"
echo "BOOK-1 noise on stdout that is not a test name"
printf '%b' "$VITEST_JSON" > "$file"
exit "$VITEST_STATUS"
SH
  chmod +x "$d/node_modules/.bin/vitest"
  status=0
  out=$(cd "$d" && VITEST_STATUS=$2 VITEST_JSON=$3 sh scripts/rules.sh 2>&1) || status=$?
}

rules valid_title 0 '[{"name":"bookings > BOOK-1: rejects an overlap","file":"test/a.test.ts"}]'
expect rules_valid_title 0 'rule-coverage: 1 rules, 1 covered'

rules listing_failed 1 '[]'
expect rules_listing_failed 1 'rules: vitest listing failed'

rules malformed_json 0 '[{"name": '
expect rules_malformed_json 1 'rules: vitest listing failed (output is not the expected JSON)'

rules not_an_array 0 '{"name":"BOOK-1"}'
expect rules_not_an_array 1 'not a JSON array' 'output is not the expected JSON'

rules entry_without_name 0 '[{"file":"test/a.test.ts"}]'
expect rules_entry_without_name 1 'an entry has no name' 'output is not the expected JSON'

rules id_only_in_suite_title 0 '[{"name":"BOOK-1 overlaps > rejects an overlap"}]'
expect rules_id_only_in_suite_title 1 'rule-coverage: 1 rules, 0 covered' 'BOOK-1 has no test named after it'

rules no_tests 0 '[]'
expect rules_no_tests 1 'no test names on standard input'

# --- secrets.sh ---

mkdir -p "$work/docker-bin"
cat > "$work/docker-bin/docker" <<'SH'
#!/bin/sh
# docker double: records the call, then fails the scan named in $DOCKER_FAIL.
printf '%s\n' "$*" >> "$DOCKER_LOG"
case " $* " in
  *" git --redact "*) [ "${DOCKER_FAIL:-}" != git ] || { echo "leaks found: 1" >&2; exit 1; } ;;
  *" dir --redact "*) [ "${DOCKER_FAIL:-}" != dir ] || { echo "leaks found: 1" >&2; exit 1; } ;;
esac
exit 0
SH
chmod +x "$work/docker-bin/docker"

IMAGE='ghcr.io/gitleaks/gitleaks:v8.30.1@sha256:0000000000000000000000000000000000000000000000000000000000000000'
g() { git -c user.name=test -c user.email=test@example.invalid -c commit.gpgsign=false -c init.defaultBranch=main "$@"; }

repo=$work/repo
mkdir -p "$repo/scripts" "$repo/tools/gitleaks"
cp "$T/secrets.sh" "$repo/scripts/secrets.sh"
cp "$T/gitleaks-worktree.toml" "$repo/scripts/gitleaks-worktree.toml"
printf 'FROM %s\n' "$IMAGE" > "$repo/tools/gitleaks/Dockerfile"
printf 'hello\n' > "$repo/README.md"
g -C "$repo" init -q
g -C "$repo" add -A
g -C "$repo" commit -q -m init
common=$(cd "$repo" && git rev-parse --path-format=absolute --git-common-dir)

# secrets DIR [ENV...]: runs secrets.sh in DIR with the docker double; sets
# $status, $out and $log (the recorded docker calls).
secrets() {
  dir=$1
  shift
  : > "$work/docker.log"
  status=0
  out=$(cd "$dir" && env PATH="$work/docker-bin:$PATH" DOCKER_LOG="$work/docker.log" "$@" sh scripts/secrets.sh 2>&1) || status=$?
  log=$(cat "$work/docker.log")
}

secrets "$repo"
expect secrets_both_scans 0
case $log in
  *"$IMAGE git --redact -v ."*"$IMAGE dir --redact -v --config scripts/gitleaks-worktree.toml ."*) pass secrets_both_scans_invoked ;;
  *) fail secrets_both_scans_invoked "docker calls: $log" ;;
esac
case $log in
  *"-v $repo:/repo:ro"* | *"-v $(cd "$repo" && pwd -P):/repo:ro"*) pass secrets_mounts_repo ;;
  *) fail secrets_mounts_repo "docker calls: $log" ;;
esac

secrets "$repo" DOCKER_FAIL=git
expect secrets_git_scan_fails 1 'leaks found'

secrets "$repo" DOCKER_FAIL=dir
expect secrets_dir_scan_fails 1 'leaks found'
case $log in
  *" git --redact "*) pass secrets_dir_fails_after_git ;;
  *) fail secrets_dir_fails_after_git "docker calls: $log" ;;
esac

# In a linked worktree .git is a file pointing at the main checkout's .git
# directory, which must be mounted too.
g -C "$repo" worktree add -q "$work/linked" -b linked
cp "$repo/scripts/secrets.sh" "$work/linked/scripts/secrets.sh"
secrets "$work/linked"
expect secrets_linked_worktree 0
case $log in
  *"-v $common:$common:ro"*" git --redact "*) pass secrets_linked_worktree_mounts_common_dir ;;
  *) fail secrets_linked_worktree_mounts_common_dir "common dir $common; docker calls: $log" ;;
esac

# Without Docker the gate fails; a missing tool is not a pass. PATH keeps only
# the tools the wrapper needs besides docker.
mkdir -p "$work/no-docker-bin"
for t in sed git id; do ln -s "$(command -v "$t")" "$work/no-docker-bin/$t"; done
status=0
out=$(cd "$repo" && PATH="$work/no-docker-bin" /bin/sh scripts/secrets.sh 2>&1) || status=$?
expect secrets_missing_docker 1 'secrets: docker not found'

d=$work/no-from
mkdir -p "$d/scripts" "$d/tools/gitleaks"
cp "$T/secrets.sh" "$d/scripts/secrets.sh"
printf '# no image\n' > "$d/tools/gitleaks/Dockerfile"
secrets "$d"
expect secrets_no_from_line 1 'secrets: no FROM line in tools/gitleaks/Dockerfile'

d=$work/not-a-repo
mkdir -p "$d/scripts" "$d/tools/gitleaks"
cp "$T/secrets.sh" "$d/scripts/secrets.sh"
printf 'FROM %s\n' "$IMAGE" > "$d/tools/gitleaks/Dockerfile"
secrets "$d" GIT_CEILING_DIRECTORIES="$work"
expect secrets_not_a_repo 1 'secrets: not a git repository'
[ -z "$log" ] || fail secrets_not_a_repo_runs_nothing "docker calls: $log"

if [ "$failures" -gt 0 ]; then
  echo "$failures failed"
  exit 1
fi
echo "all passed"
