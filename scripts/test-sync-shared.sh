#!/bin/sh
# Fixture tests for scripts/sync-shared.sh. Each case builds a fresh fixture
# root, runs the script against it, and prints PASS or FAIL. Exits 1 if any
# case failed. Run from anywhere: sh scripts/test-sync-shared.sh
set -eu

here=$(cd "$(dirname "$0")" && pwd)
SYNC="$here/sync-shared.sh"
work=$(mktemp -d)
trap 'rm -rf "$work"' EXIT
failures=0

pass() { echo "PASS $1"; }
fail() { echo "FAIL $1: $2"; failures=$((failures + 1)); }

# make_fixture DIR: two skills, a and b, each with markers for block x.
make_fixture() {
  mkdir -p "$1/shared/blocks" "$1/shared/templates" "$1/skills/a/templates" "$1/skills/b/templates"
  printf 'line one\nline two\n' > "$1/shared/blocks/x.md"
  printf '# required blocks\n\nx\n' > "$1/shared/required-blocks"
  printf 'template\n' > "$1/shared/templates/t.md"
  for s in a b; do
    printf '# %s\nbefore\n<!-- shared:x -->\n<!-- /shared:x -->\nafter\n' "$s" > "$1/skills/$s/SKILL.md"
  done
}

# fresh NAME: prints a new fixture root for case NAME.
fresh() {
  d="$work/$1"
  make_fixture "$d"
  echo "$d"
}

# region FILE: the block lines between the markers.
region() {
  awk '/^<!-- shared:x -->$/ {on=1; next} /^<!-- \/shared:x -->$/ {on=0} on' "$1"
}

sync() { sh "$SYNC" "$1" > /dev/null 2>&1; }
check() { sh "$SYNC" --check "$1"; }

# --- cases ---

r=$(fresh sync_inserts_block)
if sync "$r" \
  && [ "$(region "$r/skills/a/SKILL.md")" = "$(cat "$r/shared/blocks/x.md")" ] \
  && [ "$(head -2 "$r/skills/a/SKILL.md")" = "$(printf '# a\nbefore')" ] \
  && [ "$(tail -1 "$r/skills/a/SKILL.md")" = "after" ]; then
  pass sync_inserts_block
else
  fail sync_inserts_block "block not inserted between markers as expected"
fi

r=$(fresh sync_copies_templates)
if sync "$r" && cmp -s "$r/shared/templates/t.md" "$r/skills/a/templates/t.md"; then
  pass sync_copies_templates
else
  fail sync_copies_templates "template not copied byte for byte"
fi

r=$(fresh sync_is_idempotent)
if sync "$r" && cp -R "$r/skills" "$r/once" && sync "$r" && diff -r "$r/once" "$r/skills" > /dev/null; then
  pass sync_is_idempotent
else
  fail sync_is_idempotent "second sync changed files"
fi

r=$(fresh check_passes_after_sync)
if sync "$r" && check "$r" > /dev/null 2>&1; then
  pass check_passes_after_sync
else
  fail check_passes_after_sync "--check failed right after a sync"
fi

r=$(fresh check_fails_on_hand_edit)
edit_root=$r
if sync "$r"; then
  sed 's/^line two$/line 2 edited/' "$r/skills/b/SKILL.md" > "$r/tmp" && mv "$r/tmp" "$r/skills/b/SKILL.md"
  if out=$(check "$r" 2>&1); then
    fail check_fails_on_hand_edit "--check exited 0"
  elif echo "$out" | grep -q 'skills/b/SKILL.md'; then
    pass check_fails_on_hand_edit
  else
    fail check_fails_on_hand_edit "output does not name skills/b/SKILL.md"
  fi
else
  fail check_fails_on_hand_edit "sync failed"
fi

if grep -qx 'line 2 edited' "$edit_root/skills/b/SKILL.md"; then
  pass check_does_not_modify_tree
else
  fail check_does_not_modify_tree "--check removed the hand edit"
fi

r=$(fresh check_fails_on_template_drift)
if sync "$r"; then
  echo changed >> "$r/skills/a/templates/t.md"
  if check "$r" > /dev/null 2>&1; then
    fail check_fails_on_template_drift "--check exited 0"
  else
    pass check_fails_on_template_drift
  fi
else
  fail check_fails_on_template_drift "sync failed"
fi

# expect_error NAME ROOT PATTERN: sync exits non-zero and stderr matches PATTERN.
expect_error() {
  if err=$(sh "$SYNC" "$2" 2>&1 > /dev/null); then
    fail "$1" "sync exited 0"
  elif ! echo "$err" | grep -q -- "$3"; then
    fail "$1" "stderr does not mention $3: $err"
  else
    pass "$1"
  fi
}

r=$(fresh unknown_block_fails)
printf '<!-- shared:nope -->\n<!-- /shared:nope -->\n' >> "$r/skills/a/SKILL.md"
expect_error unknown_block_fails "$r" nope

r=$(fresh unpaired_marker_fails)
printf '<!-- shared:x -->\n' >> "$r/skills/a/SKILL.md"
expect_error unpaired_marker_fails "$r" skills/a/SKILL.md

r=$(fresh mismatched_close_fails)
printf '<!-- shared:x -->\n<!-- /shared:y -->\n' >> "$r/skills/a/SKILL.md"
expect_error mismatched_close_fails "$r" skills/a/SKILL.md

r=$(fresh malformed_marker_fails)
printf '<!-- shared:x  -->\n' >> "$r/skills/a/SKILL.md"
expect_error malformed_marker_fails "$r" skills/a/SKILL.md

r=$(fresh missing_required_block_fails)
printf '# b\nno markers\n' > "$r/skills/b/SKILL.md"
if err=$(sh "$SYNC" "$r" 2>&1 > /dev/null); then
  fail missing_required_block_fails "sync exited 0"
elif echo "$err" | grep -q 'skills/b' && echo "$err" | grep -q 'block x'; then
  pass missing_required_block_fails
else
  fail missing_required_block_fails "stderr does not name b and x: $err"
fi

# A skill in shared/standalone-skills gets no template and needs no block; the
# others are synced as before.
r=$(fresh standalone_skill_left_alone)
printf '# holds its own text\n\nb\n' > "$r/shared/standalone-skills"
printf '# b\nno markers\n' > "$r/skills/b/SKILL.md"
rmdir "$r/skills/b/templates"
cp -R "$r/skills/b" "$r/before"
if sync "$r" && check "$r" > /dev/null 2>&1 && diff -r "$r/before" "$r/skills/b" > /dev/null \
  && cmp -s "$r/shared/templates/t.md" "$r/skills/a/templates/t.md"; then
  pass standalone_skill_left_alone
else
  fail standalone_skill_left_alone "b changed, a was not synced, or sync or --check failed"
fi

r=$(fresh standalone_skill_with_block_fails)
printf 'b\n' > "$r/shared/standalone-skills"
expect_error standalone_skill_with_block_fails "$r" 'skills/b'

r=$(fresh block_special_chars_verbatim)
printf 'a & b\n\\.out$\n$$entry\n$(x)\n' > "$r/shared/blocks/x.md"
if sync "$r"; then
  region "$r/skills/a/SKILL.md" > "$r/got"
  if cmp -s "$r/shared/blocks/x.md" "$r/got"; then
    pass block_special_chars_verbatim
  else
    fail block_special_chars_verbatim "block text changed: $(cat "$r/got")"
  fi
else
  fail block_special_chars_verbatim "sync failed"
fi

r=$(fresh unlisted_block_fails)
printf 'orphan\n' > "$r/shared/blocks/y.md"
expect_error unlisted_block_fails "$r" 'shared/blocks/y.md'

r=$(fresh listed_block_without_file_fails)
printf 'z\n' >> "$r/shared/required-blocks"
expect_error listed_block_without_file_fails "$r" 'shared/blocks/z.md'

r=$(fresh empty_required_list_fails)
printf '# nothing listed\n' > "$r/shared/required-blocks"
expect_error empty_required_list_fails "$r" 'required-blocks'

# reject_args NAME ARGS...: the script exits non-zero and changes no file.
reject_args() {
  name=$1
  shift
  cp -R "$r/skills" "$r/before"
  if sh "$SYNC" "$@" > /dev/null 2>&1; then
    fail "$name" "exited 0"
  elif ! diff -r "$r/before" "$r/skills" > /dev/null; then
    fail "$name" "files changed"
  else
    pass "$name"
  fi
}

# --check is accepted after ROOT too: it passes on a synced tree, and on a
# stale one it fails and changes no file.
r=$(fresh check_after_root_synced)
if sync "$r" && sh "$SYNC" "$r" --check > /dev/null 2>&1; then
  pass check_after_root_synced
else
  fail check_after_root_synced "ROOT --check failed on a synced tree"
fi

r=$(fresh check_after_root_stale)
reject_args check_after_root_stale "$r" --check

r=$(fresh unknown_option_rejected)
reject_args unknown_option_rejected --chek "$r"

r="$work/with space"
make_fixture "$r"
if sync "$r" && check "$r" > /dev/null 2>&1; then
  pass root_with_spaces
else
  fail root_with_spaces "sync or --check failed under a path with a space"
fi

if [ "$failures" -gt 0 ]; then
  echo "$failures failed"
  exit 1
fi
echo "all passed"
