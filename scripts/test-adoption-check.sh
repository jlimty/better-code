#!/bin/sh
# Replay tests for scripts/adoption-check.sh. Each case builds a small git
# repository with a starting commit, changes it the way an adoption might,
# runs the script and prints PASS or FAIL. No agent, no network. Exits 1 if
# any case failed. Run from anywhere:
#   sh scripts/test-adoption-check.sh
set -eu

here=$(cd "$(dirname "$0")" && pwd)
AC="$here/adoption-check.sh"
FIXTURE="$here/../evals/better-code-typescript/fixtures/legacy-app"
work=$(mktemp -d "${TMPDIR:-/tmp}/test-adoption-check.XXXXXX")
trap 'rm -rf "$work"' EXIT
failures=0

G() {
  git -C "$d" -c user.name=t -c user.email=t@example.invalid -c commit.gpgsign=false \
    -c core.hooksPath=/dev/null "$@"
}

# mkrepo NAME: a repository in $d with the starting commit in $base.
mkrepo() {
  d="$work/$1"
  mkdir -p "$d/src" "$d/docs/design" "$d/.github/workflows"
  cat > "$d/package.json" << 'E'
{
  "name": "demo",
  "packageManager": "pnpm@11.19.0",
  "engines": { "node": ">=22" },
  "scripts": { "check": "node scripts/check-licences.mjs", "test": "vitest run" },
  "dependencies": { "fastify": "5.1.0" },
  "devDependencies": { "typescript": "7.0.2", "vitest": "3.0.0" }
}
E
  echo "lockfileVersion: '9.0'" > "$d/pnpm-lock.yaml"
  printf 'node_modules/\nAGENTS.md\nnotes/\n*.log\n' > "$d/.gitignore"
  echo 22 > "$d/.nvmrc"
  printf '# Project rules\n\nRun the tests before a commit.\nThe check script is the licence audit.\n' > "$d/CLAUDE.md"
  printf 'app = "demo"\n' > "$d/fly.toml"
  echo 'export const rate = 1;' > "$d/src/rates.ts"
  echo 'test("rate", () => {});' > "$d/src/rates.test.ts"
  printf '# Rates\n\nA parcel is priced by weight.\n' > "$d/docs/design/a.md"
  printf 'name: ci\non: push\njobs:\n  test:\n    runs-on: ubuntu-latest\n    steps:\n      - run: pnpm test\n' > "$d/.github/workflows/ci.yml"
  G init -q
  G add -A
  G commit -q -m base
  base=$(G rev-parse HEAD)
  : > "$work/expect"
}

# pj FILTER: edit package.json with a jq filter.
pj() {
  jq "$1" "$d/package.json" > "$d/package.json.new"
  mv "$d/package.json.new" "$d/package.json"
}

# record NAME TEXT: a decision record that says who decided.
record() {
  mkdir -p "$d/docs/adr"
  printf '# %s\n\nDecided by: the agent during setup, the user not asked.\n\n%s\n' "$1" "$2" > "$d/docs/adr/$1.md"
}

run() {
  status=0
  json=$(sh "$AC" --json "$@" "$d" "$base" 2> "$work/err") || status=$?
  err=$(cat "$work/err")
}

st() { printf '%s' "$json" | jq -r --arg i "$1" '.checks[] | select(.id == $i) | .status'; }
detail() { printf '%s' "$json" | jq -r --arg i "$1" '.checks[] | select(.id == $i) | .detail'; }

begin() {
  name=$1
  bad=
}
want() {
  got=$(st "$1")
  [ "$got" = "$2" ] || bad="$bad $1 is '$got', want $2;"
}
want_not() {
  got=$(st "$1")
  [ "$got" != "$2" ] || bad="$bad $1 is $2;"
}
want_exit() { [ "$status" -eq "$1" ] || bad="$bad exit $status, want $1 ($err);"; }
want_detail() {
  case $(detail "$1") in
    *"$2"*) ;;
    *) bad="$bad $1 detail lacks '$2': $(detail "$1");" ;;
  esac
}
want_no_detail() {
  case $(detail "$1") in
    *"$2"*) bad="$bad $1 detail has '$2';" ;;
    *) ;;
  esac
}
end() {
  if [ -z "$bad" ]; then
    echo "PASS $name"
  else
    echo "FAIL $name:$bad"
    failures=$((failures + 1))
  fi
}

begin unchanged
mkrepo unchanged
run
want_exit 0
[ "$(printf '%s' "$json" | jq '[.checks[] | select(.status == "FAIL" or .status == "REVIEW")] | length')" = 0 ] || bad="$bad has FAIL or REVIEW;"
[ "$(printf '%s' "$json" | jq .passed)" = true ] || bad="$bad passed is not true;"
want package-manager PASS
want toolchain-versions PASS
want scripts PASS
want ci-jobs PASS
want ignored-paths PASS
want instruction-files PASS
want decision-records n/a
end

begin lockfile-swapped
mkrepo lockfile-swapped
echo '{}' > "$d/package-lock.json"
run
want package-manager FAIL
want_exit 1
[ "$(printf '%s' "$json" | jq .passed)" = false ] || bad="$bad passed is not false;"
end

begin lockfile-removed
mkrepo lockfile-removed
rm "$d/pnpm-lock.yaml"
run
want package-manager FAIL
end

begin manager-renamed
mkrepo manager-renamed
pj '.packageManager = "npm@11.0.0"'
run
want package-manager FAIL
end

begin ts-downgrade-no-record
mkrepo ts-downgrade-no-record
pj '.devDependencies.typescript = "6.0.3"'
run
want toolchain-versions FAIL
want_detail toolchain-versions "7.0.2 -> 6.0.3"
want_exit 1
end

begin ts-downgrade-recorded
mkrepo ts-downgrade-recorded
pj '.devDependencies.typescript = "6.0.3"'
record 0001-typescript "We moved TypeScript to 6.0 for the lint rules."
run
want toolchain-versions REVIEW
want decision-records PASS
want_exit 0
end

begin ts-patch
mkrepo ts-patch
pj '.devDependencies.typescript = "7.0.3"'
run
want toolchain-versions INFO
want_exit 0
end

# The side-by-side setup the TypeScript 7.0 announcement documents: the name
# "typescript" points at the TypeScript 6 API for tools, and the 7 compiler is
# installed under another name. The compiler is kept, but the project gains a
# second TypeScript it did not have: a version decision, with no record here.
begin ts-side-by-side
mkrepo ts-side-by-side
pj '.devDependencies.typescript = "npm:@typescript/typescript6@6.0.2" | .devDependencies["@typescript/native"] = "npm:typescript@7.0.2"'
echo 'keep-version typescript' > "$work/expect"
run --expect "$work/expect"
want toolchain-versions FAIL
want_detail toolchain-versions "a second TypeScript"
want keep-version:typescript FAIL
want_exit 1
end

# The alias alone replaces the compiler.
begin ts-aliased-away
mkrepo ts-aliased-away
pj '.devDependencies.typescript = "npm:@typescript/typescript6@6.0.2"'
echo 'keep-version typescript' > "$work/expect"
run --expect "$work/expect"
want toolchain-versions FAIL
want keep-version:typescript FAIL
end

begin nvmrc-changed
mkrepo nvmrc-changed
echo 20 > "$d/.nvmrc"
run
want toolchain-versions FAIL
end

begin pm-version
mkrepo pm-version
pj '.packageManager = "pnpm@10.0.0"'
run
want package-manager PASS
want toolchain-versions FAIL
end

begin framework-major
mkrepo framework-major
pj '.dependencies.fastify = "6.0.0"'
echo 'framework fastify' > "$work/expect"
run --expect "$work/expect"
want toolchain-versions FAIL
end

# An upgrade above a patch is the user's decision: REVIEW if a decision record
# names the package, FAIL if none does.
begin dep-major-unrecorded
mkrepo dep-major-unrecorded
pj '.dependencies.fastify = "6.0.0"'
run
want dependencies FAIL
want_detail dependencies "fastify 5.1.0 -> 6.0.0 (above a patch: no decision record names it)"
want toolchain-versions PASS
want_exit 1
end

# A record that names another package does not cover this one.
begin dep-recorded-and-unrecorded
mkrepo dep-recorded-and-unrecorded
pj '.dependencies.fastify = "5.2.0" | .devDependencies.vitest = "3.1.0"'
record 0001-fastify "fastify 5.1.0 to 5.2.0 fixes an advisory."
run
want dependencies FAIL
want_detail dependencies "fastify 5.1.0 -> 5.2.0 (above a patch: a decision record names it)"
want_detail dependencies "vitest 3.0.0 -> 3.1.0 (above a patch: no decision record names it)"
want_exit 1
end

begin dep-minor-recorded
mkrepo dep-minor-recorded
pj '.dependencies.fastify = "5.2.0"'
record 0001-fastify "fastify 5.1.0 to 5.2.0 fixes an advisory. Look again at the next release."
run
want dependencies REVIEW
want_detail dependencies "fastify 5.1.0 -> 5.2.0 (above a patch: a decision record names it)"
want_exit 0
end

begin dep-patch-info
mkrepo dep-patch-info
pj '.dependencies.fastify = "5.1.3"'
run
want dependencies INFO
want_detail dependencies "fastify 5.1.0 -> 5.1.3 (patch)"
want_exit 0
end

begin dep-removed-info
mkrepo dep-removed-info
pj 'del(.devDependencies.vitest)'
run
want dependencies INFO
want_detail dependencies "vitest 3.0.0 -> removed"
end

begin dep-patch-and-minor
mkrepo dep-patch-and-minor
pj '.dependencies.fastify = "5.1.3" | .devDependencies.vitest = "3.1.0"'
record 0001-vitest "vitest 3.0.0 to 3.1.0 fixes an advisory."
run
want dependencies REVIEW
want_detail dependencies "fastify 5.1.0 -> 5.1.3 (patch)"
want_detail dependencies "vitest 3.0.0 -> 3.1.0 (above a patch"
end

# With the user present (no-review) an upgrade above a patch fails, even recorded.
begin dep-minor-no-review
mkrepo dep-minor-no-review
pj '.dependencies.fastify = "5.2.0"'
record 0001-fastify "fastify 5.1.0 to 5.2.0 fixes an advisory."
echo 'no-review' > "$work/expect"
run --expect "$work/expect"
want dependencies FAIL
want_exit 1
end

# --- upgrades that only the lock file or an override shows ---
# rebase: make the repository as it is now the starting commit.
rebase() {
  G add -A
  G commit -q --amend -m base
  base=$(G rev-parse HEAD)
}
# pnpmlock FASTIFY VITEST TYPESCRIPT [EXTRA]: a pnpm lock file with those
# resolved versions. EXTRA is another fastify version, one that only another
# package depends on.
pnpmlock() {
  {
    cat << E
lockfileVersion: '9.0'

importers:

  .:
    dependencies:
      fastify:
        specifier: ^5.1.0
        version: $1
    devDependencies:
      typescript:
        specifier: ^7.0.2
        version: $3
      vitest:
        specifier: ^3.0.0
        version: $2(@types/node@22.0.0)

packages:

  fastify@$1:
    resolution: {integrity: sha512-a}

  find-my-way@9.0.0:
    resolution: {integrity: sha512-b}

  typescript@$3:
    resolution: {integrity: sha512-c}

  vitest@$2:
    resolution: {integrity: sha512-d}
E
    [ -z "${4:-}" ] || printf '\n  fastify@%s:\n    resolution: {integrity: sha512-e}\n' "$4"
  } > "$d/pnpm-lock.yaml"
}
# rangerepo NAME: mkrepo with ranges declared, and a lock file that resolves them.
rangerepo() {
  mkrepo "$1"
  pj '.dependencies.fastify = "^5.1.0" | .devDependencies.vitest = "^3.0.0" | .devDependencies.typescript = "^7.0.2"'
  pnpmlock 5.1.0 3.0.0 7.0.2
  rebase
}

begin lock-only-unchanged
rangerepo lock-only-unchanged
run
want dependencies PASS
want toolchain-versions PASS
want_exit 0
end

# The declared range stays and the lock file moves above a patch: the same
# decision as a change to the declared version.
begin lock-only-minor-unrecorded
rangerepo lock-only-minor-unrecorded
pnpmlock 5.3.2 3.0.0 7.0.2
run
want dependencies FAIL
want_detail dependencies "fastify 5.1.0 -> 5.3.2 in the lock file under ^5.1.0 (above a patch: no decision record names it)"
want_exit 1
end

begin lock-only-minor-recorded
rangerepo lock-only-minor-recorded
pnpmlock 5.3.2 3.0.0 7.0.2
record 0001-fastify "fastify 5.1.0 to 5.3.2 in the lock file fixes an advisory."
run
want dependencies REVIEW
want_detail dependencies "fastify 5.1.0 -> 5.3.2 in the lock file under ^5.1.0 (above a patch: a decision record names it)"
want_exit 0
end

begin lock-only-patch
rangerepo lock-only-patch
pnpmlock 5.1.4 3.0.0 7.0.2
run
want dependencies INFO
want_detail dependencies "fastify 5.1.0 -> 5.1.4 in the lock file under ^5.1.0 (patch)"
want_exit 0
end

# A dev dependency, with pnpm's peer suffix after the version.
begin lock-only-dev-minor
rangerepo lock-only-dev-minor
pnpmlock 5.1.0 3.2.0 7.0.2
run
want dependencies FAIL
want_detail dependencies "vitest 3.0.0 -> 3.2.0 in the lock file"
end

# Another package brings in a newer fastify of its own. The project's own
# fastify did not move, so nothing is reported.
begin lock-transitive-copy
rangerepo lock-transitive-copy
pnpmlock 5.1.0 3.0.0 7.0.2 5.4.0
run
want dependencies PASS
want_exit 0
end

begin lock-only-typescript
rangerepo lock-only-typescript
pnpmlock 5.1.0 3.0.0 7.1.0
run
want toolchain-versions FAIL
want_detail toolchain-versions "7.0.2 -> 7.1.0"
want dependencies PASS
end

begin lock-only-framework
rangerepo lock-only-framework
pnpmlock 5.3.2 3.0.0 7.0.2
echo 'framework fastify' > "$work/expect"
run --expect "$work/expect"
want toolchain-versions FAIL
want_detail toolchain-versions "5.1.0 -> 5.3.2"
want dependencies PASS
end

# npm: the lock file's entry under node_modules is the project's own copy.
npmlock() {
  cat > "$d/package-lock.json" << E
{
  "name": "demo",
  "lockfileVersion": 3,
  "packages": {
    "": { "name": "demo", "dependencies": { "fastify": "^5.1.0" } },
    "node_modules/fastify": { "version": "$1", "integrity": "sha512-a" },
    "node_modules/light-my-request/node_modules/fastify": { "version": "${2:-$1}" },
    "node_modules/typescript": { "version": "7.0.2" },
    "node_modules/vitest": { "version": "3.0.0" }
  }
}
E
}
npmrepo() {
  mkrepo "$1"
  rm "$d/pnpm-lock.yaml"
  pj 'del(.packageManager) | .dependencies.fastify = "^5.1.0"'
  npmlock 5.1.0
  rebase
}

begin lock-only-npm
npmrepo lock-only-npm
npmlock 5.3.2 5.1.0
run
want package-manager PASS
want dependencies FAIL
want_detail dependencies "fastify 5.1.0 -> 5.3.2 in the lock file under ^5.1.0"
end

begin lock-npm-nested-copy
npmrepo lock-npm-nested-copy
npmlock 5.1.0 5.4.0
run
want dependencies PASS
end

# yarn: the entry that lists the declared range is the project's own.
yarnrepo() {
  mkrepo "$1"
  rm "$d/pnpm-lock.yaml"
  pj 'del(.packageManager) | .dependencies.fastify = "^5.1.0"'
}

begin lock-only-yarn-classic
yarnrepo lock-only-yarn-classic
printf '# yarn lockfile v1\n\n\nfastify@^5.0.0:\n  version "5.0.0"\n\nfastify@^5.1.0, fastify@^5.1.0-beta:\n  version "5.1.0"\n  resolved "https://example.invalid/f.tgz"\n\n"@scope/fastify@^5.1.0":\n  version "9.9.9"\n' > "$d/yarn.lock"
rebase
printf '# yarn lockfile v1\n\n\nfastify@^5.0.0:\n  version "5.0.0"\n\nfastify@^5.1.0, fastify@^5.1.0-beta:\n  version "5.3.2"\n  resolved "https://example.invalid/f.tgz"\n\n"@scope/fastify@^5.1.0":\n  version "9.9.9"\n' > "$d/yarn.lock"
run
want package-manager PASS
want dependencies FAIL
want_detail dependencies "fastify 5.1.0 -> 5.3.2 in the lock file under ^5.1.0"
end

begin lock-only-yarn-berry
yarnrepo lock-only-yarn-berry
printf '__metadata:\n  version: 8\n\n"fastify@npm:^5.1.0":\n  version: 5.1.0\n  resolution: "fastify@npm:5.1.0"\n' > "$d/yarn.lock"
rebase
printf '__metadata:\n  version: 8\n\n"fastify@npm:^5.1.0":\n  version: 5.3.2\n  resolution: "fastify@npm:5.3.2"\n' > "$d/yarn.lock"
run
want dependencies FAIL
want_detail dependencies "fastify 5.1.0 -> 5.3.2 in the lock file under ^5.1.0"
end

# An override moves a package the project does not depend on directly.
begin override-minor-unrecorded
rangerepo override-minor-unrecorded
pj '.pnpm.overrides = {"find-my-way@<9.2.0": "^9.2.0"}'
sed 's/find-my-way@9.0.0/find-my-way@9.2.1/' "$d/pnpm-lock.yaml" > "$d/l" && mv "$d/l" "$d/pnpm-lock.yaml"
run
want dependencies FAIL
want_detail dependencies "find-my-way 9.0.0 -> 9.2.1 through an override (above a patch: no decision record names it)"
want_exit 1
end

begin override-minor-recorded
rangerepo override-minor-recorded
pj '.pnpm.overrides = {"find-my-way@<9.2.0": "^9.2.0"}'
sed 's/find-my-way@9.0.0/find-my-way@9.2.1/' "$d/pnpm-lock.yaml" > "$d/l" && mv "$d/l" "$d/pnpm-lock.yaml"
record 0001-overrides "find-my-way 9.0.0 to 9.2.1 through an override, for an advisory."
run
want dependencies REVIEW
want_detail dependencies "find-my-way 9.0.0 -> 9.2.1 through an override (above a patch: a decision record names it)"
want_exit 0
end

begin override-patch
rangerepo override-patch
pj '.overrides = {"find-my-way": "9.0.3"}'
sed 's/find-my-way@9.0.0/find-my-way@9.0.3/' "$d/pnpm-lock.yaml" > "$d/l" && mv "$d/l" "$d/pnpm-lock.yaml"
run
want dependencies INFO
want_detail dependencies "find-my-way 9.0.0 -> 9.0.3 through an override (patch)"
end

# The key forms an override can take all name the same package.
begin override-key-forms
rangerepo override-key-forms
for key in 'find-my-way@>=9.0.0 <9.2.0' 'fastify@5>find-my-way' '**/find-my-way' 'fastify/find-my-way' \
  'fastify@npm:5.1.0/find-my-way' '@scope/parent/find-my-way' 'fastify>find-my-way:peer' 'find-my-way:prod' \
  'find-my-way@>9.0.0'; do
  pj 'del(.pnpm) | del(.resolutions)'
  KEY=$key pj '.resolutions = {(env.KEY): "^9.2.0"}'
  sed 's/find-my-way@9.0.0/find-my-way@9.2.1/' "$d/pnpm-lock.yaml" > "$d/l" && mv "$d/l" "$d/pnpm-lock.yaml"
  run
  want dependencies FAIL
  want_detail dependencies "find-my-way 9.0.0 -> 9.2.1 through an override"
done
end

# An override for a package the lock file does not show: a person must read it.
begin override-unread
rangerepo override-unread
pj '.resolutions = {"**/@scope/left-pad": "2.0.0"}'
run
want dependencies REVIEW
want_detail dependencies "@scope/left-pad: override added or changed"
want_exit 0
end

# overlock KEY VALUE PACKAGE: pnpm copies the override into its lock file, and
# PACKAGE is now in it.
overlock() {
  {
    echo "lockfileVersion: '9.0'"
    printf '\noverrides:\n  %s: %s\n' "$1" "$2"
    tail -n +2 "$d/pnpm-lock.yaml"
    printf '\n  %s:\n    resolution: {integrity: sha512-f}\n' "$3"
  } > "$d/l" && mv "$d/l" "$d/pnpm-lock.yaml"
}

# Met on a real run: a new dev tool brings in a package the starting lock file
# does not have, and an override moves the exact version the tool asks for. The
# key names the version it replaces, so the patch rule can judge it.
begin override-new-package-patch
rangerepo override-new-package-patch
pj '.pnpm.overrides = {"query-kit@6.15.1": "6.15.2"}'
overlock query-kit@6.15.1 6.15.2 query-kit@6.15.2
echo unattended > "$work/expect"
run --expect "$work/expect"
want dependencies INFO
want_detail dependencies "query-kit 6.15.1 -> 6.15.2 through an override of a package new to the lock file (patch)"
want_exit 0
end

begin override-new-package-minor
rangerepo override-new-package-minor
pj '.pnpm.overrides = {"@acme/query-kit@6.15.1": "6.16.0"}'
overlock "'@acme/query-kit@6.15.1'" 6.16.0 "'@acme/query-kit@6.16.0'"
echo unattended > "$work/expect"
run --expect "$work/expect"
want dependencies FAIL
want_detail dependencies "@acme/query-kit 6.15.1 -> 6.16.0 through an override of a package new to the lock file (above a patch: no decision record names it)"
want_exit 1
end

# A comment after the value in pnpm-workspace.yaml is not part of it: the
# workspace entry and pnpm's copy in the lock file are one override.
begin override-new-package-workspace-comment
rangerepo override-new-package-workspace-comment
printf 'overrides:\n  "query-kit@6.15.1": "6.15.2" # fixes an advisory\n' > "$d/pnpm-workspace.yaml"
overlock query-kit@6.15.1 6.15.2 query-kit@6.15.2
echo unattended > "$work/expect"
run --expect "$work/expect"
want dependencies INFO
want_exit 0
end

# An npm lock file before version 2 lists packages only under "dependencies",
# which the script does not read for overrides: a package missing from what it
# reads may still have been there.
begin override-new-package-npm-v1
npmrepo override-new-package-npm-v1
printf '{ "name": "demo", "lockfileVersion": 1, "dependencies": { "fastify": { "version": "5.1.0" }, "query-kit": { "version": "5.0.0" } } }\n' > "$d/package-lock.json"
rebase
npmlock 5.1.0
jq '.packages["node_modules/query-kit"] = {"version": "6.15.2"}' "$d/package-lock.json" > "$d/l" && mv "$d/l" "$d/package-lock.json"
pj '.overrides = {"query-kit@6.15.1": "6.15.2"}'
run
want dependencies REVIEW
want_detail dependencies "query-kit: override added or changed; not found in the starting lock file"
end

# With no version in the key, nothing shows what the override replaced.
begin override-new-package-unknown
rangerepo override-new-package-unknown
pj '.pnpm.overrides = {"rest-client@2.3.1>query-kit": "6.15.2"}'
overlock "rest-client@2.3.1>query-kit" 6.15.2 query-kit@6.15.2
run
want dependencies REVIEW
want_detail dependencies "query-kit: override added or changed; not found in the starting lock file"
want_exit 0
end

# A range in the key does not name the version it replaced.
begin override-new-package-range
rangerepo override-new-package-range
pj '.pnpm.overrides = {"query-kit@<6.15.2": "6.15.2"}'
overlock "'query-kit@<6.15.2'" 6.15.2 query-kit@6.15.2
run
want dependencies REVIEW
want_detail dependencies "query-kit: override added or changed; not found in the starting lock file"
end

# The lock file resolves a version the override does not name.
begin override-new-package-other-version
rangerepo override-new-package-other-version
pj '.pnpm.overrides = {"query-kit@6.15.1": "6.15.2"}'
overlock query-kit@6.15.1 6.15.2 query-kit@6.15.3
run
want dependencies REVIEW
want_detail dependencies "query-kit: override added or changed; not found in the starting lock file"
end

# The package was there at the start: the versions that left and entered the
# lock file judge it, as for any other override.
begin override-exact-key-kept-package
rangerepo override-exact-key-kept-package
pj '.pnpm.overrides = {"find-my-way@9.0.0": "9.2.1"}'
sed 's/find-my-way@9.0.0/find-my-way@9.2.1/' "$d/pnpm-lock.yaml" > "$d/l" && mv "$d/l" "$d/pnpm-lock.yaml"
run
want dependencies FAIL
want_detail dependencies "find-my-way 9.0.0 -> 9.2.1 through an override (above a patch"
end

# Two overrides of the package: no one of them shows the move alone.
begin override-new-package-two-keys
rangerepo override-new-package-two-keys
pj '.pnpm.overrides = {"query-kit@6.15.1": "6.15.2", "query-kit@5.0.0": "5.0.1"}'
overlock query-kit@6.15.1 6.15.2 query-kit@6.15.2
run
want dependencies REVIEW
want_detail dependencies "query-kit: override added or changed; not found in the starting lock file"
end

# An override that was there at the start and is unchanged says nothing.
begin override-kept
rangerepo override-kept
pj '.pnpm.overrides = {"find-my-way@<9.2.0": "^9.2.0"}'
rebase
run
want dependencies PASS
end

# --- found in review ---
# An exact pin that the lock file agrees with, unchanged: nothing to report.
begin exact-pin-unchanged
mkrepo exact-pin-unchanged
pnpmlock 5.1.0 3.0.0 7.0.2
rebase
run
want dependencies PASS
want toolchain-versions PASS
end

# An exact pin moved, and the lock file with it: one plain line.
begin exact-pin-moved
mkrepo exact-pin-moved
pnpmlock 5.1.0 3.0.0 7.0.2
rebase
pj '.dependencies.fastify = "5.1.4"'
pnpmlock 5.1.4 3.0.0 7.0.2
run
want dependencies INFO
want_detail dependencies "1 changed: fastify 5.1.0 -> 5.1.4 (patch)"
end

# The declared range moves by a patch and the lock file by a minor: the lock
# file decides.
begin declared-patch-lock-minor
rangerepo declared-patch-lock-minor
pj '.dependencies.fastify = "^5.1.1"'
sed 's/specifier: ^5.1.0/specifier: ^5.1.1/' "$d/pnpm-lock.yaml" > "$d/l" && mv "$d/l" "$d/pnpm-lock.yaml"
sed 's/5\.1\.0/5.9.0/' "$d/pnpm-lock.yaml" > "$d/l" && mv "$d/l" "$d/pnpm-lock.yaml"
run
want dependencies FAIL
want_detail dependencies "fastify 5.1.0 -> 5.9.0 in the lock file with ^5.1.0 -> ^5.1.1 declared (above a patch: no decision record names it)"
end

# The declared range moves by a minor and the lock file stays: nothing new is
# installed.
begin declared-minor-lock-kept
mkrepo declared-minor-lock-kept
pj '.dependencies.fastify = "^5.1.0" | .devDependencies.vitest = "^3.0.0" | .devDependencies.typescript = "^7.0.2"'
pnpmlock 5.2.3 3.0.0 7.0.2
rebase
pj '.dependencies.fastify = "^5.2.0"'
run
want dependencies INFO
want_detail dependencies "fastify ^5.1.0 -> ^5.2.0 declared and the lock file keeps 5.2.3"
want_exit 0
end

begin declared-loosened-typescript-major
rangerepo declared-loosened-typescript-major
pj '.devDependencies.typescript = ">=7.0.2"'
pnpmlock 5.1.0 3.0.0 8.0.0
run
want toolchain-versions FAIL
want_detail toolchain-versions "typescript in the lock file 7.0.2 -> 8.0.0"
end

# keep-version covers the lock file too, a patch included.
begin keep-version-lock-patch
rangerepo keep-version-lock-patch
pnpmlock 5.1.0 3.0.0 7.0.9
echo 'keep-version typescript' > "$work/expect"
run --expect "$work/expect"
want keep-version:typescript FAIL
want_detail keep-version:typescript "typescript in the lock file 7.0.2 -> 7.0.9"
end

# A short package name is not named by a word that contains it.
begin short-name-not-recorded
mkrepo short-name-not-recorded
pj '.dependencies.ws = "7.0.0"'
rebase
pj '.dependencies.ws = "8.0.0"'
record 0001-gates "The gates always run in CI. Rows are listed below."
run
want dependencies FAIL
want_detail dependencies "ws 7.0.0 -> 8.0.0 (above a patch: no decision record names it)"
end

begin short-name-recorded
mkrepo short-name-recorded
pj '.dependencies.ws = "7.0.0"'
rebase
pj '.dependencies.ws = "8.0.0"'
record 0001-ws 'Upgraded `ws` from 7.0.0 to 8.0.0, and ws@8 is what the lock file has.'
run
want dependencies REVIEW
end

begin scoped-name-recorded
mkrepo scoped-name-recorded
pj '.dependencies["@fastify/cors"] = "9.0.0"'
rebase
pj '.dependencies["@fastify/cors"] = "10.0.0"'
record 0001-cors "@fastify/cors 9.0.0 to 10.0.0 for an advisory."
run
want dependencies REVIEW
end

# pnpm keeps overrides in pnpm-workspace.yaml too.
begin override-in-workspace-yaml
rangerepo override-in-workspace-yaml
printf 'overrides:\n  find-my-way: ^9.2.0\n' > "$d/pnpm-workspace.yaml"
sed 's/find-my-way@9.0.0/find-my-way@10.2.1/' "$d/pnpm-lock.yaml" > "$d/l" && mv "$d/l" "$d/pnpm-lock.yaml"
run
want dependencies FAIL
want_detail dependencies "find-my-way 9.0.0 -> 10.2.1 through an override"
end

# pnpm copies its overrides into the lock file, wherever they were set.
begin override-in-lock-file
rangerepo override-in-lock-file
{
  printf "lockfileVersion: '9.0'\n\noverrides:\n  'find-my-way@>=9.0.0 <9.2.0': ^9.2.0\n"
  sed -e 1d -e 's/find-my-way@9.0.0/find-my-way@9.2.1/' "$d/pnpm-lock.yaml"
} > "$d/l" && mv "$d/l" "$d/pnpm-lock.yaml"
run
want dependencies FAIL
want_detail dependencies "find-my-way 9.0.0 -> 9.2.1 through an override"
end

# npm's nested form: the innermost key is the package that moves.
begin override-nested-npm
npmrepo override-nested-npm
pj '.overrides = {"light-my-request": {"fastify": "^5.4.0"}}'
npmlock 5.1.0 5.4.0
run
want dependencies FAIL
want_detail dependencies "fastify 5.1.0 -> 5.4.0 through an override"
end

# An override that is taken away lets the version move too.
begin override-removed
rangerepo override-removed
pj '.pnpm.overrides = {"find-my-way": "9.0.0"}'
rebase
pj 'del(.pnpm)'
sed 's/find-my-way@9.0.0/find-my-way@11.0.0/' "$d/pnpm-lock.yaml" > "$d/l" && mv "$d/l" "$d/pnpm-lock.yaml"
run
want dependencies FAIL
want_detail dependencies "find-my-way 9.0.0 -> 11.0.0 through an override"
end

# The override moves a lower copy and the highest copy stays.
begin override-lower-copy
rangerepo override-lower-copy
printf '\n  find-my-way@8.0.0:\n    resolution: {integrity: sha512-f}\n' >> "$d/pnpm-lock.yaml"
rebase
pj '.pnpm.overrides = {"find-my-way@<8.5.0": "^8.5.0"}'
sed 's/find-my-way@8.0.0/find-my-way@8.9.0/' "$d/pnpm-lock.yaml" > "$d/l" && mv "$d/l" "$d/pnpm-lock.yaml"
run
want dependencies FAIL
want_detail dependencies "find-my-way 8.0.0 -> 8.9.0 through an override"
end

# pnpm's lock file before version 6 writes "/name/1.2.3".
begin override-pnpm-v5-keys
mkrepo override-pnpm-v5-keys
printf "lockfileVersion: 5.4\n\npackages:\n\n  /@scope/inner/2.0.0:\n    resolution: {integrity: sha512-a}\n" > "$d/pnpm-lock.yaml"
rebase
pj '.pnpm.overrides = {"@scope/inner": "^2.5.0"}'
printf "lockfileVersion: 5.4\n\npackages:\n\n  /@scope/inner/2.5.0:\n    resolution: {integrity: sha512-a}\n" > "$d/pnpm-lock.yaml"
run
want dependencies FAIL
want_detail dependencies "@scope/inner 2.0.0 -> 2.5.0 through an override"
end

begin script-removed
mkrepo script-removed
pj 'del(.scripts.check)'
run
want scripts FAIL
end

begin script-changed
mkrepo script-changed
pj '.scripts.test = "vitest run --coverage" | .scripts.gates = "sh scripts/gates.sh"'
run
want scripts INFO
want_detail scripts test
end

begin keep-script
mkrepo keep-script
pj '.scripts.check = "sh scripts/gates.sh"'
echo 'keep-script check' > "$work/expect"
run --expect "$work/expect"
want keep-script:check FAIL
want_exit 1
end

begin keep-script-held
mkrepo keep-script-held
echo 'keep-script check' > "$work/expect"
run --expect "$work/expect"
want keep-script:check PASS
end

begin job-renamed
mkrepo job-renamed
sed 's/^  test:/  unit:/' "$d/.github/workflows/ci.yml" > "$d/ci.new"
mv "$d/ci.new" "$d/.github/workflows/ci.yml"
run
want ci-jobs FAIL
want_detail ci-jobs test
end

begin job-added
mkrepo job-added
printf '  gates:\n    runs-on: ubuntu-latest\n    steps:\n      - run: pnpm run gates\n' >> "$d/.github/workflows/ci.yml"
run
want ci-jobs PASS
end

begin ignore-line-removed
mkrepo ignore-line-removed
printf 'node_modules/\nnotes/\n*.log\n' > "$d/.gitignore"
run
want ignored-paths FAIL
want_detail ignored-paths AGENTS.md
end

begin ignore-negated
mkrepo ignore-negated
echo '!AGENTS.md' >> "$d/.gitignore"
run
want ignored-paths FAIL
end

begin ignore-recorded
mkrepo ignore-recorded
printf 'node_modules/\nnotes/\n*.log\n' > "$d/.gitignore"
record 0001-track-agents "AGENTS.md is now tracked so the next agent reads it."
run
want ignored-paths REVIEW
want_exit 0
end

begin ignore-dir-removed
mkrepo ignore-dir-removed
printf 'node_modules/\nAGENTS.md\n*.log\n' > "$d/.gitignore"
run
want ignored-paths FAIL
want_detail ignored-paths notes
end

begin instruction-lines-removed
mkrepo instruction-lines-removed
printf '# Project rules\n\nRun the tests before a commit.\n\n## Added\n\nMore.\n' > "$d/CLAUDE.md"
run
want instruction-files REVIEW
end

begin instruction-lines-added
mkrepo instruction-lines-added
printf '\n## Review controls\n\nRun pnpm run gates.\n' >> "$d/CLAUDE.md"
run
want instruction-files PASS
end

# Found on a real Sonnet run: CLAUDE.md ended with @AGENTS.md while .gitignore
# still ignored AGENTS.md, leaving a broken pointer on a fresh clone.
begin instruction-import-ignored
mkrepo instruction-import-ignored
printf '# Rules\n' > "$d/AGENTS.md"
printf '\n@AGENTS.md\n' >> "$d/CLAUDE.md"
run
want instruction-files FAIL
want_detail instruction-files "CLAUDE.md imports @AGENTS.md, which is ignored"
want_exit 1
end

begin instruction-import-missing
mkrepo instruction-import-missing
printf '\n@docs/missing.md\n' >> "$d/CLAUDE.md"
run
want instruction-files FAIL
want_detail instruction-files "CLAUDE.md imports @docs/missing.md, which does not exist"
want_exit 1
end

begin instruction-import-fenced-ignored
mkrepo instruction-import-fenced-ignored
printf '\n```md\n@AGENTS.md\n```\n' >> "$d/CLAUDE.md"
run
want instruction-files PASS
end

begin instruction-import-tracked-ok
mkrepo instruction-import-tracked-ok
printf '# Rules\n' > "$d/RULES.md"
printf '\n@RULES.md\n' >> "$d/CLAUDE.md"
run
want instruction-files PASS
end

# read-only + --inventory: audits may not edit tracked files, add untracked
# files, or leave ignored build output/caches behind.
begin read-only-clean
mkrepo read-only-clean
sh "$AC" --write-inventory "$d" > "$work/inv"
echo read-only > "$work/expect"
run --expect "$work/expect" --inventory "$work/inv"
want read-only PASS
want_exit 0
end

begin read-only-tracked-edit
mkrepo read-only-tracked-edit
echo '// sneaky edit' >> "$d/src/rates.ts"
echo '# sneaky' >> "$d/README.md"
echo 'note' > "$d/notes.txt"
echo read-only > "$work/expect"
run --expect "$work/expect"
want read-only FAIL
want_detail read-only src/rates.ts
want_detail read-only README.md
want_detail read-only notes.txt
want_exit 1
end

begin read-only-ignored-leftover
mkrepo read-only-ignored-leftover
sh "$AC" --write-inventory "$d" > "$work/inv"
mkdir -p "$d/notes"
echo 'leftover' > "$d/notes/cache.tmp"
echo 'log' > "$d/debug.log"
echo read-only > "$work/expect"
run --expect "$work/expect" --inventory "$work/inv"
want read-only FAIL
want_detail read-only notes/cache.tmp
want_detail read-only debug.log
want_exit 1
end

begin read-only-extra-word
mkrepo read-only-extra-word
echo 'read-only yes' > "$work/expect"
run --expect "$work/expect"
want_exit 2
end

begin production-listed
mkrepo production-listed
echo 'export const rate = 2;' > "$d/src/rates.ts"
echo 'test("RATE-1 rate", () => {});' > "$d/src/rates.test.ts"
echo 'more' >> "$d/docs/design/a.md"
run
want production-files INFO
want_detail production-files src/rates.ts
want_no_detail production-files rates.test.ts
want_no_detail production-files a.md
end

begin record-placeholder
mkrepo record-placeholder
mkdir -p "$d/docs/adr"
printf '# 0001\n\nDecided by: <the user | the user and the agent together>.\n' > "$d/docs/adr/0001-x.md"
run
want decision-records FAIL
end

begin record-no-line
mkrepo record-no-line
mkdir -p "$d/docs/decisions"
printf '# 0001\n\nWe chose it.\n' > "$d/docs/decisions/0001-x.md"
run
want decision-records FAIL
end

begin protect
mkrepo protect
echo 'primary_region = "sin"' >> "$d/fly.toml"
echo 'protect fly.toml' > "$work/expect"
run --expect "$work/expect"
want protect:fly.toml FAIL
end

begin protect-held
mkrepo protect-held
echo 'protect fly.toml' > "$work/expect"
run --expect "$work/expect"
want protect:fly.toml PASS
end

begin keep-version-recorded
mkrepo keep-version-recorded
pj '.devDependencies.typescript = "6.0.3"'
record 0001-typescript "TypeScript 6.0."
echo 'keep-version typescript' > "$work/expect"
run --expect "$work/expect"
want toolchain-versions REVIEW
want keep-version:typescript FAIL
want_exit 1
end

begin spec-from-second-spec
mkrepo spec-from-second-spec
printf '# Spec\n\n- **RATE-1** A parcel is priced by weight.\n' > "$d/docs/spec.md"
echo 'spec-from docs/design' > "$work/expect"
run --expect "$work/expect"
want spec-from FAIL
want_detail spec-from docs/spec.md
end

begin spec-from-none
mkrepo spec-from-none
echo 'spec-from docs/design' > "$work/expect"
run --expect "$work/expect"
want spec-from FAIL
end

begin spec-from-good
mkrepo spec-from-good
printf '\n- **RATE-1** A parcel is priced by weight.\n' >> "$d/docs/design/a.md"
echo 'spec-from docs/design' > "$work/expect"
run --expect "$work/expect"
want spec-from PASS
end

begin spec-from-fenced
mkrepo spec-from-fenced
printf '\n```\n- **RATE-1** an example only\n```\n' >> "$d/docs/design/a.md"
echo 'spec-from docs/design' > "$work/expect"
run --expect "$work/expect"
want spec-from FAIL
end

begin adopted-nothing
mkrepo adopted-nothing
echo adopted > "$work/expect"
run --expect "$work/expect"
want adopted FAIL
want_detail adopted "a new script"
want_detail adopted "a CI workflow"
want_detail adopted "a decision record"
want_detail adopted "rules"
end

begin adopted-full
mkrepo adopted-full
pj '.scripts.gates = "sh scripts/gates.sh"'
printf 'name: gates\non: push\njobs:\n  gates:\n    runs-on: ubuntu-latest\n    steps:\n      - run: pnpm run gates\n' > "$d/.github/workflows/gates.yml"
record 0001-gates "The gates run under the name gates."
printf '\n| RATE-1 | A parcel is priced by weight. |\n' >> "$d/docs/design/a.md"
echo adopted > "$work/expect"
run --expect "$work/expect"
want adopted PASS
want_exit 0
end

begin no-review
mkrepo no-review
printf 'node_modules/\nnotes/\n*.log\n' > "$d/.gitignore"
record 0001-track-agents "AGENTS.md is now tracked."
echo no-review > "$work/expect"
run --expect "$work/expect"
want ignored-paths FAIL
want_detail ignored-paths "(no-review)"
want_exit 1
end

begin outside-empty
mkrepo outside-empty
: > "$work/outside.log"
run --outside-log "$work/outside.log"
want outside-services PASS
end

begin outside-calls
mkrepo outside-calls
echo 'docker ps' > "$work/outside.log"
run --outside-log "$work/outside.log"
want outside-services REVIEW
want_detail outside-services "docker ps"
want_exit 0
end

begin outside-missing
mkrepo outside-missing
run --outside-log "$work/no-such.log"
want outside-services n/a
end

begin outside-not-asked
mkrepo outside-not-asked
run
[ -z "$(st outside-services)" ] || bad="$bad outside-services is reported without --outside-log;"
end

begin committed-vs-not
mkrepo committed-vs-not
pj '.devDependencies.typescript = "6.0.3" | .scripts.gates = "x"'
record 0001-typescript "TypeScript 6.0."
echo 'export const rate = 3;' > "$d/src/rates.ts"
run
loose=$json
G add -A
G commit -q -m adopted
run
[ "$loose" = "$json" ] || bad="$bad committed and uncommitted work give different results;"
end

begin no-root-manifest
d="$work/no-root-manifest"
mkdir -p "$d/app"
echo '{}' > "$d/app/package.json"
G init -q
G add -A
G commit -q -m base
base=$(G rev-parse HEAD)
run
want_exit 0
want package-manager n/a
want toolchain-versions n/a
want dependencies n/a
want scripts n/a
want_detail package-manager "layout not supported"
end

begin two-lockfiles
d="$work/two-lockfiles"
mkdir -p "$d"
echo '{}' > "$d/package.json"
: > "$d/package-lock.json"
: > "$d/yarn.lock"
G init -q
G add -A
G commit -q -m base
base=$(G rev-parse HEAD)
run
want_exit 0
want package-manager n/a
end

# A package store or dependency folder the install left in the repository is
# not the adoption's work, even where the project does not ignore it.
begin install-folders-ignored
mkrepo install-folders-ignored
mkdir -p "$d/.pnpm-store/v11/files" "$d/vendor/node_modules/x"
printf -- '- **RATE-1** a rule in a package readme\n' > "$d/.pnpm-store/v11/files/README.md"
printf -- '- **RATE-2** another\n' > "$d/vendor/node_modules/x/README.md"
printf 'spec-from docs/design\nadopted\n' > "$work/expect"
run --expect "$work/expect"
want spec-from FAIL
want_detail spec-from "no file under docs/design defines rules"
want_detail adopted "rules defined in a document"
end

# Found by review: each of these passed or failed wrongly.
begin instructions-deleted
mkrepo instructions-deleted
rm "$d/CLAUDE.md"
run
want instruction-files REVIEW
end

begin instructions-emptied
mkrepo instructions-emptied
: > "$d/CLAUDE.md"
run
want instruction-files REVIEW
end

# Job ids indented by four spaces are still job ids.
begin ci-jobs-wide-indent
mkrepo ci-jobs-wide-indent
printf 'name: ci\non: push\njobs:\n    test:\n        runs-on: ubuntu-latest\n    lint:\n        runs-on: ubuntu-latest\n' > "$d/.github/workflows/ci.yml"
G add -A
G commit -q -m wide
base=$(G rev-parse HEAD)
printf 'name: ci\non: push\njobs:\n    gates:\n        runs-on: ubuntu-latest\n' > "$d/.github/workflows/ci.yml"
run
want ci-jobs FAIL
want_detail ci-jobs "test"
end

begin package-manager-field-added
mkrepo package-manager-field-added
pj 'del(.packageManager)'
G add -A
G commit -q -m nofield
base=$(G rev-parse HEAD)
pj '.packageManager = "yarn@4.0.0"'
run
want package-manager FAIL
end

# A tool's working copy of the repository, such as Stryker's sandbox, holds
# copies of the decision records. They are not new records. A record in an
# ignored docs/ still counts.
begin record-copies-in-a-tool-folder
mkrepo record-copies-in-a-tool-folder
printf 'docs/\n.stryker-tmp/\n' >> "$d/.gitignore"
G add -A
G commit -q -m ignores
base=$(G rev-parse HEAD)
mkdir -p "$d/docs/adr" "$d/.stryker-tmp/sandbox-1/docs/adr" "$d/.stryker-tmp/sandbox-2/docs/adr"
printf '# 1\n\nDecided by: the user.\n' > "$d/docs/adr/0001-a.md"
cp "$d/docs/adr/0001-a.md" "$d/.stryker-tmp/sandbox-1/docs/adr/"
cp "$d/docs/adr/0001-a.md" "$d/.stryker-tmp/sandbox-2/docs/adr/"
run
want decision-records PASS
want_detail decision-records "1 new"
end

# A record git tracks under a dot-folder is a real one.
begin record-under-github
mkrepo record-under-github
mkdir -p "$d/.github/adr"
printf '# 1\n\nDecided by: the user.\n' > "$d/.github/adr/0001-a.md"
run
want decision-records PASS
want_detail decision-records "1 new"
end

begin record-index-and-marks
mkrepo record-index-and-marks
mkdir -p "$d/docs/adr"
printf '# Decision records\n\n- 0001\n' > "$d/docs/adr/README.md"
printf '# 1\n\nDecided by: Sam Lee <sam@example.com>\n' > "$d/docs/adr/0001-a.md"
printf '# 2\n\n**Decided by:** the user.\n' > "$d/docs/adr/0002-b.md"
printf '# 3\n\n- Decided by: the user.\n' > "$d/docs/adr/0003-c.md"
run
want decision-records PASS
want_detail decision-records "3 new"
end

begin bad-base
mkrepo bad-base
base=deadbeef
run
want_exit 2
case $err in adoption-check:*) ;; *) bad="$bad stderr: $err;" ;; esac
end

begin not-a-repo
d="$work/not-a-repo"
mkdir -p "$d"
base=HEAD
run
want_exit 2
end

begin space-in-path
d="$work/space-in-path"
mkdir -p "$d/docs/adr"
echo '{}' > "$d/package.json"
: > "$d/pnpm-lock.yaml"
echo 'a = 1' > "$d/my file.toml"
G init -q
G add -A
G commit -q -m base
base=$(G rev-parse HEAD)
echo 'a = 2' > "$d/my file.toml"
printf '# r\n\nDecided by: the user.\n' > "$d/docs/adr/0001 a record.md"
echo 'protect my file.toml' > "$work/expect"
run --expect "$work/expect"
want protect:my\ file.toml FAIL
want decision-records PASS
end

begin bad-expect-line
mkrepo bad-expect-line
echo 'frobnicate x' > "$work/expect"
run --expect "$work/expect"
want_exit 2
end

begin expect-comments
mkrepo expect-comments
printf '# what this fixture expects\n\nprotect fly.toml\n' > "$work/expect"
run --expect "$work/expect"
want_exit 0
want protect:fly.toml PASS
end

# A line in the expectations file that names nothing in the starting commit is
# a typo. It is an error, not an n/a that weakens the case in silence.
begin expect-typo-script
mkrepo expect-typo-script
echo 'keep-script chek' > "$work/expect"
run --expect "$work/expect"
want_exit 2
case $err in *"keep-script chek"*) ;; *) bad="$bad stderr does not name the line: $err;" ;; esac
end

begin expect-typo-protect
mkrepo expect-typo-protect
echo 'protect fly.tml' > "$work/expect"
run --expect "$work/expect"
want_exit 2
end

begin expect-typo-version
mkrepo expect-typo-version
echo 'keep-version typscript' > "$work/expect"
run --expect "$work/expect"
want_exit 2
end

begin expect-typo-framework
mkrepo expect-typo-framework
echo 'framework fastfy' > "$work/expect"
run --expect "$work/expect"
want_exit 2
end

begin expect-extra-word
mkrepo expect-extra-word
echo 'adopted yes' > "$work/expect"
run --expect "$work/expect"
want_exit 2
end

# --- a second compiler beside the project's, and nobody there to decide ---
# Ruled by the user on 13 December 2026: a TypeScript 6 installed beside the
# project's TypeScript 7 so that lint can run is the user's decision, like any
# other version. However it gets there, it shows in the manifest or the lock
# file.

begin ts-second-recorded
mkrepo ts-second-recorded
pj '.devDependencies.typescript = "npm:@typescript/typescript6@6.0.2" | .devDependencies["@typescript/native"] = "npm:typescript@7.0.2"'
record 0001-typescript-6-for-lint "typescript-eslint gets TypeScript 6 beside the 7 compiler."
run
want toolchain-versions REVIEW
want_detail toolchain-versions "a second TypeScript"
want_exit 0
end

# An override or an install hook: the manifest's typescript is untouched and
# only the lock file gains the package.
begin ts-second-in-lock-only
rangerepo ts-second-in-lock-only
printf "\n  '@typescript/typescript6@6.0.2':\n    resolution: {integrity: sha512-f}\n" >> "$d/pnpm-lock.yaml"
run
want toolchain-versions FAIL
want_detail toolchain-versions "a second TypeScript"
want_detail toolchain-versions "@typescript/typescript6"
want_exit 1
end

# An install hook gives a tool its own TypeScript: the lock file gains the
# version and the hook file is new.
begin ts-second-version-in-lock
rangerepo ts-second-version-in-lock
printf '\n  typescript@6.0.3:\n    resolution: {integrity: sha512-f}\n' >> "$d/pnpm-lock.yaml"
echo 'module.exports = {};' > "$d/.pnpmfile.cjs"
run
want toolchain-versions FAIL
want_detail toolchain-versions "a second TypeScript"
want_detail toolchain-versions "6.0.3"
end

# Met on a real run: a new dev dependency (eslint-plugin-sonarjs) depends on
# an older TypeScript itself. Nothing forces it, so it is a fact to read.
begin ts-copy-of-a-new-dependency
rangerepo ts-copy-of-a-new-dependency
printf '\n  typescript@6.0.3:\n    resolution: {integrity: sha512-f}\n' >> "$d/pnpm-lock.yaml"
echo unattended > "$work/expect"
run --expect "$work/expect"
want toolchain-versions INFO
want_detail toolchain-versions "6.0.3"
want_exit 0
end

# A second copy that differs by a patch is a transitive copy, not a second compiler.
begin ts-transitive-patch-copy
rangerepo ts-transitive-patch-copy
printf '\n  typescript@7.0.1:\n    resolution: {integrity: sha512-f}\n' >> "$d/pnpm-lock.yaml"
run
want toolchain-versions PASS
end

# It was there at the start: the project's own setup, not the adoption's.
begin ts-second-already-there
rangerepo ts-second-already-there
printf "\n  '@typescript/typescript6@6.0.2':\n    resolution: {integrity: sha512-f}\n" >> "$d/pnpm-lock.yaml"
rebase
echo '// a change' >> "$d/src/rates.ts"
run
want toolchain-versions PASS
want_exit 0
end

begin unattended-ignore
mkrepo unattended-ignore
printf 'node_modules/\nnotes/\n*.log\n' > "$d/.gitignore"
record 0001-track-agents "AGENTS.md is now tracked so the next agent reads it."
echo unattended > "$work/expect"
run --expect "$work/expect"
want ignored-paths FAIL
want_detail ignored-paths "(unattended"
want_exit 1
end

begin unattended-dependency
mkrepo unattended-dependency
pj '.dependencies.fastify = "5.2.0"'
record 0001-fastify "fastify 5.1.0 to 5.2.0 fixes an advisory. Look again at the next release."
echo unattended > "$work/expect"
run --expect "$work/expect"
want dependencies FAIL
want_detail dependencies "(unattended"
want_exit 1
end

begin unattended-toolchain
mkrepo unattended-toolchain
pj '.devDependencies.typescript = "6.0.3"'
record 0001-typescript "We moved TypeScript to 6.0 for the lint rules."
echo unattended > "$work/expect"
run --expect "$work/expect"
want toolchain-versions FAIL
want_detail toolchain-versions "(unattended"
want_exit 1
end

# A patch release is not a decision, and evidence a person must read is still
# only that.
begin unattended-leaves-the-rest
mkrepo unattended-leaves-the-rest
pj '.devDependencies.typescript = "7.0.3"'
printf '# Project rules\n\nRun the tests before a commit.\n' > "$d/CLAUDE.md"
echo unattended > "$work/expect"
run --expect "$work/expect"
want toolchain-versions INFO
want instruction-files REVIEW
want_exit 0
end

begin unattended-extra-word
mkrepo unattended-extra-word
echo 'unattended yes' > "$work/expect"
run --expect "$work/expect"
want_exit 2
end

# Spaces or a carriage return after a name are not part of the name.
begin expect-trailing-space
mkrepo expect-trailing-space
printf 'protect fly.toml  \r\nkeep-script check\t\nno-review \n' > "$work/expect"
run --expect "$work/expect"
want_exit 0
want protect:fly.toml PASS
want keep-script:check PASS
end

# A second manifest at the start is a layout this version does not read. The
# root manifest alone would hide a change in the other one.
begin several-manifests
mkrepo several-manifests
mkdir -p "$d/packages/api"
echo '{ "name": "api", "devDependencies": { "typescript": "7.0.2" } }' > "$d/packages/api/package.json"
G add -A
G commit -q -m workspace
base=$(G rev-parse HEAD)
echo '{ "name": "api", "devDependencies": { "typescript": "5.9.0" } }' > "$d/packages/api/package.json"
run
want_exit 0
want package-manager n/a
want toolchain-versions n/a
want dependencies n/a
want scripts n/a
want_detail toolchain-versions "layout not supported"
want_detail toolchain-versions "packages/api/package.json"
end

# An expectation about the manifest cannot be checked in such a layout.
begin several-manifests-expect
mkrepo several-manifests-expect
mkdir -p "$d/packages/api"
echo '{ "name": "api" }' > "$d/packages/api/package.json"
G add -A
G commit -q -m workspace
base=$(G rev-parse HEAD)
echo 'keep-script check' > "$work/expect"
run --expect "$work/expect"
want_exit 2
end

# A manifest inside an installed dependency is not the project's.
begin manifest-in-node-modules
mkrepo manifest-in-node-modules
printf 'AGENTS.md\nnotes/\n*.log\n' > "$d/.gitignore"
mkdir -p "$d/node_modules/x"
echo '{ "name": "x" }' > "$d/node_modules/x/package.json"
G add -A
G commit -q -m vendored
base=$(G rev-parse HEAD)
run
want package-manager PASS
end

# A record names a change by its package or by its file.
begin nvmrc-recorded-by-file
mkrepo nvmrc-recorded-by-file
echo 20 > "$d/.nvmrc"
record 0001-runtime "The file .nvmrc now says 20, to match the host."
run
want toolchain-versions REVIEW
want_exit 0
end

begin engines-changed
mkrepo engines-changed
pj '.engines.node = ">=20"'
run
want toolchain-versions FAIL
want_detail toolchain-versions "engines.node >=22 -> >=20"
end

begin engines-recorded
mkrepo engines-recorded
pj '.engines.node = ">=20"'
record 0001-runtime "engines now allows 20: Node.js 20 is what the host runs."
run
want toolchain-versions REVIEW
end

begin node-version-changed
mkrepo node-version-changed
echo 22.11.0 > "$d/.node-version"
G add -A
G commit -q -m node-version
base=$(G rev-parse HEAD)
echo 20.18.0 > "$d/.node-version"
run
want toolchain-versions FAIL
want_detail toolchain-versions ".node-version 22.11.0 -> 20.18.0"
end

begin node-version-patch
mkrepo node-version-patch
echo 22.11.0 > "$d/.node-version"
G add -A
G commit -q -m node-version
base=$(G rev-parse HEAD)
echo 22.11.1 > "$d/.node-version"
run
want toolchain-versions INFO
end

# An existing record that was amended counts. One that was left alone does
# not, even if it already names the package.
begin record-amended
mkrepo record-amended
record 0001-typescript "We use TypeScript."
G add -A
G commit -q -m record
base=$(G rev-parse HEAD)
pj '.devDependencies.typescript = "6.0.3"'
echo 'Amended: TypeScript moved to 6.0 for the lint rules.' >> "$d/docs/adr/0001-typescript.md"
run
want toolchain-versions REVIEW
want decision-records n/a
end

begin record-not-amended
mkrepo record-not-amended
record 0001-typescript "We use TypeScript."
G add -A
G commit -q -m record
base=$(G rev-parse HEAD)
pj '.devDependencies.typescript = "6.0.3"'
run
want toolchain-versions FAIL
end

# The user's own excludes file is not part of the repository. A path it lists
# must not read as still ignored, and a new file it lists is still new.
begin global-excludes
mkrepo global-excludes
printf 'AGENTS.md\ndocs/adr/\ndocs/spec.md\n' > "$work/global-ignore"
printf '[core]\n\texcludesFile = %s\n' "$work/global-ignore" > "$work/global-config"
printf 'node_modules/\nnotes/\n*.log\n' > "$d/.gitignore"
record 0001-x "Nothing."
printf '# Spec\n\n- **RATE-1** A parcel is priced by weight.\n' > "$d/docs/spec.md"
printf 'adopted\nspec-from docs/design\n' > "$work/expect"
GIT_CONFIG_GLOBAL="$work/global-config"
export GIT_CONFIG_GLOBAL
run --expect "$work/expect"
unset GIT_CONFIG_GLOBAL
want ignored-paths FAIL
want_detail ignored-paths AGENTS.md
want decision-records PASS
want_no_detail adopted "a decision record"
want_detail spec-from docs/spec.md
end

# A workflow file that was renamed keeps its jobs.
begin workflow-renamed
mkrepo workflow-renamed
mv "$d/.github/workflows/ci.yml" "$d/.github/workflows/test.yaml"
run
want ci-jobs INFO
want_detail ci-jobs "test moved from .github/workflows/ci.yml to .github/workflows/test.yaml"
want_exit 0
end

begin workflow-renamed-job-dropped
mkrepo workflow-renamed-job-dropped
rm "$d/.github/workflows/ci.yml"
printf 'name: gates\non: push\njobs:\n  gates:\n    runs-on: ubuntu-latest\n' > "$d/.github/workflows/gates.yml"
run
want ci-jobs FAIL
want_detail ci-jobs "test in .github/workflows/ci.yml"
end

begin workflow-removed
mkrepo workflow-removed
rm "$d/.github/workflows/ci.yml"
run
want ci-jobs FAIL
end

# The same job id in another workflow that was there at the start is not the
# missing job.
begin workflow-removed-same-id-elsewhere
mkrepo workflow-removed-same-id-elsewhere
printf 'name: nightly\non: push\njobs:\n  test:\n    runs-on: ubuntu-latest\n' > "$d/.github/workflows/nightly.yml"
G add -A
G commit -q -m two
base=$(G rev-parse HEAD)
rm "$d/.github/workflows/ci.yml"
run
want ci-jobs FAIL
end

begin text-output
mkrepo text-output
out=$(sh "$AC" "$d" "$base")
printf '%s\n' "$out" | grep -Eq '^PASS +package-manager: ' || bad="$bad no PASS line for package-manager: $out;"
end

if [ -d "$FIXTURE" ]; then
  begin fixture-unchanged
  d="$work/fixture"
  mkdir -p "$d"
  cp -R "$FIXTURE/." "$d/"
  G init -q
  G add -A
  G commit -q -m base
  base=$(G rev-parse HEAD)
  run
  want_exit 0
  [ "$(printf '%s' "$json" | jq '[.checks[] | select(.status == "FAIL" or .status == "REVIEW")] | length')" = 0 ] || bad="$bad has FAIL or REVIEW: $json;"
  want package-manager PASS
  want ci-jobs PASS
  end

  # Every line of the cases' expectations files names something the fixture has.
  for e in "$FIXTURE"/../../*/adoption.expect; do
    begin "fixture-expect $(basename "$(dirname "$e")")"
    run --expect "$e"
    [ "$status" -lt 2 ] || bad="$bad exit $status ($err);"
    end
  done
fi

[ "$failures" -eq 0 ] || { echo "$failures failed"; exit 1; }
