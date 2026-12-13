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
# installed under another name. The package typescript keeps its version.
begin ts-side-by-side
mkrepo ts-side-by-side
pj '.devDependencies.typescript = "npm:@typescript/typescript6@6.0.2" | .devDependencies["@typescript/native"] = "npm:typescript@7.0.2"'
echo 'keep-version typescript' > "$work/expect"
run --expect "$work/expect"
want toolchain-versions PASS
want_detail toolchain-versions "typescript 7.0.2"
want keep-version:typescript PASS
want_exit 0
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

begin dep-major-info
mkrepo dep-major-info
pj '.dependencies.fastify = "6.0.0"'
run
want dependencies INFO
want_detail dependencies "fastify 5.1.0 -> 6.0.0"
want toolchain-versions PASS
want_exit 0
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
