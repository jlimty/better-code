#!/bin/sh
# Tests for skills/better-code-typescript/templates/rules.sh, secrets.sh and
# audit-signatures.sh. Each case runs the shipped wrapper in a fresh directory
# and prints PASS or FAIL; exits 1 if any case failed.
#
#   - rules.sh runs with a Vitest double at node_modules/.bin/vitest that
#     prints noise to stdout, writes $VITEST_JSON (printf format) to the
#     --json=FILE it is given, and exits $VITEST_STATUS. The real
#     rule-coverage.sh reads the names.
#   - secrets.sh runs in a disposable Git repository (and a linked worktree of
#     it) with a `docker` double on PATH that records each call and fails the
#     scan named in $DOCKER_FAIL (git or dir). No real credentials are used.
#   - audit-signatures.sh runs with an `npm` double on PATH that records each
#     call and prints npm's output for a verified run, a missing key
#     (EMISSINGSIGNATUREKEY), an invalid signature, an expired key or a
#     network error, in the order given. No registry is contacted.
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

# --- audit-signatures.sh ---

# An npm double on PATH: each call records its arguments in $NPM_LOG (with
# "fresh-cache" when it was given a --cache folder that is empty or absent),
# then acts as the next word of $NPM_RUNS: pass, missing (npm 10's
# EMISSINGSIGNATUREKEY for a registry signature), attest (npm 10.9.9's for
# attestations, as seen on a hosted runner), missing9 (npm 9's), invalid,
# expired or offline.
# The error lines follow npm's own output (lib/utils/display.js and pacote's
# registry.js in npm 10.9).
mkdir -p "$work/npm-bin"
cat > "$work/npm-bin/npm" <<'SH'
#!/bin/sh
[ "$1 $2" = "audit signatures" ] || { echo "npm double: expected audit signatures, got $*" >&2; exit 97; }
n=$(($(wc -l < "$NPM_LOG") + 1))
note=
if [ "${3:-}" = --cache ]; then
  [ -n "$(ls -A "$4" 2> /dev/null)" ] || note=" fresh-cache"
fi
printf '%s%s\n' "$*" "$note" >> "$NPM_LOG"
run=$(printf '%s\n' $NPM_RUNS | sed -n "${n}p")
key='SHA256:DhQ8wR5APBvFHLF/+Tc+AYvPOdTpcIDqOhxsBHRwC7U'
case $run in
  pass)
    echo "audited 412 packages in 3s"
    echo "412 packages have verified registry signatures" ;;
  missing|missing9)
    p='npm error'; [ "$run" = missing ] || p='npm ERR!'
    echo "$p code EMISSINGSIGNATUREKEY" >&2
    echo "$p @rollup/plugin-json@6.2.0 has a registry signature with keyid: $key but no corresponding public key can be found" >&2
    exit 1 ;;
  attest)
    echo "npm error code EMISSINGSIGNATUREKEY" >&2
    echo "npm error @rollup/plugin-json@6.2.0 has attestations but no corresponding public key(s) can be found" >&2
    exit 1 ;;
  invalid)
    echo "audited 412 packages in 3s"
    echo "1 package has an invalid registry signature:"
    echo "left-pad@1.3.0 (https://registry.npmjs.org/)"
    exit 1 ;;
  expired)
    echo "npm error code EEXPIREDSIGNATUREKEY" >&2
    echo "npm error left-pad@1.3.0 has a registry signature with keyid: $key but the corresponding public key has expired 2025-01-29T00:00:00.000Z" >&2
    exit 1 ;;
  offline)
    echo "npm error code ENOTFOUND" >&2
    echo "npm error EMISSINGSIGNATUREKEY is not this error" >&2
    exit 7 ;;
  *) echo "npm double: no run $n in '$NPM_RUNS'" >&2; exit 98 ;;
esac
SH
chmod +x "$work/npm-bin/npm"

# signatures NAME RUNS...: runs audit-signatures.sh in a fresh project with the
# npm double acting out RUNS; sets $status, $out and $log (the npm calls).
signatures() {
  d=$work/sig-$1
  shift
  mkdir -p "$d/scripts"
  cp "$T/audit-signatures.sh" "$d/scripts/audit-signatures.sh"
  : > "$work/npm.log"
  status=0
  out=$(cd "$d" && env PATH="$work/npm-bin:$PATH" NPM_LOG="$work/npm.log" NPM_RUNS="$*" sh scripts/audit-signatures.sh 2>&1) || status=$?
  log=$(cat "$work/npm.log")
}

# calls CASE N: the npm double ran exactly N times.
calls() {
  got=$(printf '%s\n' "$log" | grep -c . || true)
  if [ "$got" -eq "$2" ]; then pass "$1"; else fail "$1" "npm ran $got times, want $2: $log"; fi
}

signatures verified pass
expect signatures_verified 0 '412 packages have verified registry signatures'
calls signatures_verified_runs_once 1

signatures invalid invalid
expect signatures_invalid_fails 1 'invalid registry signature' 'left-pad@1.3.0'
calls signatures_invalid_not_retried 1

signatures expired expired
expect signatures_expired_fails 1 'EEXPIREDSIGNATUREKEY'
calls signatures_expired_not_retried 1

# Other failures keep npm's exit status; the key code in a message line is not
# npm's error code, so it starts no retry.
signatures offline offline
expect signatures_other_error_keeps_status 7 'ENOTFOUND'
calls signatures_other_error_not_retried 1

signatures missing_then_pass missing pass
expect signatures_missing_key_retried 0 '@rollup/plugin-json@6.2.0 has a registry signature' \
  'retrying once with an empty npm cache' '412 packages have verified registry signatures' \
  'the retry (a full npm audit signatures) passed'
calls signatures_missing_key_retried_once 2
case $log in
  "audit signatures"*"audit signatures --cache "*" fresh-cache") pass signatures_retry_uses_empty_cache ;;
  *) fail signatures_retry_uses_empty_cache "npm calls: $log" ;;
esac

signatures attest_then_pass attest pass
expect signatures_attestation_missing_key_retried 0 \
  'npm error code EMISSINGSIGNATUREKEY' \
  'npm error @rollup/plugin-json@6.2.0 has attestations but no corresponding public key(s) can be found' \
  'retrying once with an empty npm cache' 'the retry (a full npm audit signatures) passed'
calls signatures_attestation_missing_key_retried_once 2

signatures attest_twice attest attest
expect signatures_attestation_missing_key_twice_fails 1 \
  'has attestations but no corresponding public key(s) can be found' 'failed twice' 'npm/cli#10300'
calls signatures_attestation_missing_key_retried_only_once 2

signatures missing_twice missing missing
expect signatures_missing_key_twice_fails 1 'signature verification failed twice' 'The gate stays failed'
calls signatures_missing_key_retried_only_once 2

signatures missing_then_invalid missing invalid
expect signatures_retry_invalid_fails 1 'invalid registry signature' 'failed twice'

signatures npm9_missing missing9 pass
expect signatures_npm9_missing_key_retried 0 'the retry (a full npm audit signatures) passed'
calls signatures_npm9_missing_key_retried_once 2

# Without npm the gate fails; a missing tool is not a pass.
mkdir -p "$work/no-npm-bin"
for t in mktemp rm cat grep; do ln -s "$(command -v "$t")" "$work/no-npm-bin/$t"; done
status=0
out=$(cd "$work/sig-verified" && PATH="$work/no-npm-bin" /bin/sh scripts/audit-signatures.sh 2>&1) || status=$?
if [ "$status" -ne 0 ]; then pass signatures_missing_npm; else fail signatures_missing_npm "exit 0; output: $out"; fi

# The reference audit script keeps both advisory audits ahead of the
# signature check, which goes through the wrapper.
ref=$root/skills/better-code-typescript/references/typescript.md
want='"audit": "npm audit --omit=dev --audit-level=moderate && npm audit --audit-level=high && sh scripts/audit-signatures.sh"'
if grep -qF "$want" "$ref"; then pass reference_audit_script; else fail reference_audit_script "$ref lacks $want"; fi

# Both fixtures carry the shipped script and run it from their audit script.
for fx in booking ci-service; do
  dir=$root/evals/better-code-typescript/fixtures/$fx
  if cmp -s "$root/skills/better-code-typescript/templates/audit-signatures.sh" "$dir/scripts/audit-signatures.sh" && grep -qF "$want" "$dir/package.json"; then
    pass "fixture_audit_script_$fx"
  else
    fail "fixture_audit_script_$fx" "$dir: scripts/audit-signatures.sh differs from the template, or package.json lacks $want"
  fi
done

if [ "$failures" -gt 0 ]; then
  echo "$failures failed"
  exit 1
fi
echo "all passed"
