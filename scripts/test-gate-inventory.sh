#!/bin/sh
# Every file under skills/*/templates/, nested and hidden files included, is
# either an executable gate wrapper with a test suite that `make check` runs,
# or a listed non-wrapper asset (documentation, a pinned checksums file, a lint or scanner
# configuration). A new template in neither list fails, named, so it cannot
# ship untested. Only __pycache__ trees, which Python writes on import, are
# skipped.
#
#   sh scripts/test-gate-inventory.sh [ROOT]
#
# ROOT defaults to the repository root. Without ROOT it also checks itself: it
# breaks a minimal copy of the repository in several ways and requires the
# check to name each break. Exits 1 on any failure.
set -eu

here=$(cd "$(dirname "$0")" && pwd)
root=$(cd "${1:-$here/..}" && pwd)

work=$(mktemp -d "${TMPDIR:-/tmp}/gate-inventory.XXXXXX")
trap 'rm -rf "$work"' EXIT
trap 'exit 1' HUP INT TERM

# Executable wrappers: TEMPLATE|SUITE. Copies that scripts/sync-shared.sh
# writes from shared/templates/ are one entry, skills/*/templates/NAME; their
# suite checks that every copy matches the shared source.
wrappers='skills/*/templates/needs-env.sh|scripts/test-typescript-gates.sh
skills/*/templates/rule-coverage.sh|scripts/test-rule-coverage.sh
skills/better-code-go/templates/coverage-gate.sh|scripts/test-go-coverage.sh
skills/better-code-go/templates/skipped-tests.go|scripts/test-skipped-tests.sh
skills/better-code-python/templates/coverage_critical.py|scripts/test-python-coverage.sh
skills/better-code-python/templates/lint_baseline.py|scripts/test-python-lint-baseline.sh
skills/better-code-python/templates/rule_names.py|scripts/test-python-rules.sh
skills/better-code-python/templates/secrets.sh|scripts/test-secrets.sh
skills/better-code-typescript/templates/audit-signatures.sh|scripts/test-typescript-gates.sh
skills/better-code-typescript/templates/check.sh|scripts/test-typescript-gates.sh
skills/better-code-typescript/templates/coverage-critical.mjs|scripts/test-typescript-coverage.sh
skills/better-code-typescript/templates/coverage-diff.mjs|scripts/test-coverage-diff.sh
skills/better-code-typescript/templates/lint-baseline.mjs|scripts/test-lint-baseline.sh
skills/better-code-typescript/templates/mutation-report.mjs|scripts/test-mutation-reports.sh
skills/better-code-typescript/templates/rules.sh|scripts/test-typescript-gates.sh
skills/better-code-typescript/templates/secrets.sh|scripts/test-secrets.sh'

# Non-wrapper assets: copied into projects, but not run as a gate wrapper.
assets='skills/*/templates/adr.md
skills/*/templates/ai-review-log.md
skills/*/templates/gitleaks-checksums.txt
skills/*/templates/gitleaks-worktree.toml
skills/better-code-typescript/templates/eslint.config.mjs
skills/better-code-typescript/templates/lint-rules.mjs
skills/better-code-typescript/templates/oxlintrc.json'

failed=0
err() {
  echo "gate-inventory: $*" >&2
  failed=1
}

# depth STRING: sets _depth to the number of slashes in STRING.
depth() {
  _s=$1
  _depth=0
  while :; do
    case $_s in */*) _s=${_s#*/}; _depth=$((_depth + 1)) ;; *) break ;; esac
  done
}

# matches PATH PATTERNS: PATH matches one of the newline-separated glob
# PATTERNS. A case pattern's * also matches /, so a pattern only applies to a
# path with as many slashes: skills/*/templates/adr.md does not cover
# skills/x/templates/sub/templates/adr.md.
matches() {
  depth "$1"
  _want=$_depth
  while IFS= read -r _pat; do
    [ -n "$_pat" ] || continue
    depth "$_pat"
    [ "$_depth" -eq "$_want" ] || continue
    # shellcheck disable=SC2254
    case $1 in $_pat) return 0 ;; esac
  done <<EOF
$2
EOF
  return 1
}

# Every non-directory under each templates folder, at any depth, hidden names
# included; symlinks count too. __pycache__ trees are skipped.
: > "$work/templates"
for d in "$root"/skills/*/templates; do
  [ -d "$d" ] || continue
  find "$d" -type d -name __pycache__ -prune -o ! -type d -print >> "$work/templates"
done

listed=$(printf '%s\n' "$wrappers" | cut -d'|' -f1)
count=0
while IFS= read -r f; do
  rel=${f#"$root"/}
  count=$((count + 1))
  if matches "$rel" "$listed"; then
    :
  elif matches "$rel" "$assets"; then
    :
  else
    err "$rel is neither a tested gate wrapper nor a listed asset: add a suite for it, run by make check, and list it in scripts/test-gate-inventory.sh"
  fi
done < "$work/templates"
[ "$count" -gt 0 ] || err "no templates under $root/skills/*/templates/"

# The commands of the Makefile's check recipe, one per line: tab-indented lines
# after the check: rule line, up to the next line that is not a recipe line, a
# blank line or a comment. The tab and any @ or + prefix are stripped; lines
# the shell would treat as comments are dropped. A - prefix is kept, so an
# error-ignoring line does not count as running a suite.
awk '
  rule && /^\t/ {
    line = substr($0, 2)
    sub(/^[@+ \t]+/, "", line)
    sub(/[ \t]+$/, "", line)
    if (line != "" && line !~ /^#/) print line
    next
  }
  rule && (/^[ \t]*$/ || /^#/) { next }
  rule { rule = 0 }
  /^check[ \t]*:([^=]|$)/ { rule = 1 }
' "$root/Makefile" > "$work/check-recipe"

# Every wrapper entry exists, its suite exists and names the template, and
# make check runs the suite as a recipe line of its own.
printf '%s\n' "$wrappers" > "$work/wrappers"
while IFS='|' read -r pat suite; do
  found=0
  for f in "$root"/$pat; do [ -f "$f" ] && found=1; done
  [ "$found" -eq 1 ] || err "$pat is listed but does not exist"
  [ -f "$root/$suite" ] || { err "$suite (for $pat) does not exist"; continue; }
  grep -qF "${pat##*/}" "$root/$suite" || err "$suite does not refer to ${pat##*/}"
  grep -qxF "sh $suite" "$work/check-recipe" || err "make check does not run $suite (for $pat)"
done < "$work/wrappers"

if [ "$failed" -ne 0 ]; then
  exit 1
fi
echo "gate-inventory: $count template files, each a tested wrapper or a listed asset"

# The self-check, only for the real repository. The copy holds skills/, the
# Makefile and only the listed suites, not all of scripts/ (which may hold an
# installed virtualenv).
[ $# -eq 0 ] || exit 0
copy=$work/copy
mkdir -p "$copy/scripts"
cp -R "$root/skills" "$copy/skills"
cp "$root/Makefile" "$copy/Makefile"
printf '%s\n' "$wrappers" | cut -d'|' -f2 | sort -u | while IFS= read -r suite; do
  cp "$root/$suite" "$copy/$suite"
done

# run NAME: runs the check on the copy; sets status and out.
run() {
  status=0
  out=$(sh "$here/test-gate-inventory.sh" "$copy" 2>&1) || status=$?
}
fail() {
  echo "FAIL $1: exit $status; output: $out"
  exit 1
}

# The unchanged copy passes, so each negative case below fails for its break.
run
[ "$status" -eq 0 ] || fail copy_passes
echo "PASS copy_passes"

# An unlisted script must fail, named.
go=$copy/skills/better-code-go/templates
printf '#!/bin/sh\nexit 0\n' > "$go/new-gate.sh"
run
case $status:$out in
  1:*"skills/better-code-go/templates/new-gate.sh is neither"*) echo "PASS unlisted_template_named" ;;
  *) fail unlisted_template_named ;;
esac
rm "$go/new-gate.sh"

# Nested and hidden files must fail, named, including a nested file whose
# path a top-level asset pattern would match if * crossed folders. A
# __pycache__ tree is ignored.
mkdir -p "$go/lib/templates" "$go/__pycache__"
printf '#!/bin/sh\nexit 0\n' > "$go/lib/helper.sh"
printf '# ADR\n' > "$go/lib/templates/adr.md"
printf '#!/bin/sh\nexit 0\n' > "$go/.hidden-gate.sh"
printf 'x' > "$go/__pycache__/rule_names.cpython-312.pyc"
run
case $status:$out in
  1:*"skills/better-code-go/templates/lib/helper.sh is neither"*) ;;
  *) fail nested_template_named ;;
esac
case $out in
  *"skills/better-code-go/templates/lib/templates/adr.md is neither"*) ;;
  *) fail nested_asset_name_named ;;
esac
case $out in
  *"skills/better-code-go/templates/.hidden-gate.sh is neither"*) ;;
  *) fail hidden_template_named ;;
esac
case $out in
  *__pycache__*) fail pycache_ignored ;;
esac
echo "PASS nested_and_hidden_templates_named"
rm -rf "$go/lib" "$go/.hidden-gate.sh" "$go/__pycache__"

# A suite that make check does not run is caught too.
sed '/sh scripts\/test-typescript-gates.sh/d' "$root/Makefile" > "$copy/Makefile"
run
case $status:$out in
  1:*"make check does not run scripts/test-typescript-gates.sh"*) echo "PASS unwired_suite_named" ;;
  *) fail unwired_suite_named ;;
esac

# A commented-out recipe line does not count: neither a shell comment in the
# recipe nor a Makefile comment.
tab=$(printf '\t')
sed "s|^${tab}sh scripts/test-typescript-gates.sh\$|${tab}# sh scripts/test-typescript-gates.sh|" \
  "$root/Makefile" > "$copy/Makefile"
grep -q "^${tab}# sh scripts/test-typescript-gates.sh\$" "$copy/Makefile" || {
  echo "FAIL commented_recipe_named: could not comment out the recipe line"; exit 1; }
run
case $status:$out in
  1:*"make check does not run scripts/test-typescript-gates.sh"*) ;;
  *) fail commented_recipe_named ;;
esac
sed "s|^${tab}sh scripts/test-typescript-gates.sh\$|# sh scripts/test-typescript-gates.sh|" \
  "$root/Makefile" > "$copy/Makefile"
run
case $status:$out in
  1:*"make check does not run scripts/test-typescript-gates.sh"*) echo "PASS commented_recipe_named" ;;
  *) fail commented_recipe_named ;;
esac
