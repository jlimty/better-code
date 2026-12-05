#!/bin/sh
# Rule-coverage gate: every rule in the spec has a test named after it.
#
#   <list the test names> | sh scripts/rule-coverage.sh docs/spec.md
#
# Standard input holds test names, one per line: each test's own name only,
# without its file, class, module path, describe titles or parameters. The
# project's `rules` target produces them from the test runner's own listing.
#
# A rule is a spec line in one of two shapes, with an ID such as BOOK-1:
#   - **BOOK-1** A booking's end must be after its start.   (list item, bold ID;
#                                                             "**BOOK-1:**" too)
#   | BOOK-1 | A booking's end must be after its start. |    (table row, first cell)
# Any other mention of an ID in the spec (a cross-reference) is not a rule.
#
# A test name carries a rule's ID when the ID's prefix starts a word (the start
# of the name or a non-alphanumeric character before it), followed by an
# optional "-" or "_" and the number, in any case: BOOK-12 is carried by
# TestCreate_BOOK12_..., test_book_12_..., "BOOK-12: ..." and book12_...,
# but not by book120 or createBook12.
#
# Fails (exit 1) when a rule has no test named after it, when a test name
# carries an ID with a spec prefix that the spec does not define, when a rule
# is defined twice, when the spec defines no rules, or when no test names were
# given. Prints "N rules, M covered" on success and failure alike.
set -eu

die() {
  echo "rule-coverage: $*" >&2
  exit 1
}

[ $# -eq 1 ] || die "usage: rule-coverage.sh SPEC < test-names"
[ -f "$1" ] || die "no such file: $1"

names=$(mktemp)
trap 'rm -f "$names"' EXIT
cat > "$names"

SPEC=$1 awk '
function err(msg) { print "rule-coverage: " msg | "cat 1>&2" }

# rule_id LINE: the ID a rule line defines, or "".
function rule_id(line,   s) {
  if (match(line, /^[ \t]*([-*+]|[0-9]+\.)[ \t]+\*\*[A-Z][A-Z0-9]*-[0-9]+[:.]?\*\*/) ||
      match(line, /^[ \t]*\|[ \t]*(\*\*)?[A-Z][A-Z0-9]*-[0-9]+[:.]?(\*\*)?[ \t]*\|/)) {
    s = substr(line, RSTART, RLENGTH)
    match(s, /[A-Z][A-Z0-9]*-[0-9]+/)
    return substr(s, RSTART, RLENGTH)
  }
  return ""
}

FILENAME == ARGV[1] {
  sub(/\r$/, "")
  id = rule_id($0)
  if (id == "") next
  p = id
  sub(/-[0-9]+$/, "", p)
  n = substr(id, length(p) + 2) + 0
  key = p "-" n
  if (key in rule) dup[key] = 1
  else order[++nrules] = key
  rule[key] = 1
  prefix[tolower(p)] = p
  next
}

{
  sub(/\r$/, "")
  if ($0 ~ /^[ \t]*$/) next
  nnames++
  name = $0
  low = tolower(name)
  for (lp in prefix) {
    # Every occurrence of the prefix in the name, at every offset.
    off = 0
    s = low
    while ((i = index(s, lp)) > 0) {
      at = off + i
      before = (at > 1) ? substr(low, at - 1, 1) : ""
      rest = substr(low, at + length(lp))
      if (before !~ /[a-z0-9]/ && match(rest, /^[-_]?[0-9]+/)) {
        num = substr(rest, RSTART, RLENGTH)
        sub(/^[-_]/, "", num)
        key = prefix[lp] "-" (num + 0)
        if (key in rule) covered[key] = 1
        else if (!((name SUBSEP key) in told)) {
          told[name, key] = 1
          orphans[++norphans] = name " names " key ", which " ENVIRON["SPEC"] " does not define"
        }
      }
      s = substr(s, i + 1)
      off += i
    }
  }
}

END {
  if (nrules == 0) {
    err(ENVIRON["SPEC"] " defines no rules (a rule is \"- **ID** …\" or \"| ID | … |\")")
    exit 1
  }
  if (nnames == 0) {
    err("no test names on standard input")
    exit 1
  }
  bad = 0
  ncovered = 0
  for (k = 1; k <= nrules; k++) {
    key = order[k]
    if (key in dup) { err(key " is defined more than once in " ENVIRON["SPEC"]); bad = 1 }
    if (key in covered) ncovered++
    else { err(key " has no test named after it"); bad = 1 }
  }
  for (k = 1; k <= norphans; k++) { err(orphans[k]); bad = 1 }
  close("cat 1>&2")
  print "rule-coverage: " nrules " rules, " ncovered " covered"
  exit bad
}
' "$1" "$names"
