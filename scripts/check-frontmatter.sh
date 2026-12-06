#!/bin/sh
# Checks every skills/*/SKILL.md frontmatter the way a strict YAML parser reads
# it, without needing one installed.
#
#   sh scripts/check-frontmatter.sh [ROOT]
#
# The file starts with "---", then "name: <folder name>", then one
# "description: <text>" line, then "---". name and description are plain
# (unquoted) scalars, so the description must not contain ": " or " #", which
# end a plain scalar, and must be at most 1024 characters. Exits 1 on any
# violation.
set -eu

root=$(cd "${1:-$(dirname "$0")/..}" && pwd)
failures=0
bad() {
  echo "check-frontmatter: $1: $2" >&2
  failures=$((failures + 1))
}

count=0
for f in "$root"/skills/*/SKILL.md; do
  [ -f "$f" ] || continue
  count=$((count + 1))
  rel=${f#"$root"/}
  folder=$(basename "$(dirname "$f")")
  l1=$(sed -n 1p "$f")
  l2=$(sed -n 2p "$f")
  l3=$(sed -n 3p "$f")
  l4=$(sed -n 4p "$f")
  [ "$l1" = "---" ] || bad "$rel" "line 1 is not ---"
  [ "$l2" = "name: $folder" ] || bad "$rel" "line 2 is not 'name: $folder'"
  [ "$l4" = "---" ] || bad "$rel" "line 4 is not --- (the description must be one line)"
  case $l3 in
    "description: "*) ;;
    *) bad "$rel" "line 3 is not 'description: <text>'"; continue ;;
  esac
  text=${l3#description: }
  # Spaces after the key are not part of the value.
  text=${text#"${text%%[! ]*}"}
  case $text in
    *": "* | *" #"* | *:) bad "$rel" "the description contains ': ' or ' #' (or ends with ':'), which a plain YAML scalar cannot hold" ;;
  esac
  case $text in
    "" | [\"\'\>\|\&\*\!\%\@\`\[\{\?\#-]*) bad "$rel" "the description is empty or starts with a character YAML treats specially" ;;
  esac
  [ "${#text}" -le 1024 ] || bad "$rel" "the description is ${#text} characters; the limit is 1024"
done

[ "$count" -gt 0 ] || bad "$root" "no skills/*/SKILL.md found"
if [ "$failures" -gt 0 ]; then
  exit 1
fi
echo "frontmatter ok in $count skills"
