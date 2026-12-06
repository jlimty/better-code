#!/bin/sh
# The rules gate: every rule in docs/spec.md has a test whose own name carries
# its ID, and no test names an ID the spec lacks. Copy to scripts/rules.sh and
# call it from package.json ("rules": "sh scripts/rules.sh"); it also needs
# scripts/rule-coverage.sh.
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

./node_modules/.bin/vitest list --json="$tmp/list.json" > "$tmp/out.txt" 2>&1 || {
  cat "$tmp/out.txt" >&2
  echo "rules: vitest listing failed" >&2
  exit 1
}

# Each entry's "name" is "<describe titles> > <test title>". The test's own
# title is the text after the last " > ": a describe title does not count. A
# title that itself contains " > " is cut there, which fails loud (the rule
# shows as uncovered).
node -e '
const fs = require("node:fs");
const tests = JSON.parse(fs.readFileSync(process.argv[1], "utf8"));
if (!Array.isArray(tests)) throw new Error("not a JSON array");
for (const t of tests) {
  if (typeof t?.name !== "string") throw new Error("an entry has no name: " + JSON.stringify(t));
  const i = t.name.lastIndexOf(" > ");
  console.log((i < 0 ? t.name : t.name.slice(i + 3)).replace(/\r?\n/g, " "));
}
' "$tmp/list.json" > "$tmp/names.txt" 2> "$tmp/err.txt" || {
  cat "$tmp/err.txt" >&2
  echo "rules: vitest listing failed (output is not the expected JSON)" >&2
  exit 1
}

sh scripts/rule-coverage.sh docs/spec.md < "$tmp/names.txt"
