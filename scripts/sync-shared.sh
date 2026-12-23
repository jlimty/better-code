#!/bin/sh
# Writes the language-neutral text in shared/ into every skill.
#
#   sh scripts/sync-shared.sh [--check] [ROOT]
#
# --check and ROOT may come in either order. ROOT defaults to the repository root. For every skills/*/ directory:
#   - each file in shared/templates/ is copied into the skill's templates/;
#   - in each .md file, the lines between `<!-- shared:NAME -->` and
#     `<!-- /shared:NAME -->` are replaced by the lines of
#     shared/blocks/NAME.md, byte for byte;
#   - every block named in shared/required-blocks must appear in the skill.
# A skill named in shared/standalone-skills is left alone and may not use a
# shared block.
# --check changes nothing: it syncs a temporary copy, prints the diff, and
# exits 1 if a sync would change anything. Any error exits 1.
set -eu

die() {
  echo "sync-shared: $*" >&2
  exit 1
}

check=0
root_arg=
for arg in "$@"; do
  case $arg in
    --check) check=1 ;;
    -*) die "unknown option $arg (usage: sync-shared.sh [--check] [ROOT])" ;;
    *)
      [ -z "$root_arg" ] || die "more than one ROOT given (usage: sync-shared.sh [--check] [ROOT])"
      root_arg=$arg
      ;;
  esac
done
root=$(cd "${root_arg:-$(dirname "$0")/..}" && pwd)

# sync_tree ROOT: syncs ROOT/shared into ROOT/skills in place.
sync_tree() {
  r=$1
  [ -f "$r/shared/required-blocks" ] || die "missing shared/required-blocks"
  required="$scratch/required"
  sed -e 's/#.*//' -e 's/[[:space:]]*$//' "$r/shared/required-blocks" > "$scratch/required-raw"
  grep -v '^$' "$scratch/required-raw" > "$required" || [ $? -eq 1 ]
  [ -s "$required" ] || die "shared/required-blocks lists no blocks"
  # The list and shared/blocks/ must match exactly, so no block goes unenforced.
  while IFS= read -r name; do
    [ -f "$r/shared/blocks/$name.md" ] || die "shared/required-blocks lists $name, but shared/blocks/$name.md does not exist"
  done < "$required"
  for b in "$r"/shared/blocks/*.md; do
    [ -f "$b" ] || continue
    name=$(basename "$b" .md)
    grep -qxF -- "$name" "$required" || die "shared/blocks/$name.md is not listed in shared/required-blocks"
  done
  standalone="$scratch/standalone"
  : > "$standalone"
  if [ -f "$r/shared/standalone-skills" ]; then
    sed -e 's/#.*//' -e 's/[[:space:]]*$//' "$r/shared/standalone-skills" > "$standalone"
  fi
  count=0
  for skill in "$r"/skills/*/; do
    [ -d "$skill" ] || continue
    skill=${skill%/}
    if grep -qxF -- "${skill##*/}" "$standalone"; then
      if grep -rqE '<!-- /?shared:' "$skill"; then
        die "${skill#"$r"/}: listed in shared/standalone-skills, but it uses a shared block"
      fi
      continue
    fi
    count=$((count + 1))

    if [ -d "$r/shared/templates" ]; then
      mkdir -p "$skill/templates"
      for t in "$r"/shared/templates/*; do
        [ -f "$t" ] || continue
        dest="$skill/templates/$(basename "$t")"
        cmp -s "$t" "$dest" || cp "$t" "$dest"
      done
    fi

    list="$scratch/files"
    find "$skill" -type f -name '*.md' | sort > "$list"
    while IFS= read -r f; do
      out="$scratch/out"
      if ! REL="${f#"$r"/}" BLOCKS="$r/shared/blocks" awk -f "$scratch/inject.awk" "$f" > "$out"; then
        exit 1
      fi
      cmp -s "$out" "$f" || cp "$out" "$f"
    done < "$list"

    while IFS= read -r name; do
      found=0
      while IFS= read -r f; do
        if grep -qxF -- "<!-- shared:$name -->" "$f"; then
          found=1
          break
        fi
      done < "$list"
      [ "$found" -eq 1 ] || die "${skill#"$r"/}: missing required block $name"
    done < "$required"
  done
  echo "synced $count skills"
}

scratch=$(mktemp -d)
trap 'rm -rf "$scratch"' EXIT

# Paths come in through ENVIRON, not -v, so backslashes in them survive.
# Block lines are printed as read; no sub/gsub, so & and \ survive too.
cat > "$scratch/inject.awk" <<'AWK'
function fail(msg) {
  printf "sync-shared: %s:%d: %s\n", ENVIRON["REL"], NR, msg > "/dev/stderr"
  failed = 1
  exit 1
}
{
  line = $0
  if (index(line, "<!-- shared:") == 0 && index(line, "<!-- /shared:") == 0) {
    if (open == "") print line
    next
  }
  if (line ~ /^<!-- shared:[a-z0-9-]+ -->$/) {
    name = substr(line, 13, length(line) - 16)
    if (open != "") fail("block " name " opens inside block " open)
    file = ENVIRON["BLOCKS"] "/" name ".md"
    if ((getline b < file) < 0) fail("unknown block " name " (no shared/blocks/" name ".md)")
    close(file)
    print line
    while ((getline b < file) > 0) print b
    close(file)
    open = name
    opened = NR
    next
  }
  if (line ~ /^<!-- \/shared:[a-z0-9-]+ -->$/) {
    name = substr(line, 14, length(line) - 17)
    if (open == "") fail("block " name " closes without opening")
    if (name != open) fail("block " name " closes, but block " open " is open")
    open = ""
    print line
    next
  }
  fail("malformed marker: " line)
}
END {
  if (failed) exit 1
  if (open != "") {
    printf "sync-shared: %s:%d: block %s never closes\n", ENVIRON["REL"], opened, open > "/dev/stderr"
    exit 1
  }
}
AWK

if [ "$check" -eq 0 ]; then
  sync_tree "$root"
  exit 0
fi

copy="$scratch/copy"
mkdir "$copy"
cp -R "$root/shared" "$copy/shared"
cp -R "$root/skills" "$copy/skills"
sync_tree "$copy" > /dev/null
if ! (cd "$root" && diff -ru skills "$copy/skills"); then
  die "skills are out of date with shared/: run scripts/sync-shared.sh"
fi
