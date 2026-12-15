#!/bin/sh
# Every skills/*/SKILL.md stays under 20,000 bytes. After a compaction, Claude
# Code puts back only the start of each skill it had loaded: the first 5,000
# tokens (https://code.claude.com/docs/en/skills). 20,000 bytes is close to
# that, not exact. An agent has what lies past it only if it reads the file
# again. Move text that only some projects need into references/ instead.
#
#   sh scripts/check-skill-size.sh [ROOT]
#
# Exits 1 and names each file at or over the limit.
set -eu

root=$(cd "${1:-$(dirname "$0")/..}" && pwd)
limit=20000
failures=0
count=0
for f in "$root"/skills/*/SKILL.md; do
  [ -f "$f" ] || continue
  count=$((count + 1))
  size=$(wc -c < "$f")
  if [ "$size" -ge "$limit" ]; then
    echo "check-skill-size: ${f#"$root"/}: $size bytes; it must stay under $limit" >&2
    failures=$((failures + 1))
  fi
done

[ "$count" -gt 0 ] || { echo "check-skill-size: $root: no skills/*/SKILL.md found" >&2; exit 1; }
[ "$failures" -eq 0 ] || exit 1
echo "skill size ok in $count skills"
