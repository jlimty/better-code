#!/bin/sh
# The rules gate: every rule in docs/spec.md has a test whose own name carries
# its ID, and no test names an ID the spec lacks. Copy to scripts/rules.sh and
# call it from package.json ("rules": "sh scripts/rules.sh"); it also needs
# scripts/rule-coverage.sh.
#
# With no config argument the default Vitest config is listed. Where the check
# also runs another one, name every config the check runs, the default included:
#   "rules": "sh scripts/rules.sh vitest.config.ts vitest.race.config.ts"
# Their test names are added together. Otherwise a rule tested only under the
# second config shows as uncovered. Listing runs no test, so a config whose
# tests need a database can be listed without one.
#
# The default spec is docs/spec.md. Where the rules live in another file or in
# several documents, pass each current one with --spec (repeatable), or list
# them space-separated in RULE_SPECS (--spec takes precedence over RULE_SPECS):
#   "rules": "sh scripts/rules.sh --spec docs/design/rates.md --spec docs/design/holds.md"
#   "rules": "sh scripts/rules.sh --spec docs/design/rates.md vitest.config.ts vitest.race.config.ts"
# A glob such as docs/design/*.md is not expanded: name each file.
#
# The listing comes from `vitest list --json=<file>`, so its exit status is kept:
# a pipe would lose it, and a test file that does not compile would look like
# "no test names". Vitest writes the JSON to the file, not to stdout, where a
# config or setup file may print too (dotenv logs a line by default). Run from
# the repository root, after
# `npm ci`: Vitest runs from node_modules, never through npx, which could fetch
# and run a package that is not in the lock file.
set -eu

# An explicit template: without one, macOS mktemp ignores TMPDIR, and the
# gate fails where only TMPDIR is writable (sandboxes, some CI runners).
tmp=$(mktemp -d "${TMPDIR:-/tmp}/rules.XXXXXX")
trap 'rm -rf "$tmp"' EXIT
trap 'exit 1' HUP INT TERM

: > "$tmp/specs"
: > "$tmp/configs"
while [ $# -gt 0 ]; do
  case $1 in
    --spec)
      [ $# -ge 2 ] && [ -n "$2" ] || { echo "rules: --spec needs a file path" >&2; exit 2; }
      printf '%s\n' "$2" >> "$tmp/specs"
      shift 2
      ;;
    --spec=*)
      val=${1#--spec=}
      [ -n "$val" ] || { echo "rules: --spec needs a file path" >&2; exit 2; }
      printf '%s\n' "$val" >> "$tmp/specs"
      shift
      ;;
    --)
      shift
      while [ $# -gt 0 ]; do
        printf '%s\n' "$1" >> "$tmp/configs"
        shift
      done
      ;;
    -*)
      echo "rules: unknown option $1 (usage: sh scripts/rules.sh [--spec FILE]... [VITEST-CONFIG...])" >&2
      exit 2
      ;;
    *)
      printf '%s\n' "$1" >> "$tmp/configs"
      shift
      ;;
  esac
done

if [ ! -s "$tmp/specs" ]; then
  if [ -n "${RULE_SPECS:-}" ]; then
    set -f # no globbing: each word is one file name
    # shellcheck disable=SC2086 # RULE_SPECS is space-separated file paths
    set -- $RULE_SPECS
    set +f
    [ $# -gt 0 ] || { echo "rules: RULE_SPECS names no spec file" >&2; exit 2; }
    for spec in "$@"; do
      printf '%s\n' "$spec" >> "$tmp/specs"
    done
  else
    printf '%s\n' "docs/spec.md" > "$tmp/specs"
  fi
fi

# list [CONFIG]: writes that config's listing, the default config's with none.
n=0
list() {
  n=$((n + 1))
  if [ $# -eq 0 ]; then
    ./node_modules/.bin/vitest list --json="$tmp/list-$n.json" > "$tmp/out.txt" 2>&1 && return 0
  else
    ./node_modules/.bin/vitest list -c "$1" --json="$tmp/list-$n.json" > "$tmp/out.txt" 2>&1 && return 0
  fi
  cat "$tmp/out.txt" >&2
  echo "rules: vitest listing failed${1:+ ($1)}" >&2
  exit 1
}
if [ -s "$tmp/configs" ]; then
  while IFS= read -r config; do
    list "$config"
  done < "$tmp/configs"
else
  list
fi

# Each entry's "name" is "<describe titles> > <test title>". The test's own
# title is the text after the last " > ": a describe title does not count. A
# title that itself contains " > " is cut there, which fails loud (the rule
# shows as uncovered).
node -e '
const fs = require("node:fs");
const tests = process.argv.slice(1).flatMap((file) => {
  const list = JSON.parse(fs.readFileSync(file, "utf8"));
  if (!Array.isArray(list)) throw new Error("not a JSON array");
  return list;
});
for (const t of tests) {
  if (typeof t?.name !== "string") throw new Error("an entry has no name: " + JSON.stringify(t));
  const i = t.name.lastIndexOf(" > ");
  console.log((i < 0 ? t.name : t.name.slice(i + 3)).replace(/\r?\n/g, " "));
}
' "$tmp"/list-*.json > "$tmp/names.txt" 2> "$tmp/err.txt" || {
  cat "$tmp/err.txt" >&2
  echo "rules: vitest listing failed (output is not the expected JSON)" >&2
  exit 1
}

set --
while IFS= read -r spec; do
  if [ $# -eq 0 ]; then
    set -- "$spec"
  else
    set -- "$@" "$spec"
  fi
done < "$tmp/specs"
sh scripts/rule-coverage.sh "$@" < "$tmp/names.txt"
