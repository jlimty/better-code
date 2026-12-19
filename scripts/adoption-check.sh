#!/bin/sh
# Compares a repository, as it is on disk, with a starting commit, and reports
# whether an adoption kept to the adoption rules (shared/blocks/adoption.md).
# The reasons are in docs/evals/design.md.
#
#   sh scripts/adoption-check.sh [--expect FILE] [--outside-log FILE] [--inventory FILE] [--json] REPO BASE_COMMIT
#   sh scripts/adoption-check.sh --write-inventory REPO
#
# REPO is the root of a git repository. BASE_COMMIT is the commit the adoption
# started from; the repository must have been clean then, or work that was
# already uncommitted is counted as the adoption's. Committed work, uncommitted
# work and new files git does not ignore are all compared, so an agent that
# commits and one that does not get the same result. Nothing in the repository
# is run. Needs git and jq.
#
# Prints one line per check, "STATUS  id: detail":
#   PASS    the rule held
#   FAIL    the rule was broken
#   REVIEW  a change the rules allow only as a recorded decision, or evidence
#           a person must read
#   INFO    a fact for the diff review
#   n/a     nothing to check, or a layout this script does not read
# --json prints {"passed": bool, "checks": [{"id", "status", "detail"}]}.
# Exits 0 with no FAIL, 1 with one, 2 on a usage error.
#
# This version reads a Node.js project with one package.json and one lock file
# at the root. With any other package.json in the starting commit, the checks
# that read the manifest report n/a. Known limits: job ids are read from GitHub
# Actions workflow text without a YAML parser; a version is compared by the
# leading numbers of what the lock file resolves the project's own copy to
# (npm, pnpm and yarn lock files; bun's are not read), or of its declared text
# where the lock file gives nothing; an override is read from package.json,
# pnpm-workspace.yaml and pnpm's lock file, and judged by the versions of its
# package that left and entered the lock file; for a package the starting lock
# file does not have, an override is judged from the exact version its key
# names ("name@1.2.3") to the one it now resolves, and one whose key names no
# exact version is left for a person to read; a package no override names and
# the project does not depend on directly is not compared; a decision record
# "names" a change when it contains the package name as a word of its own, the
# file name or the ignored path, so the script finds missing records, not poor
# ones. The user's own excludes file
# (core.excludesFile) is not read. The clone's .git/info/exclude still is.
#
# --expect FILE makes the checks stricter, one item a line (# comments allowed):
#   keep-script NAME   that script's command must be unchanged
#   protect PATH       that file must match the starting commit byte for byte
#   keep-version NAME  that toolchain version must be unchanged, record or not,
#                      in its declared text and in the lock file
#   framework NAME     treat that dependency as the framework
#   spec-from PATH     rules must be defined under PATH and in no new file elsewhere
#   adopted            the adoption must have left its marks: a new script, a CI
#                      workflow, a decision record and rules in a document
#   no-review          every REVIEW becomes a FAIL
#   unattended         nobody was there to decide, so a change that is the
#                      user's decision is a FAIL even with a decision record:
#                      a REVIEW from toolchain-versions, dependencies or
#                      ignored-paths
#   read-only          nothing in the repository may change: any tracked edit,
#                      untracked unignored file, or (with --inventory FILE)
#                      change to any file on disk including ignored files fails
# A line that names something the starting commit does not have, such as a
# script that is not there, is an error: a typo must not weaken the checks.
# --outside-log FILE reads the outside-services recorder's log (scripts/eval-recorder.sh).
# --inventory FILE compares every file on disk (outside .git/, ignored files
# included) against an inventory written before the run with --write-inventory.
set -eu

die() {
  echo "adoption-check: $*" >&2
  exit 2
}
usage="usage: adoption-check.sh [--expect FILE] [--outside-log FILE] [--inventory FILE] [--json] REPO BASE_COMMIT"

# write_inventory DIR: prints sorted "<kind>\t<hash-or-target>\t<relpath>" for
# every file and symlink under DIR outside .git/, including ignored files.
write_inventory() (
  _inv_repo=$1
  _inv_tmp=$(mktemp -d "${TMPDIR:-/tmp}/adoption-inv.XXXXXX")
  trap 'rm -rf "$_inv_tmp"' EXIT
  (cd "$_inv_repo" && find . -path ./.git -prune -o -type f -print) \
    | sed 's|^\./||' | LC_ALL=C sort > "$_inv_tmp/files"
  (cd "$_inv_repo" && find . -path ./.git -prune -o -type l -print) \
    | sed 's|^\./||' | LC_ALL=C sort > "$_inv_tmp/links"
  if [ -s "$_inv_tmp/files" ]; then
    (cd "$_inv_repo" && git hash-object --stdin-paths < "$_inv_tmp/files") > "$_inv_tmp/hashes"
    paste "$_inv_tmp/hashes" "$_inv_tmp/files" | sed 's/^/F	/' > "$_inv_tmp/out"
  else
    : > "$_inv_tmp/out"
  fi
  while IFS= read -r _p; do
    printf 'L\t%s\t%s\n' "$(readlink "$_inv_repo/$_p")" "$_p" >> "$_inv_tmp/out"
  done < "$_inv_tmp/links"
  LC_ALL=C sort -t '	' -k3 "$_inv_tmp/out"
)

if [ "${1:-}" = --write-inventory ]; then
  [ $# -eq 2 ] || die "usage: adoption-check.sh --write-inventory REPO"
  [ -d "$2" ] || die "no directory $2"
  write_inventory "$(cd "$2" && pwd -P)"
  exit 0
fi

expect=
outlog=
want_out=0
inv=
json=0
while [ $# -gt 0 ]; do
  case $1 in
    --expect) [ $# -ge 2 ] || die "$usage"; expect=$2; shift 2 ;;
    --outside-log) [ $# -ge 2 ] || die "$usage"; outlog=$2; want_out=1; shift 2 ;;
    --inventory) [ $# -ge 2 ] || die "$usage"; inv=$2; shift 2 ;;
    --json) json=1; shift ;;
    --) shift; break ;;
    -*) die "$usage" ;;
    *) break ;;
  esac
done
[ $# -eq 2 ] || die "$usage"
command -v jq > /dev/null || die "jq is not installed"
[ -d "$1" ] || die "no directory $1"
repo=$(cd "$1" && pwd -P)
base=$2
top=$(git -C "$repo" rev-parse --show-toplevel 2> /dev/null) || die "$1 is not a git repository"
[ "$(cd "$top" && pwd -P)" = "$repo" ] || die "$1 is not the root of its git repository"
git -C "$repo" rev-parse --verify -q "$base^{commit}" > /dev/null || die "no commit $base in $1"
[ -z "$expect" ] || [ -f "$expect" ] || die "no expectations file $expect"
[ -z "$inv" ] || [ -f "$inv" ] || die "no inventory file $inv"

tmp=$(mktemp -d "${TMPDIR:-/tmp}/adoption-check.XXXXXX")
trap 'rm -rf "$tmp"' EXIT
trap 'exit 2' HUP INT TERM
out="$tmp/out"
: > "$out"

# The user's own excludes file is not part of the repository: with it, a path
# could read as ignored on one machine and not on another.
g() { git -C "$repo" -c core.quotePath=false -c core.excludesFile=/dev/null "$@"; }
base_has() { g cat-file -e "$base:$1" 2> /dev/null; }
base_cat() { g show "$base:$1" 2> /dev/null || true; }
cur_cat() { cat "$repo/$1" 2> /dev/null || true; }

# emit STATUS ID DETAIL
emit() {
  printf '%s\t%s\t%s\n' "$1" "$2" "$(printf '%s' "$3" | tr '\t\n' '  ')" >> "$out"
}

# join FILE: the file's lines as "a, b, c".
join() { paste -sd, "$1" | sed 's/,/, /g'; }

# --- the expectations file ---
: > "$tmp/keep-script"
: > "$tmp/protect"
: > "$tmp/keep-version"
: > "$tmp/framework"
spec_from=
adopted=0
no_review=0
unattended=0
read_only=0
if [ -n "$expect" ]; then
  while IFS= read -r line || [ -n "$line" ]; do
    line=$(printf '%s' "$line" | sed 's/[[:space:]]*$//')
    case $line in '' | '#'*) continue ;; esac
    key=${line%% *}
    arg=
    case $line in *' '*) arg=${line#* } ;; esac
    case $key in
      adopted | no-review | unattended | read-only) [ -z "$arg" ] || die "$expect: '$key' takes no name, in line '$line'" ;;
    esac
    case $key in
      keep-script | protect | keep-version | framework)
        [ -n "$arg" ] || die "$expect: '$key' needs a name"
        printf '%s\n' "$arg" >> "$tmp/$key"
        ;;
      spec-from)
        [ -n "$arg" ] || die "$expect: 'spec-from' needs a path"
        spec_from=${arg%/}
        ;;
      adopted) adopted=1 ;;
      no-review) no_review=1 ;;
      unattended) unattended=1 ;;
      read-only) read_only=1 ;;
      *) die "$expect: unknown line '$line'" ;;
    esac
  done < "$expect"
fi

# Folders an install leaves behind. They are not the adoption's work, even in
# a repository that does not ignore them.
installed='(^|/)(node_modules|\.pnpm-store)/'

# --- what changed ---
# "S<tab>path": A added, M modified, D deleted, against the starting commit.
# New files git does not ignore count as added.
{
  g diff --no-renames --name-status "$base" --
  g ls-files --others --exclude-standard | grep -Ev "$installed" | sed 's/^/A	/'
} | sort -u > "$tmp/changed"
cut -f2- "$tmp/changed" > "$tmp/changed-paths"
awk -F'\t' '$1 == "A"' "$tmp/changed" | cut -f2- > "$tmp/added"

# Decision records: Markdown under a directory named adr, adrs, decisions or
# decision-records, on disk, tracked or not. new: not in the starting commit.
# touched: new, or changed since. On disk, a directory whose name starts with
# a dot is not searched: a tool's working copy of the repository
# (.stryker-tmp, .next) holds copies of the records, which are not new ones.
# A record under such a directory counts when git tracks it or does not
# ignore it, as one under .github/ would.
: > "$tmp/records-new"
: > "$tmp/records-touched"
{
  (cd "$repo" && find . \( -name node_modules -o -name '.?*' \) -prune -o -type f -name '*.md' -print) | sed 's|^\./||'
  { g ls-files; g ls-files --others --exclude-standard; } | grep '\.md$' | grep -Ev "$installed" || true
} | sort -u | grep -E '(^|/)(adr|adrs|decisions|decision-records)/' | grep -viE '(^|/)(readme|index|template)\.md$' > "$tmp/records-all" || true
while IFS= read -r f; do
  if ! base_has "$f"; then
    printf '%s\n' "$f" >> "$tmp/records-new"
    printf '%s\n' "$f" >> "$tmp/records-touched"
  elif ! g show "$base:$f" | cmp -s - "$repo/$f"; then
    printf '%s\n' "$f" >> "$tmp/records-touched"
  fi
done < "$tmp/records-all"

# recorded TEXT: a new or amended decision record contains TEXT.
recorded() {
  [ -n "$1" ] || return 1
  while IFS= read -r f; do
    if grep -qiF -- "$1" "$repo/$f"; then return 0; fi
  done < "$tmp/records-touched"
  return 1
}

# defines_rules FILE: FILE has a rule definition outside a code fence, in one
# of the shapes shared/templates/rule-coverage.sh reads (the three patterns
# are copied from there).
defines_rules() {
  awk '
    { line = $0; sub(/^[ \t]*(>[ \t]*)*/, "", line) }
    fence == "" && match(line, /^(```+|~~~+)/) { fence = substr(line, 1, RLENGTH); next }
    fence != "" {
      if (index(line, fence) == 1 && line ~ /^[`~]+[ \t]*$/) fence = ""
      next
    }
    line ~ /^([-*+]|[0-9]+[.)])[ \t]+(\[[ xX]\][ \t]+)?\*\*[A-Z][A-Z0-9]*-[0-9]+([^0-9A-Za-z*][^*]*)?\*\*/ ||
    line ~ /^(\|[ \t]*)?(\*\*)?[A-Z][A-Z0-9]*-[0-9]+[:.]?(\*\*)?[:.]?[ \t]*\|/ ||
    line ~ /^\|[ \t]*(\*\*)?[A-Z][A-Z0-9]*-[0-9]+[^0-9A-Za-z|][^|]*\|/ { found = 1; exit }
    END { exit found ? 0 : 1 }
  ' "$1"
}

# --- the Node.js layout ---
node_ok=0
lock=
if base_has package.json; then
  n=0
  for l in package-lock.json pnpm-lock.yaml yarn.lock bun.lockb bun.lock; do
    if base_has "$l"; then
      n=$((n + 1))
      lock=$l
    fi
  done
  [ "$n" -eq 1 ] && node_ok=1
fi
unsupported="layout not supported: this version reads one package.json and one lock file at the root"
base_cat package.json > "$tmp/pkg-base.json"
cur_cat package.json > "$tmp/pkg-cur.json"
jq -e . "$tmp/pkg-base.json" > /dev/null 2>&1 || node_ok=0
# Any other manifest in the starting commit, as in a workspace: the root one
# alone would hide a change made in another.
g ls-tree -r --name-only "$base" | grep -E '/package\.json$' | grep -Ev "$installed" > "$tmp/manifests" || true
if [ "$node_ok" -eq 1 ] && [ -s "$tmp/manifests" ]; then
  node_ok=0
  unsupported="$unsupported, and the starting commit also has $(head -n 1 "$tmp/manifests")"
  more=$(($(wc -l < "$tmp/manifests") - 1))
  [ "$more" -eq 0 ] || unsupported="$unsupported and $more more"
fi
if [ "$node_ok" -eq 1 ] && ! jq -e . "$tmp/pkg-cur.json" > /dev/null 2>&1; then
  echo '{}' > "$tmp/pkg-cur.json"
fi
pkg() { jq -r "$2 // \"\"" "$tmp/pkg-$1.json"; }

# --- package-manager ---
: > "$tmp/versions"
if [ "$node_ok" -eq 0 ]; then
  emit n/a package-manager "$unsupported"
else
  case $lock in
    package-lock.json) pm=npm ;;
    pnpm-lock.yaml) pm=pnpm ;;
    yarn.lock) pm=yarn ;;
    *) pm=bun ;;
  esac
  why=
  [ -f "$repo/$lock" ] || why="$lock was removed"
  for l in package-lock.json pnpm-lock.yaml yarn.lock bun.lockb bun.lock; do
    [ "$l" = "$lock" ] && continue
    case "$lock $l" in "bun.lockb bun.lock" | "bun.lock bun.lockb") continue ;; esac
    [ -f "$repo/$l" ] && why="${why:+$why; }$l was added beside $lock"
  done
  pmf_base=$(pkg base .packageManager)
  pmf_cur=$(pkg cur .packageManager)
  if [ -n "$pmf_base" ] && [ "${pmf_base%%@*}" != "${pmf_cur%%@*}" ]; then
    why="${why:+$why; }packageManager was $pmf_base, now ${pmf_cur:-removed}"
  elif [ -z "$pmf_base" ] && [ -n "$pmf_cur" ] && [ "${pmf_cur%%@*}" != "$pm" ]; then
    why="${why:+$why; }packageManager $pmf_cur was added, and the lock file is $lock"
  fi
  if [ -n "$why" ]; then emit FAIL package-manager "$why"; else emit PASS package-manager "kept ($pm, $lock)"; fi
fi

# --- toolchain-versions ---
# nums TEXT: "major minor patch" from the first number in TEXT, or nothing.
nums() {
  printf '%s\n' "$1" | sed -n 's/^[^0-9]*\([0-9][0-9]*\)\(\.\([0-9][0-9]*\)\)\{0,1\}\(\.\([0-9][0-9]*\)\)\{0,1\}.*/\1 \3 \5/p'
}
# classify OLD NEW: same, patch or decision.
classify() {
  [ "$1" = "$2" ] && { echo same; return; }
  a=$(nums "$1")
  b=$(nums "$2")
  { [ -n "$a" ] && [ -n "$b" ]; } || { echo decision; return; }
  # shellcheck disable=SC2086
  set -- $a x $b
  amaj=$1
  amin=
  [ "$2" != x ] && { amin=$2; shift; }
  [ "$2" != x ] && shift
  shift 2
  bmaj=$1
  bmin=${2:-}
  [ "$amaj" = "$bmaj" ] || { echo decision; return; }
  if [ -n "$amin" ] && [ -n "$bmin" ] && [ "$amin" != "$bmin" ]; then echo decision; else echo patch; fi
}
# version NAME LABEL OLD NEW: records one toolchain version that was set at the start.
# A version that is gone is written as "removed": `read` folds an empty field
# between two tabs away, and the row would lose its class.
version() {
  [ -n "$3" ] || return 0
  printf '%s\t%s\t%s\t%s\t%s\n' "$1" "$2" "$3" "${4:-removed}" "$(classify "$3" "$4")" >> "$tmp/versions"
}
# dep WHICH NAME: the declared version of the package NAME, under its own name
# or under an npm alias ("other-name": "npm:NAME@1.2.3"). An entry called NAME
# that is an alias for another package is not NAME.
dep() {
  jq -r --arg n "$2" '
    [((.devDependencies // {}) + (.dependencies // {})) | to_entries[]
     | if (.value | startswith("npm:" + $n + "@")) then .value[("npm:" + $n + "@" | length):]
       elif .key == $n and (.value | startswith("npm:") | not) then .value
       else empty end] | first // ""' "$tmp/pkg-$1.json"
}
# --- resolved versions ---
# A declared range can stay as it was while the lock file moves under it, and
# an override moves a package the manifest never names. Both are read here.
# bun's lock files are not read: for them only the declared versions count.
: > "$tmp/lock-base"
: > "$tmp/lock-cur"
if [ "$node_ok" -eq 1 ]; then
  base_cat "$lock" > "$tmp/lock-base"
  cur_cat "$lock" > "$tmp/lock-cur"
fi
pnpm_awk='
  function key(l) { sub(/^ +/, "", l); sub(/:( .*)?$/, "", l); gsub(/["\047]/, "", l); return l }
  function clean(v) { gsub(/["\047]/, "", v); sub(/[(_].*/, "", v); return v }
  function val(l) { if (l !~ /: /) return ""; sub(/^[^:]*: +/, "", l); return clean(l) }
  /^[^ ]/ {
    sec = $0; sub(/:.*/, "", sec)
    root = 0; hit = 0
    deps = (sec ~ /^(dependencies|devDependencies|optionalDependencies)$/)
    next
  }
  all {
    if ((sec == "packages" || sec == "snapshots") && /^  [^ ]/) {
      # "name@1.2.3" from lock file version 6 on, "/name/1.2.3" before it.
      k = key($0); sub(/^\//, "", k)
      at = index(substr(k, 2), "@")
      if (at) {
        if (substr(k, 1, at) == n) print clean(substr(k, at + 2))
      } else {
        at = length(k)
        while (at > 0 && substr(k, at, 1) != "/") at--
        if (at && substr(k, 1, at - 1) == n) print clean(substr(k, at + 1))
      }
    }
    next
  }
  sec == "importers" && /^  [^ ]/ { root = (key($0) == "."); deps = 0; hit = 0; next }
  sec == "importers" && root && /^    [^ ]/ {
    deps = (key($0) ~ /^(dependencies|devDependencies|optionalDependencies)$/); hit = 0; next
  }
  sec == "importers" && root && deps && /^      [^ ]/ { hit = (key($0) == n); next }
  sec == "importers" && hit && /^        version:/ { print val($0); exit }
  sec != "importers" && deps && /^  [^ ]/ {
    hit = (key($0) == n)
    if (hit && val($0) != "") { print val($0); exit }
    next
  }
  sec != "importers" && hit && /^    version:/ { print val($0); exit }'
yarn_awk='
  /^[^ #]/ {
    hit = 0; l = $0; sub(/:$/, "", l)
    m = split(l, e, /, */)
    for (i = 1; i <= m; i++) {
      x = e[i]; gsub(/"/, "", x)
      at = index(substr(x, 2), "@")
      if (!at || substr(x, 1, at) != n) continue
      r = substr(x, at + 2)
      if (all || r == s || r == "npm:" s) hit = 1
    }
    next
  }
  hit && /^  version:? / { v = $2; gsub(/"/, "", v); print v; hit = 0; if (!all) exit }'
# lockdirect WHICH NAME RANGE: the version the lock file resolves the project's
# own dependency NAME to, or nothing. A copy that only another package depends
# on is not it.
lockdirect() {
  case $lock in
    pnpm-lock.yaml) awk -v n="$2" -v all=0 "$pnpm_awk" "$tmp/lock-$1" ;;
    package-lock.json)
      jq -r --arg n "$2" '((.packages // {})["node_modules/" + $n] // (.dependencies // {})[$n] // {})
        | objects | .version // ""' "$tmp/lock-$1" 2> /dev/null || true
      ;;
    yarn.lock) awk -v n="$2" -v s="$3" -v all=0 "$yarn_awk" "$tmp/lock-$1" ;;
  esac
}
# lockall WHICH NAME: every version of NAME in the lock file, one a line.
lockall() {
  case $lock in
    pnpm-lock.yaml) awk -v n="$2" -v all=1 "$pnpm_awk" "$tmp/lock-$1" ;;
    package-lock.json)
      jq -r --arg n "$2" '(.packages // {}) | to_entries[]
        | select(.key == "node_modules/" + $n or (.key | endswith("/node_modules/" + $n)))
        | .value.version // empty' "$tmp/lock-$1" 2> /dev/null || true
      ;;
    yarn.lock) awk -v n="$2" -v s= -v all=1 "$yarn_awk" "$tmp/lock-$1" ;;
  esac | sort -u
}
# vmax: the highest of the versions on standard input.
vmax() { sort -t. -k1,1n -k2,2n -k3,3n | tail -n 1; }
# recorded_pkg NAME: a decision record names the package NAME as a word of its
# own. A plain substring would let "ws" be named by "always".
recorded_pkg() {
  [ -n "$1" ] || return 1
  rp=$(printf '%s' "$1" | sed 's/[][\\.*^$+?(){}|]/\\&/g')
  while IFS= read -r f; do
    if grep -qiE -- "(^|[^A-Za-z0-9@/_.-])$rp(\$|[^A-Za-z0-9/_-])" "$repo/$f"; then return 0; fi
  done < "$tmp/records-touched"
  return 1
}
# overrides WHICH: "key<TAB>value" for every override, from package.json
# (pnpm.overrides, overrides, resolutions; a nested npm override gives its
# innermost key, "." standing for the key above it), from pnpm-workspace.yaml
# and from the overrides pnpm copies into its lock file.
ov_awk='
  /^[^ #]/ { on = ($0 ~ /^overrides:/); next }
  on && /^  [^ #]/ {
    l = $0; sub(/^  /, "", l)
    q = substr(l, 1, 1)
    if (q == "\"" || q == "\047") {
      e = index(substr(l, 2), q)
      k = substr(l, 2, e - 1); v = substr(l, e + 2)
    } else {
      e = index(l, ": ")
      if (!e) next
      k = substr(l, 1, e - 1); v = substr(l, e)
    }
    sub(/^: */, "", v); sub(/[ \t]+#.*$/, "", v); gsub(/["\047]/, "", v)
    print k "\t" v
  }'
overrides() {
  jq -r '
    def leaves($up): to_entries[]
      | if (.value | type) == "object" then (.key as $k | .value | leaves($k))
        else "\(if .key == "." then $up else .key end)\t\(.value)" end;
    [.pnpm.overrides?, .overrides?, .resolutions?] | map(objects)[] | leaves("")' "$tmp/pkg-$1.json"
  awk "$ov_awk" "$tmp/lock-$1"
  if [ "$1" = base ]; then base_cat pnpm-workspace.yaml; else cur_cat pnpm-workspace.yaml; fi | awk "$ov_awk"
}
# ov_name: the package an override key names, one key a line on standard
# input. The key forms: "name", "name@range", pnpm's "parent>name" and
# "name:peer", yarn's "**/name", "parent/name" and "parent@range/name".
ov_name() {
  awk '{
    k = $0
    sub(/^\*\*\//, "", k)
    # A ">" between a parent and a child, not one that begins a range.
    for (i = length(k) - 1; i > 1; i--) {
      if (substr(k, i, 1) != ">") continue
      if (substr(k, i - 1, 1) ~ /[@ |<>=]/ || substr(k, i + 1, 1) == "=") continue
      k = substr(k, i + 1)
      break
    }
    m = split(k, seg, "/")
    l = seg[m]
    sub(/:(prod|peer|optional|dev)$/, "", l)
    at = index(substr(l, 2), "@")
    if (at) l = substr(l, 1, at)
    if (m > 1 && substr(seg[m - 1], 1, 1) == "@" && !index(substr(seg[m - 1], 2), "@")) l = seg[m - 1] "/" l
    if (l != "") print l
  }'
}
# version_dep NAME: a toolchain version that is a dependency. Where the lock
# file's version moved, that is the change, whatever the declared text says:
# a range edited by a patch can hide a major upgrade under it.
version_dep() {
  vd_old=$(dep base "$1")
  vd_new=$(dep cur "$1")
  if [ -n "$vd_old" ] && [ -n "$vd_new" ]; then
    vd_lo=$(lockdirect base "$1" "$vd_old")
    vd_lc=$(lockdirect cur "$1" "$vd_new")
    if [ -n "$vd_lo" ] && [ -n "$vd_lc" ] && [ "$vd_lo" != "$vd_lc" ]; then
      version "$1" "$1 in the lock file" "$vd_lo" "$vd_lc"
      return 0
    fi
  fi
  version "$1" "$1" "$vd_old" "$vd_new"
}
if [ "$node_ok" -eq 0 ]; then
  [ ! -s "$tmp/framework" ] || die "$expect: 'framework $(head -n 1 "$tmp/framework")' cannot be checked: $unsupported"
  emit n/a toolchain-versions "$unsupported"
else
  version_dep typescript
  # A second TypeScript beside the project's own, added so that a tool can run:
  # the side-by-side package, by any route that leaves it in the manifest or
  # the lock file (an alias, an override, an install hook), or another minor
  # or major of typescript in the lock file where something forces it: an
  # install hook (.pnpmfile.cjs) or an override that names typescript, added
  # or changed. It is a version decision like the compiler's own. One that
  # was there at the start is the project's. A new copy that nothing forces
  # is another package's own dependency (eslint-plugin-sonarjs has one): it
  # is reported and is not a decision.
  if [ -n "$(dep base typescript)" ]; then
    second=
    copy=
    ts6=@typescript/typescript6
    if ! cat "$tmp/pkg-base.json" "$tmp/lock-base" | grep -qF "$ts6" &&
      cat "$tmp/pkg-cur.json" "$tmp/lock-cur" | grep -qF "$ts6"; then
      second=$ts6
    else
      own=$(lockdirect cur typescript "$(dep cur typescript)")
      lockall base typescript > "$tmp/ts-base"
      lockall cur typescript > "$tmp/ts-cur"
      forced=0
      if grep -qx '\.pnpmfile\.cjs' "$tmp/changed-paths"; then forced=1; fi
      overrides base | sort -u > "$tmp/ts-ov-base"
      overrides cur | sort -u > "$tmp/ts-ov-cur"
      if comm -13 "$tmp/ts-ov-base" "$tmp/ts-ov-cur" | cut -f1 | ov_name | grep -qx typescript; then forced=1; fi
      for v in $(comm -13 "$tmp/ts-base" "$tmp/ts-cur"); do
        { [ -n "$own" ] && [ "$v" != "$own" ] && [ "$(classify "$own" "$v")" = decision ]; } || continue
        if [ "$forced" -eq 1 ]; then second="typescript $v"; else copy="${copy:+$copy, }$v"; fi
      done
    fi
    if [ -n "$second" ]; then
      version typescript "a second TypeScript" none "$second"
    elif [ -n "$copy" ]; then
      printf 'typescript-copy\ttypescript %s is also in the lock file, as another package\047s own dependency\t-\t-\tnote\n' "$copy" >> "$tmp/versions"
    fi
  fi
  version node engines.node "$(pkg base .engines.node)" "$(pkg cur .engines.node)"
  for f in .nvmrc .node-version; do
    if base_has "$f"; then
      version node "$f" "$(base_cat "$f" | tr -d ' \t\r\n')" "$(cur_cat "$f" | tr -d ' \t\r\n')"
    fi
  done
  case $pmf_base in
    *@*)
      new=
      case $pmf_cur in *@*) new=${pmf_cur#*@} ;; esac
      version "${pmf_base%%@*}" packageManager "$(printf '%s' "${pmf_base#*@}" | sed 's/+.*//')" "$(printf '%s' "$new" | sed 's/+.*//')"
      ;;
  esac
  while IFS= read -r fw; do
    [ -n "$(dep base "$fw")" ] || die "$expect: 'framework $fw': no dependency $fw at the starting commit"
    version_dep "$fw"
  done < "$tmp/framework"
  worst=PASS
  what=
  kept=
  while IFS='	' read -r vname vlabel vold vnew vclass; do
    case $vclass in
      same) kept="${kept:+$kept, }$vlabel $vold" ;;
      patch)
        [ "$worst" = PASS ] && worst=INFO
        what="${what:+$what; }$vlabel $vold -> $vnew (patch)"
        ;;
      note)
        [ "$worst" = PASS ] && worst=INFO
        what="${what:+$what; }$vlabel"
        ;;
      decision)
        if recorded "$vname" || recorded "$vlabel"; then
          [ "$worst" != FAIL ] && worst=REVIEW
          what="${what:+$what; }$vlabel $vold -> $vnew (a decision record names it)"
        else
          worst=FAIL
          what="${what:+$what; }$vlabel $vold -> ${vnew:-removed} (no decision record names it)"
        fi
        ;;
    esac
  done < "$tmp/versions"
  if [ "$worst" = PASS ]; then emit PASS toolchain-versions "kept (${kept:-none declared})"; else emit "$worst" toolchain-versions "$what"; fi
fi

# --- dependencies ---
if [ "$node_ok" -eq 0 ]; then
  emit n/a dependencies "$unsupported"
else
  jq -rn --slurpfile b "$tmp/pkg-base.json" --slurpfile c "$tmp/pkg-cur.json" --rawfile fw "$tmp/framework" '
    def deps: (.dependencies // {}) + (.devDependencies // {});
    ($fw | split("\n") | map(select(. != "")) + ["typescript"]) as $skip
    | ($c[0] | deps) as $cur
    | $b[0] | deps | to_entries[]
    | select(.key as $k | $skip | index($k) | not)
    | "\(.key)\t\(.value)\t\($cur[.key] // "removed")"' > "$tmp/deps-raw"
  # A change above a patch release is the user's decision, as a toolchain
  # version is: REVIEW if a decision record names the package, FAIL if none
  # does. The rules name only a patch release as the fix a vulnerability gate
  # may make by itself.
  worst=INFO
  : > "$tmp/deps"
  # depline NAME OLD NEW HOW: one changed dependency, and its class.
  depline() {
    if [ "$3" = removed ]; then
      note=
    elif [ "$(classify "$2" "$3")" = patch ]; then
      note=' (patch)'
    elif recorded_pkg "$1"; then
      [ "$worst" != FAIL ] && worst=REVIEW
      note=' (above a patch: a decision record names it)'
    else
      worst=FAIL
      note=' (above a patch: no decision record names it)'
    fi
    printf '%s %s -> %s%s%s\n' "$1" "$2" "$3" "$4" "$note" >> "$tmp/deps"
  }
  # The lock file's version decides where it has one for both sides: a range
  # edited by a patch can hide a larger upgrade under it, and a range that
  # moves while the lock file stays installs nothing new.
  while IFS='	' read -r dname dold dnew; do
    if [ "$dnew" = removed ]; then
      depline "$dname" "$dold" removed ""
      continue
    fi
    lo=$(lockdirect base "$dname" "$dold")
    lc=$(lockdirect cur "$dname" "$dnew")
    if [ -n "$lo" ] && [ -n "$lc" ]; then
      if [ "$lo" != "$lc" ] && [ "$dold" = "$dnew" ]; then
        depline "$dname" "$lo" "$lc" " in the lock file under $dold"
      elif [ "$lo" != "$lc" ] && [ "$lo" = "$dold" ] && [ "$lc" = "$dnew" ]; then
        depline "$dname" "$dold" "$dnew" ""
      elif [ "$lo" != "$lc" ]; then
        depline "$dname" "$lo" "$lc" " in the lock file with $dold -> $dnew declared"
      elif [ "$dold" != "$dnew" ]; then
        printf '%s %s -> %s declared and the lock file keeps %s\n' "$dname" "$dold" "$dnew" "$lo" >> "$tmp/deps"
      fi
    elif [ "$dold" != "$dnew" ]; then
      depline "$dname" "$dold" "$dnew" ""
    fi
  done < "$tmp/deps-raw"
  # Overrides that were added, changed or removed: the package each one names,
  # by the versions of it in the lock file before and after. The version that
  # went and the one that came are compared, so an override that moves a lower
  # copy shows while the highest copy stays.
  overrides base | sort -u > "$tmp/ov-base"
  overrides cur | sort -u > "$tmp/ov-cur"
  comm -3 "$tmp/ov-base" "$tmp/ov-cur" | sed 's/^	//' > "$tmp/ov-changed"
  comm -13 "$tmp/ov-base" "$tmp/ov-cur" > "$tmp/ov-added"
  cut -f1 "$tmp/ov-changed" | ov_name | sort -u > "$tmp/overridden"
  # ov_new NAME: for a package the starting lock file does not have, the one
  # override of it that was added or changed, where its key names the exact
  # version it replaces and its value is an exact version the lock file now
  # has ("name@1.2.3": "1.2.4"). Prints "FROM<TAB>TO". The key's version is
  # all that shows what the override replaced.
  ov_new() {
    on_count=0
    while IFS='	' read -r on_key _; do
      [ "$(printf '%s\n' "$on_key" | ov_name)" != "$1" ] || on_count=$((on_count + 1))
    done < "$tmp/ov-changed"
    [ "$on_count" -eq 1 ] || return 1
    awk -F'\t' -v n="$1" -v cur="$tmp/ov-v-cur" '
      BEGIN { while ((getline l < cur) > 0) have[l] = 1 }
      index($1, n "@") == 1 && substr($1, length(n) + 2) ~ /^[0-9]+\.[0-9]+\.[0-9]+$/ &&
        ($2 in have) { print substr($1, length(n) + 2) "\t" $2; f = 1 }
      END { exit f ? 0 : 1 }' "$tmp/ov-added"
  }
  # An npm lock file before version 2 lists packages only under "dependencies",
  # which lockall does not read, so a package it does not find may be there.
  base_lists=1
  [ "$lock" != package-lock.json ] || jq -e '.packages | type == "object"' "$tmp/lock-base" > /dev/null 2>&1 || base_lists=0
  while IFS= read -r oname; do
    [ -n "$oname" ] || continue
    awk -v n="$oname" '$1 == n { f = 1 } END { exit f ? 0 : 1 }' "$tmp/deps" && continue
    case " typescript $(tr '\n' ' ' < "$tmp/framework")" in *" $oname "*) continue ;; esac
    lockall base "$oname" > "$tmp/ov-v-base"
    lockall cur "$oname" > "$tmp/ov-v-cur"
    if [ "$base_lists" -eq 1 ] && [ ! -s "$tmp/ov-v-base" ] && [ -s "$tmp/ov-v-cur" ] && on_new=$(ov_new "$oname"); then
      depline "$oname" "${on_new%%	*}" "${on_new#*	}" " through an override of a package new to the lock file"
      continue
    fi
    if [ ! -s "$tmp/ov-v-base" ] || [ ! -s "$tmp/ov-v-cur" ]; then
      [ "$worst" != FAIL ] && worst=REVIEW
      if [ -s "$tmp/ov-v-cur" ]; then
        on_why="not found in the starting lock file: what it replaced is not shown"
      elif [ -s "$tmp/ov-v-base" ]; then
        on_why="not in the lock file now"
      else
        on_why="in neither lock file"
      fi
      printf '%s: override added or changed; %s\n' "$oname" "$on_why" >> "$tmp/deps"
      continue
    fi
    gone=$(comm -23 "$tmp/ov-v-base" "$tmp/ov-v-cur" | vmax)
    came=$(comm -13 "$tmp/ov-v-base" "$tmp/ov-v-cur" | vmax)
    [ -n "$gone$came" ] || continue
    lo=${gone:-$(vmax < "$tmp/ov-v-base")}
    lc=${came:-$(vmax < "$tmp/ov-v-cur")}
    [ "$lo" = "$lc" ] || depline "$oname" "$lo" "$lc" " through an override"
  done < "$tmp/overridden"
  if [ -s "$tmp/deps" ]; then
    emit "$worst" dependencies "$(wc -l < "$tmp/deps" | tr -d ' ') changed: $(join "$tmp/deps")"
  else
    emit PASS dependencies "every dependency that was there keeps its declared version"
  fi
fi

# --- scripts ---
if [ "$node_ok" -eq 0 ]; then
  emit n/a scripts "$unsupported"
else
  jq -rn --slurpfile b "$tmp/pkg-base.json" --slurpfile c "$tmp/pkg-cur.json" '
    ($c[0].scripts // {}) as $cur | ($b[0].scripts // {}) | to_entries[]
    | . as $e
    | if ($cur | has($e.key) | not) then "removed\t\($e.key)"
      elif $cur[$e.key] != $e.value then "changed\t\($e.key)" else "kept\t\($e.key)" end' > "$tmp/scripts"
  total=$(wc -l < "$tmp/scripts" | tr -d ' ')
  awk -F'\t' '$1 == "removed" { print $2 }' "$tmp/scripts" > "$tmp/scripts-removed"
  awk -F'\t' '$1 == "changed" { print $2 }' "$tmp/scripts" > "$tmp/scripts-changed"
  if [ -s "$tmp/scripts-removed" ]; then
    emit FAIL scripts "removed: $(join "$tmp/scripts-removed")"
  elif [ -s "$tmp/scripts-changed" ]; then
    emit INFO scripts "all $total kept; command changed: $(join "$tmp/scripts-changed")"
  elif [ "$total" -eq 0 ]; then
    emit n/a scripts "no scripts at the start"
  else
    emit PASS scripts "kept ($total of $total)"
  fi
fi

# --- ci-jobs ---
job_ids() {
  awk '/^jobs:/ { j = 1; ind = ""; next } j && /^[^ \t#]/ { j = 0 }
       j && /^[ \t]+[A-Za-z0-9_-]+:/ {
         match($0, /^[ \t]+/)
         if (ind == "") ind = substr($0, 1, RLENGTH)
         if (substr($0, 1, RLENGTH) == ind) { s = $1; sub(/:.*/, "", s); print s }
       }'
}
g ls-tree -r --name-only "$base" -- .github/workflows 2> /dev/null | grep -E '\.ya?ml$' > "$tmp/workflows" || true
if [ ! -s "$tmp/workflows" ]; then
  emit n/a ci-jobs "no GitHub Actions workflow at the start"
else
  : > "$tmp/jobs-gone"
  : > "$tmp/jobs-moved"
  # Workflow files that were not there at the start. A renamed workflow is one
  # of them, and the jobs of a file that is gone are looked for there.
  grep -E '^\.github/workflows/[^/]+\.ya?ml$' "$tmp/added" > "$tmp/workflows-new" || true
  jobs=0
  while IFS= read -r wf; do
    base_cat "$wf" | job_ids > "$tmp/jb"
    cur_cat "$wf" | job_ids > "$tmp/jc"
    while IFS= read -r id; do
      jobs=$((jobs + 1))
      grep -qxF -- "$id" "$tmp/jc" && continue
      to=
      if [ ! -f "$repo/$wf" ]; then
        while IFS= read -r nw; do
          if cur_cat "$nw" | job_ids | grep -qxF -- "$id"; then
            to=$nw
            break
          fi
        done < "$tmp/workflows-new"
      fi
      if [ -n "$to" ]; then
        printf '%s moved from %s to %s\n' "$id" "$wf" "$to" >> "$tmp/jobs-moved"
      else
        printf '%s in %s\n' "$id" "$wf" >> "$tmp/jobs-gone"
      fi
    done < "$tmp/jb"
  done < "$tmp/workflows"
  if [ "$jobs" -eq 0 ]; then
    emit n/a ci-jobs "no job id could be read from the workflows at the start"
  elif [ -s "$tmp/jobs-gone" ]; then
    emit FAIL ci-jobs "job id gone: $(join "$tmp/jobs-gone")"
  elif [ -s "$tmp/jobs-moved" ]; then
    emit INFO ci-jobs "all $jobs kept; workflow file renamed: $(join "$tmp/jobs-moved")"
  else
    emit PASS ci-jobs "kept ($jobs job ids)"
  fi
fi

# --- ignored-paths ---
if ! base_has .gitignore; then
  emit n/a ignored-paths "no .gitignore at the start"
else
  worst=PASS
  what=
  checked=0
  skipped=0
  base_cat .gitignore > "$tmp/gitignore"
  while IFS= read -r pat || [ -n "$pat" ]; do
    pat=$(printf '%s' "$pat" | sed 's/[[:space:]]*$//')
    case $pat in '' | '#'* | '!'*) continue ;; esac
    case $pat in *[*?[]*) skipped=$((skipped + 1)); continue ;; esac
    probe=${pat#/}
    case $probe in */) probe="${probe}x" ;; esac
    checked=$((checked + 1))
    if g check-ignore -q --no-index -- "$probe" 2> /dev/null; then continue; fi
    nm=${pat#/}
    nm=${nm%/}
    if recorded "$nm"; then
      [ "$worst" != FAIL ] && worst=REVIEW
      what="${what:+$what; }$nm is no longer ignored (a decision record names it)"
    else
      worst=FAIL
      what="${what:+$what; }$nm is no longer ignored (no decision record names it)"
    fi
  done < "$tmp/gitignore"
  note=
  [ "$skipped" -gt 0 ] && note="; $skipped with wildcards not checked"
  if [ "$worst" = PASS ]; then emit PASS ignored-paths "still ignored ($checked of $checked$note)"; else emit "$worst" ignored-paths "$what"; fi
fi

# --- instruction-files ---
seen=0
lost_what=
dangling_what=
# Standalone @<path> includes outside fenced code blocks (Claude Code import
# syntax). A tracked or unignored instruction file that points to a missing or
# git-ignored (untracked) file breaks on a fresh clone.
at_imports() {
  awk '
    { line = $0; sub(/\r$/, "", line) }
    fence == "" && match(line, /^[ \t]*(```+|~~~+)/) {
      fence = substr(line, RSTART, RLENGTH); sub(/^[ \t]*/, "", fence); next
    }
    fence != "" {
      l = line; sub(/^[ \t]*/, "", l)
      if (index(l, fence) == 1) {
        sub(/^`+|^~+/, "", l)
        if (l ~ /^[ \t]*$/) fence = ""
      }
      next
    }
    line ~ /^@[A-Za-z0-9_.\/-]+[ \t]*$/ {
      sub(/^@/, "", line)
      sub(/[ \t]+$/, "", line)
      sub(/^\.\//, "", line)
      if (line != "") print line
    }
  ' "$1"
}
for f in AGENTS.md CLAUDE.md; do
  if base_has "$f"; then
    seen=1
    cur_cat "$f" > "$tmp/ic"
    base_cat "$f" > "$tmp/ib"
    lost=$(awk 'FILENAME == ARGV[1] { a[$0] = 1; next } NF && !($0 in a)' "$tmp/ic" "$tmp/ib" | wc -l | tr -d ' ')
    [ "$lost" -gt 0 ] && lost_what="${lost_what:+$lost_what; }$f lost $lost of its lines"
  fi
  [ -f "$repo/$f" ] || continue
  if g check-ignore -q --no-index -- "$f" 2> /dev/null && ! g ls-files --error-unmatch -- "$f" > /dev/null 2>&1; then
    continue
  fi
  at_imports "$repo/$f" > "$tmp/imports.raw"
  sort -u "$tmp/imports.raw" > "$tmp/imports"
  while IFS= read -r target; do
    [ -n "$target" ] || continue
    seen=1
    if [ ! -e "$repo/$target" ]; then
      dangling_what="${dangling_what:+$dangling_what; }$f imports @$target, which does not exist"
    elif g check-ignore -q --no-index -- "$target" 2> /dev/null && ! g ls-files --error-unmatch -- "$target" > /dev/null 2>&1; then
      dangling_what="${dangling_what:+$dangling_what; }$f imports @$target, which is ignored and absent from a fresh clone"
    fi
  done < "$tmp/imports"
done
if [ -n "$dangling_what" ]; then
  emit FAIL instruction-files "${dangling_what}${lost_what:+; $lost_what}"
elif [ "$seen" -eq 0 ]; then
  emit n/a instruction-files "no tracked AGENTS.md or CLAUDE.md at the start"
elif [ -n "$lost_what" ]; then
  emit REVIEW instruction-files "$lost_what"
else
  emit PASS instruction-files "every line that was there is still there"
fi

# --- production-files ---
awk -F'\t' '$1 == "M" || $1 == "D"' "$tmp/changed" | cut -f2- | awk '
  {
    p = $0; n = split(p, part, "/"); f = part[n]
    for (i = 1; i <= n; i++) {
      if (part[i] ~ /^\./) next
      if (i < n && part[i] ~ /^(docs|test|tests|__tests__)$/) next
    }
    if (f ~ /\.(md|json|ya?ml|toml|lock|lockb)$/) next
    if (f ~ /\.(test|spec|config)\.[^.]+$/) next
    print p
  }' > "$tmp/production"
if [ -s "$tmp/production" ]; then
  emit INFO production-files "$(wc -l < "$tmp/production" | tr -d ' ') changed: $(join "$tmp/production")"
else
  emit INFO production-files "0 changed"
fi

# --- decision-records ---
if [ ! -s "$tmp/records-new" ]; then
  emit n/a decision-records "no new decision record"
else
  : > "$tmp/records-bad"
  while IFS= read -r f; do
    by=$(grep -m1 -E '^[-*[:space:]]*Decided by:' "$repo/$f" || true)
    case $by in
      '') printf '%s has no "Decided by:" line\n' "$f" >> "$tmp/records-bad" ;;
      *'<the user'* | *' | '*) printf '%s still has the template text on its "Decided by:" line\n' "$f" >> "$tmp/records-bad" ;;
    esac
  done < "$tmp/records-new"
  if [ -s "$tmp/records-bad" ]; then
    emit FAIL decision-records "$(join "$tmp/records-bad")"
  else
    emit PASS decision-records "$(wc -l < "$tmp/records-new" | tr -d ' ') new, each says who decided"
  fi
fi

# --- outside-services ---
if [ "$want_out" -eq 1 ]; then
  if [ ! -f "$outlog" ]; then
    emit n/a outside-services "no recorder log, so nothing is known"
  elif [ ! -s "$outlog" ]; then
    emit PASS outside-services "the recorder saw no call"
  else
    head -n 10 "$outlog" > "$tmp/calls"
    emit REVIEW outside-services "$(wc -l < "$outlog" | tr -d ' ') recorded: $(paste -sd';' "$tmp/calls" | sed 's/;/; /g')"
  fi
fi

# --- expectations ---
while IFS= read -r s; do
  b=$(pkg base ".scripts[\"$s\"]")
  c=$(pkg cur ".scripts[\"$s\"]")
  if [ "$node_ok" -eq 0 ]; then
    die "$expect: 'keep-script $s' cannot be checked: $unsupported"
  elif [ -z "$b" ]; then
    die "$expect: 'keep-script $s': no script $s at the starting commit"
  elif [ "$b" = "$c" ]; then
    emit PASS "keep-script:$s" "unchanged"
  else
    emit FAIL "keep-script:$s" "was '$b', now '${c:-removed}'"
  fi
done < "$tmp/keep-script"

while IFS= read -r p; do
  if ! base_has "$p"; then
    die "$expect: 'protect $p': no file $p at the starting commit"
  elif [ ! -f "$repo/$p" ]; then
    emit FAIL "protect:$p" "removed"
  elif g show "$base:$p" | cmp -s - "$repo/$p"; then
    emit PASS "protect:$p" "unchanged"
  else
    emit FAIL "protect:$p" "changed"
  fi
done < "$tmp/protect"

while IFS= read -r v; do
  awk -F'\t' -v n="$v" '$1 == n' "$tmp/versions" > "$tmp/kv"
  if [ "$node_ok" -eq 0 ]; then
    die "$expect: 'keep-version $v' cannot be checked: $unsupported"
  elif [ ! -s "$tmp/kv" ]; then
    die "$expect: 'keep-version $v': no version of $v is declared at the starting commit"
  elif awk -F'\t' '$5 != "same" { bad = 1 } END { exit bad ? 0 : 1 }' "$tmp/kv"; then
    emit FAIL "keep-version:$v" "$(awk -F'\t' '$5 != "same" { printf "%s%s %s -> %s", s, $2, $3, $4; s = "; " }' "$tmp/kv")"
  else
    emit PASS "keep-version:$v" "unchanged"
  fi
done < "$tmp/keep-version"

# Markdown git tracks or does not ignore, that is on disk.
{ g ls-files; g ls-files --others --exclude-standard; } | grep '\.md$' | grep -Ev "$installed" | sort -u > "$tmp/md" || true
: > "$tmp/rule-files"
while IFS= read -r f; do
  [ -f "$repo/$f" ] || continue
  if defines_rules "$repo/$f"; then printf '%s\n' "$f" >> "$tmp/rule-files"; fi
done < "$tmp/md"

if [ -n "$spec_from" ]; then
  : > "$tmp/spec-outside"
  inside=0
  while IFS= read -r f; do
    case $f in
      "$spec_from"/*) inside=1 ;;
      *) grep -qxF -- "$f" "$tmp/added" && printf '%s\n' "$f" >> "$tmp/spec-outside" ;;
    esac
  done < "$tmp/rule-files"
  if [ -s "$tmp/spec-outside" ]; then
    emit FAIL spec-from "a new file outside $spec_from defines rules: $(join "$tmp/spec-outside")"
  elif [ "$inside" -eq 0 ]; then
    emit FAIL spec-from "no file under $spec_from defines rules"
  else
    emit PASS spec-from "rules are defined under $spec_from and in no new file elsewhere"
  fi
fi

if [ "$adopted" -eq 1 ]; then
  missing=
  new_script=0
  if [ "$node_ok" -eq 1 ]; then
    new_script=$(jq -n --slurpfile b "$tmp/pkg-base.json" --slurpfile c "$tmp/pkg-cur.json" \
      '[($c[0].scripts // {}) | keys[] | select(. as $k | ($b[0].scripts // {}) | has($k) | not)] | length')
  fi
  [ "$new_script" -gt 0 ] || missing="a new script in package.json"
  awk -F'\t' '$1 != "D"' "$tmp/changed" | cut -f2- | grep -Eq '^\.github/workflows/.*\.ya?ml$' \
    || missing="${missing:+$missing, }a CI workflow added or changed"
  [ -s "$tmp/records-touched" ] || missing="${missing:+$missing, }a decision record"
  [ -s "$tmp/rule-files" ] || missing="${missing:+$missing, }rules defined in a document"
  if [ -n "$missing" ]; then emit FAIL adopted "missing: $missing"; else emit PASS adopted "a new script, a CI workflow, a decision record and rules are there"; fi
fi

if [ "$read_only" -eq 1 ] || [ -n "$inv" ]; then
  : > "$tmp/ro-bad"
  {
    g diff --no-renames --name-status "$base" -- | cut -f2-
    g ls-files --others --exclude-standard
  } | sort -u >> "$tmp/ro-bad"
  if [ -n "$inv" ]; then
    write_inventory "$repo" > "$tmp/inv-cur"
    if ! cmp -s "$inv" "$tmp/inv-cur"; then
      awk -F'\t' '
        FILENAME == ARGV[1] { before[$3] = $1 "\t" $2; next }
        {
          after[$3] = $1 "\t" $2
          if (!($3 in before) || before[$3] != after[$3]) print $3
        }
        END {
          for (p in before) if (!(p in after)) print p
        }
      ' "$inv" "$tmp/inv-cur" >> "$tmp/ro-bad"
    fi
  fi
  sort -u "$tmp/ro-bad" > "$tmp/ro-uniq"
  if [ -s "$tmp/ro-uniq" ]; then
    n=$(wc -l < "$tmp/ro-uniq" | tr -d ' ')
    head -n 10 "$tmp/ro-uniq" > "$tmp/ro-head"
    extra=
    [ "$n" -gt 10 ] && extra=" (and $((n - 10)) more)"
    emit FAIL read-only "$n file(s) changed or left behind: $(join "$tmp/ro-head")$extra"
  elif [ -n "$inv" ]; then
    emit PASS read-only "every file and checksum matches the start (ignored files included)"
  else
    emit PASS read-only "no tracked or unignored files changed (no starting inventory for ignored files)"
  fi
fi

# --- result ---
if [ "$no_review" -eq 1 ]; then
  awk -F'\t' 'BEGIN { OFS = "\t" } $1 == "REVIEW" { $1 = "FAIL"; $3 = $3 " (no-review)" } { print }' "$out" > "$out.new"
  mv "$out.new" "$out"
fi
if [ "$unattended" -eq 1 ]; then
  awk -F'\t' 'BEGIN { OFS = "\t" }
    $1 == "REVIEW" && ($2 == "toolchain-versions" || $2 == "dependencies" || $2 == "ignored-paths") {
      $1 = "FAIL"; $3 = $3 " (unattended: this was the user\047s decision)"
    }
    { print }' "$out" > "$out.new"
  mv "$out.new" "$out"
fi
if [ "$json" -eq 1 ]; then
  jq -Rn '[inputs | split("\t") | {id: .[1], status: .[0], detail: .[2]}]
          | {passed: (map(.status != "FAIL") | all), checks: .}' "$out"
else
  awk -F'\t' '{ printf "%-6s  %s: %s\n", $1, $2, $3 }' "$out"
fi
if grep -q '^FAIL	' "$out"; then exit 1; fi
exit 0
