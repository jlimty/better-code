#!/bin/sh
# Rule-coverage gate: every rule in the spec has a test named after it. The
# earlier skills copied it into projects. Only the tests of handoff-probe.sh and
# eval-agent.sh use it now.
#
#   <list the test names> | sh scripts/rule-coverage.sh docs/spec.md
#
# Where the rules live in several documents (dated design notes, say), name
# each current one; their rules are added together:
#
#   ... | sh scripts/rule-coverage.sh docs/design/rates.md docs/design/holds.md
#
# Name files, not a folder, so a note that is no longer current can be left
# off the list. Each file named must define at least one rule, so a note that
# loses its IDs fails instead of dropping out unnoticed, and a file may be
# named only once.
#
# Standard input holds test names, one per line: each test's own name only,
# without its file, class, module path, describe titles or parameters. The
# project's `rules` target produces them from the test runner's own listing,
# which leaves out skipped, ignored, disabled and todo tests.
#
# A rule is a spec line in one of two shapes, with an ID such as BOOK-1:
#   - **BOOK-1** A booking's end must be after its start.
#       a list item (-, *, +, 1. or 1)) whose bold label starts with the ID:
#       "**BOOK-1:**" and "**BOOK-1 End after start:**" are fine, and so are
#       a task box ("- [ ] **BOOK-1**") and a blockquote ("> ")
#   | BOOK-1 | A booking's end must be after its start. |
#       a table row whose first cell is the ID, bold or not, or starts with
#       the ID and a space or punctuation ("| BOOK-1 — End after start |")
# Any other mention of an ID in the spec (a cross-reference), and anything
# inside a fenced code block, is not a rule. IDs compare by number, so
# BOOK-01 is BOOK-1. A fence opens with ``` or ~~~ (or a longer run) and
# closes only on a run of the same character at least as long, with nothing
# but whitespace after it, as in CommonMark: a shorter or other fence inside
# an example does not close it. An unclosed fence fails the gate with the line
# it opened on, instead of hiding every rule after it.
#
# A test name carries a rule's ID when the ID's prefix starts a word (the start
# of the name or a non-alphanumeric character before it), followed by an
# optional "-" or "_" and the number, in any case: BOOK-12 is carried by
# TestCreate_BOOK12_..., test_book_12_..., "BOOK-12: ..." and book12_...,
# but not by book120 or createBook12. Where two spec prefixes fit, the longer
# wins: with rules BOOK-2 and BOOK2-1, "book2_1" carries BOOK2-1 only.
#
# Fails (exit 1) when a rule has no test named after it, when a test name
# carries an ID with a spec prefix that the spec does not define, when a rule
# is defined twice (in one file or across files), when a code fence is never
# closed, when a spec file defines no rules, when a file is named twice, when
# no test names were
# given, or on any other error. Once the spec and the names are read, prints
# "rule-coverage: N rules, M covered".
set -eu

die() {
  echo "rule-coverage: $*" >&2
  exit 1
}

[ $# -ge 1 ] || die "usage: rule-coverage.sh SPEC... < test-names"
# label names the spec files in messages: "docs/spec.md", or
# "docs/a.md, docs/b.md".
label=
for spec in "$@"; do
  [ -f "$spec" ] || die "no such file: $spec"
  [ -r "$spec" ] || die "cannot read $spec"
  case " $label, " in *" $spec, "*) die "$spec is named more than once" ;; esac
  label=${label:+$label, }$spec
done

# An explicit template: without one, macOS mktemp ignores TMPDIR, and the
# gate fails where only TMPDIR is writable (sandboxes, some CI runners).
names=$(mktemp "${TMPDIR:-/tmp}/rule-coverage.XXXXXX")
trap 'rm -f "$names"' EXIT
trap 'exit 1' HUP INT TERM
cat > "$names"

# awk reads an operand such as "spec=v2.md" as a variable assignment, so each
# spec path gets a ./ in front where it has no leading / or ./ already.
for spec in "$@"; do
  shift
  case $spec in
    /* | ./* | ../*) set -- "$@" "$spec" ;;
    *) set -- "$@" "./$spec" ;;
  esac
done

NSPEC=$# SPEC=$label NAMES=$names awk '
function err(msg) { print "rule-coverage: " msg | "cat 1>&2" }

# num(DIGITS): the number without leading zeros, compared as a string so long
# numbers stay exact.
function num(d) {
  sub(/^0+/, "", d)
  return d == "" ? "0" : d
}

# rule_id(LINE): the ID a rule line defines, or "".
function rule_id(line,   s) {
  sub(/^[ \t]*(>[ \t]*)*/, "", line)
  if (match(line, /^([-*+]|[0-9]+[.)])[ \t]+(\[[ xX]\][ \t]+)?\*\*[A-Z][A-Z0-9]*-[0-9]+([^0-9A-Za-z*][^*]*)?\*\*/) ||
      match(line, /^(\|[ \t]*)?(\*\*)?[A-Z][A-Z0-9]*-[0-9]+[:.]?(\*\*)?[:.]?[ \t]*\|/) ||
      match(line, /^\|[ \t]*(\*\*)?[A-Z][A-Z0-9]*-[0-9]+[^0-9A-Za-z|][^|]*\|/)) {
    s = substr(line, RSTART, RLENGTH)
    match(s, /[A-Z][A-Z0-9]*-[0-9]+/)
    return substr(s, RSTART, RLENGTH)
  }
  return ""
}

BEGIN { bom = "\357\273\277" }

# fence_open(): reports a fence left open in the file just read.
function fence_open() {
  err(fencefile ": the code fence opened on line " opened " is never closed (close it with " fence " or a longer run of the same character)")
  failed = 1
  exit 1
}

FNR == 1 && fence != "" { fence_open() }

FILENAME != ENVIRON["NAMES"] {
  sub(/\r$/, "")
  # A UTF-8 byte-order mark, which Windows editors write, before line 1.
  # index and length count in the same unit, bytes or characters.
  if (FNR == 1 && index($0, bom) == 1) $0 = substr($0, length(bom) + 1)
  # Lines inside a fenced code block are examples, not rules. A fence closes
  # only on a run of its own character at least as long as the opening run,
  # with nothing but whitespace after it, so a shorter or other fence inside
  # an example stays example text.
  if (fence != "") {
    line = $0
    sub(/^[ \t]*/, "", line)
    if (index(line, fence) == 1) {
      sub(/^`+|^~+/, "", line)
      if (line ~ /^[ \t]*$/) fence = ""
    }
    next
  }
  if (match($0, /^[ \t]*(```+|~~~+)/)) {
    fence = substr($0, RSTART, RLENGTH)
    sub(/^[ \t]*/, "", fence)
    opened = FNR
    fencefile = FILENAME
    sub(/^\.\//, "", fencefile)
    next
  }
  id = rule_id($0)
  if (id == "") next
  p = id
  sub(/-[0-9]+$/, "", p)
  key = p "-" num(substr(id, length(p) + 2))
  file = FILENAME
  sub(/^\.\//, "", file)
  if (key in rule) {
    dup[key] = 1
    if (index(" " where[key] " ", " " file " ") == 0) where[key] = where[key] " and " file
  } else {
    order[++nrules] = key
    where[key] = file
  }
  hasrule[FILENAME] = 1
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
  n = length(low)
  for (at = 1; at <= n; at++) {
    # An ID starts a word: the start of the name or a non-alphanumeric
    # character before it.
    if (at > 1 && substr(low, at - 1, 1) ~ /[a-z0-9]/) continue
    # The longest spec prefix here that a number follows, so BOOK2-1 wins
    # over BOOK-2 in "book2_1".
    best = ""
    for (lp in prefix) {
      if (length(lp) <= length(best) || substr(low, at, length(lp)) != lp) continue
      if (match(substr(low, at + length(lp)), /^[-_]?[0-9]+/)) { best = lp; digits = substr(low, at + length(lp) + RSTART - 1, RLENGTH) }
    }
    if (best == "") continue
    sub(/^[-_]/, "", digits)
    key = prefix[best] "-" num(digits)
    if (key in rule) covered[key] = 1
    else if (!((name SUBSEP key) in told)) {
      told[name, key] = 1
      orphans[++norphans] = name " names " key ", which " (ENVIRON["NSPEC"] > 1 ? "none of " ENVIRON["SPEC"] " defines" : ENVIRON["SPEC"] " does not define")
    }
  }
}

END {
  if (failed) exit 1
  if (fence != "") fence_open()
  # Every spec file named must define a rule: ARGV holds the spec files, then
  # the names file.
  norules = 0
  for (i = 1; i < ARGC - 1; i++) {
    if (ARGV[i] in hasrule) continue
    f = ARGV[i]
    sub(/^\.\//, "", f)
    err(f " defines no rules (a rule is \"- **ID** …\" or \"| ID | … |\", the ID first)")
    norules = 1
  }
  if (norules) exit 1
  if (nnames == 0) {
    err("no test names on standard input")
    exit 1
  }
  bad = 0
  ncovered = 0
  for (k = 1; k <= nrules; k++) {
    key = order[k]
    if (key in dup) { err(key " is defined more than once in " where[key]); bad = 1 }
    if (key in covered) ncovered++
    else { err(key " has no test named after it"); bad = 1; uncovered = 1 }
  }
  if (uncovered) err("a skipped, ignored, disabled or todo test is not listed, so it covers no rule")
  for (k = 1; k <= norphans; k++) { err(orphans[k]); bad = 1 }
  close("cat 1>&2")
  print "rule-coverage: " nrules " rules, " ncovered " covered"
  exit bad
}
' "$@" "$names"
