#!/bin/sh
# Tests for the secrets gate, templates/secrets.sh in the TypeScript and Python
# skills (one script, two copies). Each case runs the shipped wrapper in a
# disposable Git repository and prints PASS or FAIL; exits 1 if any case failed.
#
# Nothing is downloaded and no real gitleaks runs. PATH holds only the tools
# the wrapper needs, plus these doubles:
#   - curl: records the URL in $CURL_LOG, then writes the test archive to the
#     -o file, writes other bytes ($CURL_MODE=corrupt) or fails ($CURL_MODE=fail);
#   - gitleaks, inside the test archive and, for the fallback cases, on PATH:
#     records its arguments in $GL_LOG with the name it was started under, and
#     fails the scan named in $GL_FAIL (git or dir);
#   - docker: records any call in $DOCKER_LOG; the gate must never call it.
# The pins file in each repository names release 9.9.9 with the checksum of
# the test archive. No real credentials are used.
# Needs git, tar and sha256sum or shasum; a missing one fails. Run from anywhere:
#   sh scripts/test-secrets.sh
set -eu

here=$(cd "$(dirname "$0")" && pwd)
root=$(cd "$here/.." && pwd)
T=$root/skills/better-code-typescript/templates
P=$root/skills/better-code-python/templates
work=$(mktemp -d "${TMPDIR:-/tmp}/test-secrets.XXXXXX")
work=$(cd "$work" && pwd -P)
trap 'rm -rf "$work"' EXIT
failures=0

pass() { echo "PASS $1"; }
fail() { echo "FAIL $1: $2"; failures=$((failures + 1)); }

for tool in git tar; do
  command -v "$tool" > /dev/null 2>&1 || { echo "test-secrets: $tool not found" >&2; exit 1; }
done
if command -v sha256sum > /dev/null 2>&1; then
  sum() { sha256sum "$1" | cut -d' ' -f1; }
elif command -v shasum > /dev/null 2>&1; then
  sum() { shasum -a 256 "$1" | cut -d' ' -f1; }
else
  echo "test-secrets: sha256sum or shasum not found" >&2
  exit 1
fi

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

# --- the shipped files ---

cmp -s "$T/secrets.sh" "$P/secrets.sh" && pass copies_identical \
  || fail copies_identical "the TypeScript and Python secrets.sh differ"
cmp -s "$T/gitleaks-checksums.txt" "$P/gitleaks-checksums.txt" && pass pins_identical \
  || fail pins_identical "the TypeScript and Python gitleaks-checksums.txt differ"
# Every line of the shipped pins file is a SHA-256 and an asset of one release.
bad=$(grep -cvE '^[0-9a-f]{64}  gitleaks_[0-9]+\.[0-9]+\.[0-9]+_[a-z0-9]+_[a-z0-9]+\.(tar\.gz|zip)$' "$T/gitleaks-checksums.txt" || true)
releases=$(sed 's/^[0-9a-f]*  gitleaks_\([0-9.]*\)_.*/\1/' "$T/gitleaks-checksums.txt" | sort -u | wc -l | tr -d ' ')
[ "$bad" -eq 0 ] && [ "$releases" -eq 1 ] && pass pins_well_formed \
  || fail pins_well_formed "$bad malformed lines, $releases releases"
for a in darwin_arm64.tar.gz darwin_x64.tar.gz linux_arm64.tar.gz linux_x64.tar.gz windows_x64.zip; do
  grep -q "_$a\$" "$T/gitleaks-checksums.txt" || fail pins_cover_platforms "no pin for $a"
done
# The eval fixtures carry the same script and pins as the skills ship.
for f in "$root"/evals/better-code-typescript/fixtures/* "$root"/evals/better-code-python/fixtures/*; do
  [ -d "$f/tools/gitleaks" ] || continue
  if cmp -s "$T/secrets.sh" "$f/scripts/secrets.sh" && cmp -s "$T/gitleaks-checksums.txt" "$f/tools/gitleaks/checksums.txt"; then
    pass "fixture_matches_${f##*/evals/}"
  else
    fail "fixture_matches_${f##*/evals/}" "scripts/secrets.sh or tools/gitleaks/checksums.txt differs from the template"
  fi
done
case $(cat "$T/secrets.sh") in
  *"docker run"* | *"command -v docker"*) fail script_has_no_docker "secrets.sh still calls docker" ;;
  *) pass script_has_no_docker ;;
esac

# --- doubles ---

mkdir -p "$work/bin" "$work/path-gitleaks" "$work/pack"
for t in sh sed head awk uname git mkdir rm tar gzip chmod mv cut cat cp sha256sum shasum; do
  p=$(command -v "$t" 2> /dev/null) || continue
  ln -s "$p" "$work/bin/$t"
done

cat > "$work/pack/gitleaks" <<'SH'
#!/bin/sh
# gitleaks double: records how it was started and its arguments, then fails
# the scan named in $GL_FAIL.
printf '%s %s\n' "$0" "$*" >> "$GL_LOG"
[ "${1:-}" != version ] || { echo 7.7.7; exit 0; }
[ "${GL_FAIL:-}" != "${1:-}" ] || { echo "leaks found: 1" >&2; exit 1; }
exit 0
SH
chmod +x "$work/pack/gitleaks"
cp "$work/pack/gitleaks" "$work/path-gitleaks/gitleaks"
(cd "$work/pack" && tar -czf "$work/archive.tar.gz" gitleaks)
hash=$(sum "$work/archive.tar.gz")

cat > "$work/bin/curl" <<'SH'
#!/bin/sh
# curl double: the URL is the last argument, the output file follows -o.
out=
url=
while [ $# -gt 0 ]; do
  case $1 in -o) out=$2; shift ;; esac
  url=$1
  shift
done
printf '%s\n' "$url" >> "$CURL_LOG"
case ${CURL_MODE:-ok} in
  fail) echo "curl: (6) Could not resolve host" >&2; exit 6 ;;
  corrupt) printf 'not the release\n' > "$out" ;;
  *) cp "$CURL_ARCHIVE" "$out" ;;
esac
SH
cat > "$work/bin/docker" <<'SH'
#!/bin/sh
printf '%s\n' "$*" >> "$DOCKER_LOG"
exit 1
SH
chmod +x "$work/bin/curl" "$work/bin/docker"

g() { git -c user.name=test -c user.email=test@example.invalid -c commit.gpgsign=false -c init.defaultBranch=main "$@"; }

# pins FILE: a pins file for release 9.9.9 whose every asset has the test
# archive's checksum, so the case runs the same on any machine.
pins() {
  for a in darwin_arm64 darwin_x64 linux_arm64 linux_armv6 linux_armv7 linux_x32 linux_x64; do
    printf '%s  gitleaks_9.9.9_%s.tar.gz\n' "$hash" "$a"
  done > "$1"
}

# project DIR: a committed repository holding the gate and its pins.
project() {
  mkdir -p "$1/scripts" "$1/tools/gitleaks"
  cp "$T/secrets.sh" "$1/scripts/secrets.sh"
  cp "$T/gitleaks-worktree.toml" "$1/scripts/gitleaks-worktree.toml"
  pins "$1/tools/gitleaks/checksums.txt"
  printf 'hello\n' > "$1/README.md"
  g -C "$1" init -q
  g -C "$1" add -A
  g -C "$1" commit -q -m init
}

# secrets DIR [ENV...]: runs secrets.sh in DIR on the doubles with CI unset;
# sets $status, $out, $curls (URLs fetched), $log (gitleaks calls) and
# $dockers (every docker call so far). The default cache is $work/cache.
: > "$work/docker.log"
secrets() {
  dir=$1
  shift
  : > "$work/curl.log"
  : > "$work/gl.log"
  status=0
  out=$(cd "$dir" && env -u CI PATH="$work/bin" HOME="$work/home" GITLEAKS_CACHE="$work/cache" \
    CURL_LOG="$work/curl.log" CURL_ARCHIVE="$work/archive.tar.gz" GL_LOG="$work/gl.log" \
    DOCKER_LOG="$work/docker.log" "$@" "$work/bin/sh" scripts/secrets.sh 2>&1) || status=$?
  curls=$(cat "$work/curl.log")
  log=$(cat "$work/gl.log")
  dockers=$(cat "$work/docker.log")
}

repo=$work/repo
project "$repo"

# --- the pinned release ---

secrets "$repo"
expect first_run_passes 0
case $curls in
  "https://github.com/gitleaks/gitleaks/releases/download/v9.9.9/gitleaks_9.9.9_"*) pass first_run_downloads_pinned_release ;;
  *) fail first_run_downloads_pinned_release "curl calls: $curls" ;;
esac
case $log in
  "$work/cache/"*" git --redact -v ."*"$work/cache/"*" dir --redact -v --config scripts/gitleaks-worktree.toml ."*) pass both_scans_run_from_cache ;;
  *) fail both_scans_run_from_cache "gitleaks calls: $log" ;;
esac
[ -z "$(find "$work/cache" -name 'download.*')" ] && pass no_download_left_behind \
  || fail no_download_left_behind "$(find "$work/cache")"

secrets "$repo" CURL_MODE=fail
expect cached_run_passes 0
[ -z "$curls" ] && pass cached_run_downloads_nothing || fail cached_run_downloads_nothing "curl calls: $curls"

secrets "$repo" GITLEAKS_BASE_URL=https://mirror.example.invalid/gitleaks GITLEAKS_CACHE="$work/cache-mirror"
expect mirror_run_passes 0
case $curls in
  "https://mirror.example.invalid/gitleaks/v9.9.9/gitleaks_9.9.9_"*) pass mirror_url_used ;;
  *) fail mirror_url_used "curl calls: $curls" ;;
esac

secrets "$repo" GL_FAIL=git
expect git_scan_fails 1 'leaks found'
case $log in
  *" dir --redact "*) fail git_failure_stops_the_gate "gitleaks calls: $log" ;;
  *) pass git_failure_stops_the_gate ;;
esac

secrets "$repo" GL_FAIL=dir
expect dir_scan_fails 1 'leaks found'
case $log in
  *" git --redact "*" dir --redact "*) pass dir_fails_after_git ;;
  *) fail dir_fails_after_git "gitleaks calls: $log" ;;
esac

# In a linked worktree .git is a file pointing at the main checkout.
g -C "$repo" worktree add -q "$work/linked" -b linked
secrets "$work/linked"
expect linked_worktree 0
case $log in
  *" git --redact -v ."*" dir --redact "*) pass linked_worktree_both_scans ;;
  *) fail linked_worktree_both_scans "gitleaks calls: $log" ;;
esac

# --- a download that does not match its pin ---

# It fails even with a gitleaks on PATH: a mismatch is never a reason to fall
# back. Nothing is run and nothing is kept.
secrets "$repo" CURL_MODE=corrupt GITLEAKS_CACHE="$work/cache-bad" PATH="$work/bin:$work/path-gitleaks"
expect checksum_mismatch_fails 1 'secrets: checksum mismatch for gitleaks_9.9.9_' 'tools/gitleaks/checksums.txt has'
[ -z "$log" ] && pass checksum_mismatch_runs_nothing || fail checksum_mismatch_runs_nothing "gitleaks calls: $log"
[ -z "$(find "$work/cache-bad" -type f)" ] && pass checksum_mismatch_keeps_nothing \
  || fail checksum_mismatch_keeps_nothing "$(find "$work/cache-bad" -type f)"

# --- the release cannot be fetched ---

secrets "$repo" CURL_MODE=fail GITLEAKS_CACHE="$work/cache-off" PATH="$work/bin:$work/path-gitleaks"
expect offline_uses_installed 0 'using the gitleaks on PATH (7.7.7), not the pinned 9.9.9' 'download of gitleaks_9.9.9_'
case $log in
  *"gitleaks git --redact -v ."*"gitleaks dir --redact -v --config scripts/gitleaks-worktree.toml ."*) pass offline_installed_both_scans ;;
  *) fail offline_installed_both_scans "gitleaks calls: $log" ;;
esac

secrets "$repo" CURL_MODE=fail GITLEAKS_CACHE="$work/cache-off" PATH="$work/bin:$work/path-gitleaks" GL_FAIL=dir
expect offline_installed_still_fails_on_leak 1 'leaks found'

secrets "$repo" CURL_MODE=fail GITLEAKS_CACHE="$work/cache-off"
expect offline_no_tool_not_run 0 'secrets: not run: download of gitleaks_9.9.9_' 'no gitleaks on PATH'
[ -z "$log" ] && pass offline_no_tool_runs_nothing || fail offline_no_tool_runs_nothing "gitleaks calls: $log"

# A check command that lists skipped gates (TypeScript's check.sh) names a
# file in CHECK_NOT_RUN: the gate writes its name there when it is not run,
# and nothing when it ran or failed.
: > "$work/not-run"
secrets "$repo" CURL_MODE=fail GITLEAKS_CACHE="$work/cache-off" CHECK_NOT_RUN="$work/not-run"
if [ "$status" -eq 0 ] && [ "$(cat "$work/not-run")" = secrets ]; then pass not_run_tells_check; else fail not_run_tells_check "exit $status, file: $(cat "$work/not-run")"; fi
: > "$work/not-run"
secrets "$repo" CURL_MODE=fail GITLEAKS_CACHE="$work/cache-off" CI=true CHECK_NOT_RUN="$work/not-run"
if [ "$status" -eq 1 ] && [ ! -s "$work/not-run" ]; then pass ci_failure_is_not_a_skip; else fail ci_failure_is_not_a_skip "exit $status, file: $(cat "$work/not-run")"; fi
secrets "$repo" CHECK_NOT_RUN="$work/not-run"
if [ "$status" -eq 0 ] && [ ! -s "$work/not-run" ]; then pass a_run_is_not_a_skip; else fail a_run_is_not_a_skip "exit $status, file: $(cat "$work/not-run"); output: $out"; fi

secrets "$repo" CURL_MODE=fail GITLEAKS_CACHE="$work/cache-off" CI=true
expect offline_no_tool_fails_in_ci 1 'In CI this gate does not skip'

# A platform with no pinned asset is the same as a failed download.
d=$work/no-platform
project "$d"
printf '%s  gitleaks_9.9.9_plan9_mips.tar.gz\n' "$hash" > "$d/tools/gitleaks/checksums.txt"
secrets "$d" GITLEAKS_CACHE="$work/cache-plat"
expect no_platform_pin_not_run 0 'secrets: not run: no pinned release for this platform'
[ -z "$curls" ] && pass no_platform_pin_downloads_nothing || fail no_platform_pin_downloads_nothing "curl calls: $curls"
secrets "$d" GITLEAKS_CACHE="$work/cache-plat" CI=true
expect no_platform_pin_fails_in_ci 1 'In CI this gate does not skip'

# --- a broken setup fails ---

d=$work/no-pins
project "$d"
rm "$d/tools/gitleaks/checksums.txt"
secrets "$d"
expect missing_pins_file 1 'secrets: tools/gitleaks/checksums.txt is missing'

d=$work/empty-pins
project "$d"
printf '# nothing pinned\n' > "$d/tools/gitleaks/checksums.txt"
secrets "$d"
expect pins_name_no_release 1 'secrets: no gitleaks release named in tools/gitleaks/checksums.txt'

d=$work/not-a-repo
mkdir -p "$d/scripts" "$d/tools/gitleaks"
cp "$T/secrets.sh" "$d/scripts/secrets.sh"
pins "$d/tools/gitleaks/checksums.txt"
secrets "$d" GIT_CEILING_DIRECTORIES="$work"
expect not_a_repo 1 'secrets: not a git repository'
[ -z "$log" ] && pass not_a_repo_runs_nothing || fail not_a_repo_runs_nothing "gitleaks calls: $log"

# Docker was never called in any case above: the log is kept across runs.
[ -x "$work/bin/docker" ] && [ -z "$dockers" ] && pass docker_never_called \
  || fail docker_never_called "docker calls: $dockers"

if [ "$failures" -ne 0 ]; then
  echo "$failures failed"
  exit 1
fi
echo "all passed"
