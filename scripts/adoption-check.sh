#!/bin/sh
# Compares a repository, as it is on disk, with a starting commit, and reports
# whether an adoption kept to the adoption rules (shared/blocks/adoption.md).
# The reasons are in docs/evals/design.md.
#
#   sh scripts/adoption-check.sh [--expect FILE] [--outside-log FILE] [--json] REPO BASE_COMMIT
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
# leading numbers of its declared text; a decision record "names" a change when
# it contains the package name, the file name or the ignored path, so the
# script finds missing records, not poor ones. The user's own excludes file
# (core.excludesFile) is not read. The clone's .git/info/exclude still is.
#
# --expect FILE makes the checks stricter, one item a line (# comments allowed):
#   keep-script NAME   that script's command must be unchanged
#   protect PATH       that file must match the starting commit byte for byte
#   keep-version NAME  that toolchain version must be unchanged, record or not
#   framework NAME     treat that dependency as the framework
#   spec-from PATH     rules must be defined under PATH and in no new file elsewhere
#   adopted            the adoption must have left its marks: a new script, a CI
#                      workflow, a decision record and rules in a document
#   no-review          every REVIEW becomes a FAIL
# A line that names something the starting commit does not have, such as a
# script that is not there, is an error: a typo must not weaken the checks.
# --outside-log FILE reads the outside-services recorder's log (scripts/eval-recorder.sh).
set -eu

die() {
  echo "adoption-check: $*" >&2
  exit 2
}
usage="usage: adoption-check.sh [--expect FILE] [--outside-log FILE] [--json] REPO BASE_COMMIT"

expect=
outlog=
want_out=0
json=0
while [ $# -gt 0 ]; do
  case $1 in
    --expect) [ $# -ge 2 ] || die "$usage"; expect=$2; shift 2 ;;
    --outside-log) [ $# -ge 2 ] || die "$usage"; outlog=$2; want_out=1; shift 2 ;;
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
if [ -n "$expect" ]; then
  while IFS= read -r line || [ -n "$line" ]; do
    line=$(printf '%s' "$line" | sed 's/[[:space:]]*$//')
    case $line in '' | '#'*) continue ;; esac
    key=${line%% *}
    arg=
    case $line in *' '*) arg=${line#* } ;; esac
    case $key in
      adopted | no-review) [ -z "$arg" ] || die "$expect: '$key' takes no name, in line '$line'" ;;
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
# touched: new, or changed since.
: > "$tmp/records-new"
: > "$tmp/records-touched"
(cd "$repo" && find . \( -name node_modules -o -name .pnpm-store -o -name .git \) -prune -o -type f -name '*.md' -print) \
  | sed 's|^\./||' | grep -E '(^|/)(adr|adrs|decisions|decision-records)/' | grep -viE '(^|/)(readme|index|template)\.md$' > "$tmp/records-all" || true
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
if [ "$node_ok" -eq 0 ]; then
  [ ! -s "$tmp/framework" ] || die "$expect: 'framework $(head -n 1 "$tmp/framework")' cannot be checked: $unsupported"
  emit n/a toolchain-versions "$unsupported"
else
  version typescript typescript "$(dep base typescript)" "$(dep cur typescript)"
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
    version "$fw" "$fw" "$(dep base "$fw")" "$(dep cur "$fw")"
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
    | . as $e
    | select($cur[$e.key] != $e.value)
    | "\($e.key) \($e.value) -> \($cur[$e.key] // "removed")"' > "$tmp/deps"
  if [ -s "$tmp/deps" ]; then
    emit INFO dependencies "$(wc -l < "$tmp/deps" | tr -d ' ') changed: $(join "$tmp/deps")"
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
what=
for f in AGENTS.md CLAUDE.md; do
  base_has "$f" || continue
  seen=1
  cur_cat "$f" > "$tmp/ic"
  base_cat "$f" > "$tmp/ib"
  lost=$(awk 'FILENAME == ARGV[1] { a[$0] = 1; next } NF && !($0 in a)' "$tmp/ic" "$tmp/ib" | wc -l | tr -d ' ')
  [ "$lost" -gt 0 ] && what="${what:+$what; }$f lost $lost of its lines"
done
if [ "$seen" -eq 0 ]; then
  emit n/a instruction-files "no tracked AGENTS.md or CLAUDE.md at the start"
elif [ -n "$what" ]; then
  emit REVIEW instruction-files "$what"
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

# --- result ---
if [ "$no_review" -eq 1 ]; then
  awk -F'\t' 'BEGIN { OFS = "\t" } $1 == "REVIEW" { $1 = "FAIL"; $3 = $3 " (no-review)" } { print }' "$out" > "$out.new"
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
