#!/bin/sh
# The secrets gate: gitleaks over git history and over the working tree, so a
# secret is caught before it is committed. Copy to scripts/secrets.sh and run
# it from the repository root (the worktree allowlist matches relative paths).
#
# It needs no Docker and no installation. gitleaks is a single binary:
#   1. the release pinned in tools/gitleaks/checksums.txt, downloaded once to
#      a cache folder and checked against that file's SHA-256;
#   2. if that cannot be fetched, a `gitleaks` already on PATH, with a note
#      that it is not the pinned release;
#   3. if there is none, the gate is not run. Locally that is reported and
#      does not fail; in CI (the CI variable is set) it fails.
# A checksum mismatch always fails: it is never a reason to fall back.
#
# tools/gitleaks/checksums.txt is the release's own gitleaks_X.Y.Z_checksums.txt.
# To move to a new release, replace it with that release's file.
#
#   GITLEAKS_CACHE     where the binary is kept (default: the user cache folder)
#   GITLEAKS_BASE_URL  a mirror of the release downloads
set -eu

pins=tools/gitleaks/checksums.txt
[ -f "$pins" ] || { echo "secrets: $pins is missing" >&2; exit 1; }
git rev-parse --git-dir > /dev/null 2>&1 || { echo "secrets: not a git repository" >&2; exit 1; }

version=$(sed -n 's/^[0-9a-f]\{64\}  gitleaks_\([0-9][0-9.]*\)_.*/\1/p' "$pins" | head -n 1)
[ -n "$version" ] || { echo "secrets: no gitleaks release named in $pins" >&2; exit 1; }

exe=gitleaks
ext=tar.gz
case $(uname -s) in
  Darwin) os=darwin ;;
  Linux) os=linux ;;
  MINGW* | MSYS* | CYGWIN*) os=windows; exe=gitleaks.exe; ext=zip ;;
  *) os= ;;
esac
case $(uname -m) in
  arm64 | aarch64) arch=arm64 ;;
  x86_64 | amd64) arch=x64 ;;
  armv7*) arch=armv7 ;;
  armv6*) arch=armv6 ;;
  i386 | i686) arch=x32 ;;
  *) arch= ;;
esac

asset=gitleaks_${version}_${os}_${arch}.$ext
want=$(awk -v f="$asset" '$2 == f { print $1 }' "$pins")
# A minimal container may leave HOME unset: say what to set, not "unbound variable".
cache=${GITLEAKS_CACHE:-${XDG_CACHE_HOME:-${HOME:?is not set; set GITLEAKS_CACHE to a cache directory}/.cache}/gitleaks-pinned}/$version-$os-$arch
base=${GITLEAKS_BASE_URL:-https://github.com/gitleaks/gitleaks/releases/download}

sha256() {
  if command -v sha256sum > /dev/null 2>&1; then
    sha256sum "$1" | cut -d' ' -f1
  elif command -v shasum > /dev/null 2>&1; then
    shasum -a 256 "$1" | cut -d' ' -f1
  else
    return 1
  fi
}

# fetch: puts the pinned binary at $cache/$exe. Returns 1 when it cannot be
# fetched (no release for this platform, no network, no tool to check it);
# exits when the download does not match its checksum.
fetch() {
  [ -n "$want" ] || { why="no pinned release for this platform ($asset)"; return 1; }
  command -v curl > /dev/null 2>&1 || { why="curl not found"; return 1; }
  mkdir -p "$cache" || { why="cannot create $cache"; return 1; }
  tmp=$cache/download.$$
  rm -rf "$tmp"
  mkdir "$tmp"
  curl -fsSL --retry 2 -o "$tmp/$asset" "$base/v$version/$asset" || {
    rm -rf "$tmp"; why="download of $asset failed"; return 1; }
  got=$(sha256 "$tmp/$asset") || { rm -rf "$tmp"; why="no sha256sum or shasum to check the download"; return 1; }
  if [ "$got" != "$want" ]; then
    rm -rf "$tmp"
    echo "secrets: checksum mismatch for $asset: got $got, $pins has $want" >&2
    exit 1
  fi
  if [ "$ext" = zip ] && command -v unzip > /dev/null 2>&1; then
    unzip -q -o "$tmp/$asset" "$exe" -d "$tmp"
  else
    tar -xf "$tmp/$asset" -C "$tmp" "$exe"
  fi || { rm -rf "$tmp"; why="cannot unpack $asset"; return 1; }
  chmod +x "$tmp/$exe"
  mv -f "$tmp/$exe" "$cache/$exe"
  rm -rf "$tmp"
}

why=
if [ -x "$cache/$exe" ]; then
  gitleaks=$cache/$exe
elif fetch; then
  gitleaks=$cache/$exe
elif command -v gitleaks > /dev/null 2>&1; then
  gitleaks=gitleaks
  echo "secrets: $why; using the gitleaks on PATH ($(gitleaks version 2> /dev/null || echo unknown version)), not the pinned $version" >&2
elif [ -n "${CI:-}" ]; then
  echo "secrets: $why, and no gitleaks on PATH. In CI this gate does not skip." >&2
  exit 1
else
  echo "secrets: not run: $why, and no gitleaks on PATH. CI runs this gate; a secret committed here is not caught until then." >&2
  # A check command that lists skipped gates reads this file (TypeScript's
  # scripts/check.sh sets it).
  [ -z "${CHECK_NOT_RUN:-}" ] || echo secrets >> "$CHECK_NOT_RUN"
  exit 0
fi

"$gitleaks" git --redact -v .
"$gitleaks" dir --redact -v --config scripts/gitleaks-worktree.toml .
