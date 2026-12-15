#!/bin/sh
# Every skills/*/SKILL.md stays under 16,000 bytes, and every reference file
# under skills/*/references/*.md stays under 18,000 bytes. After a compaction,
# Claude Code puts back only the first 5,000 tokens of each skill it had loaded
# (https://code.claude.com/docs/en/skills). Empirical traces on this repo's
# markdown run ~2.8-3.2 bytes per Claude token, so 16,000 bytes gives genuine
# headroom near 5,000 tokens, and the reference ceiling stops bloat from simply
# migrating into one monolithic reference file.
#
#   sh scripts/check-skill-size.sh [ROOT]
#
# Exits 1 and names each file at or over its limit.
set -eu

root=$(cd "${1:-$(dirname "$0")/..}" && pwd)
skill_limit=16000
ref_limit=18000
failures=0
count=0
ref_count=0
for f in "$root"/skills/*/SKILL.md; do
  [ -f "$f" ] || continue
  count=$((count + 1))
  size=$(wc -c < "$f")
  if [ "$size" -ge "$skill_limit" ]; then
    echo "check-skill-size: ${f#"$root"/}: $size bytes; it must stay under $skill_limit" >&2
    failures=$((failures + 1))
  fi
done
for f in "$root"/skills/*/references/*.md; do
  [ -f "$f" ] || continue
  ref_count=$((ref_count + 1))
  size=$(wc -c < "$f")
  if [ "$size" -ge "$ref_limit" ]; then
    echo "check-skill-size: ${f#"$root"/}: $size bytes; it must stay under $ref_limit" >&2
    failures=$((failures + 1))
  fi
done

[ "$count" -gt 0 ] || { echo "check-skill-size: $root: no skills/*/SKILL.md found" >&2; exit 1; }
[ "$failures" -eq 0 ] || exit 1
echo "skill size ok in $count skills ($ref_count references)"
