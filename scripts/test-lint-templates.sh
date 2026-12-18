#!/bin/sh
# Runs the TypeScript skill's two lint templates on the cases the lint gate
# must flag (the table under "Lint additions" in the skill's
# references/typescript.md), each in a project of its own:
#
#   - templates/eslint.config.mjs on TypeScript 6.0, with ESLint,
#     typescript-eslint and eslint-plugin-sonarjs
#   - templates/oxlintrc.json and templates/lint-rules.mjs on TypeScript 7.0,
#     with oxlint and oxlint-tsgolint, and templates/lint-baseline.mjs with
#     that oxlint
#
# Each case is one file. Both linters must flag every case with the rule named
# below and leave the clean examples and the diff coverage script alone.
#
#   sh scripts/test-lint-templates.sh        (or: make lint-templates)
#
# This suite installs the linters from the npm registry, so it needs network
# access and `make check` does not run it. It installs with --ignore-scripts and
# runs each linter from the project's node_modules, never through npx. Run it after a change to either
# template, and when you raise a version below. It needs node, npm and jq.
# Exits 1 on any failure.
set -eu

here=$(cd "$(dirname "$0")" && pwd)
templates=$here/../skills/better-code-typescript/templates

# The versions the templates were last shown working with. Raise them together
# with the versions named in the skill's references.
ts6=6.0.3
eslint=10.17.0
tseslint=8.75.0
sonarjs=4.2.3
ts7=7.0.2
oxlint=1.97.0
tsgolint=7.0.2009

for tool in node npm jq; do
  command -v "$tool" > /dev/null || { echo "test-lint-templates: $tool is not installed" >&2; exit 1; }
done

work=$(mktemp -d "${TMPDIR:-/tmp}/lint-templates.XXXXXX")
trap 'rm -rf "$work"' EXIT
trap 'exit 1' HUP INT TERM

failed=0
pass() { echo "PASS $1"; }
fail() {
  echo "FAIL $1: $2"
  failed=1
}

# project DIR: the case files, the two clean files and a tsconfig.
project() {
  mkdir -p "$1/src" "$1/scripts"
  cp "$templates/coverage-diff.mjs" "$1/scripts/coverage-diff.mjs"
  printf 'node_modules/\n' > "$1/.gitignore"
  cat > "$1/tsconfig.json" <<'EOF'
{
	"compilerOptions": { "strict": true, "module": "nodenext", "target": "es2023", "noEmit": true, "types": [] },
	"include": ["src", "vitest.config.ts"]
}
EOF
  cat > "$1/src/lib.ts" <<'EOF'
export declare function work(): Promise<number>;
export declare function log(error: unknown): void;
EOF
  cat > "$1/src/floating-promise.ts" <<'EOF'
import { work } from "./lib.js";
export function run(): void {
	work();
}
EOF
  cat > "$1/src/misused-promise.ts" <<'EOF'
import { work } from "./lib.js";
export function run(values: number[]): void {
	values.forEach(async () => {
		await work();
	});
}
EOF
  cat > "$1/src/catch-without-variable.ts" <<'EOF'
import { work } from "./lib.js";
export async function run(): Promise<number | null> {
	try {
		return await work();
	} catch {
		return null;
	}
}
EOF
  cat > "$1/src/catch-handler-empty.ts" <<'EOF'
import { work } from "./lib.js";
export function run(): Promise<number | void> {
	return work().catch(() => {});
}
EOF
  cat > "$1/src/catch-handler-null.ts" <<'EOF'
import { work } from "./lib.js";
export function run(): Promise<number | null> {
	return work().catch(() => null);
}
EOF
  cat > "$1/src/caught-error-unused.ts" <<'EOF'
import { work } from "./lib.js";
export async function run(): Promise<number | null> {
	try {
		return await work();
	} catch (error) {
		return null;
	}
}
EOF
  cat > "$1/src/rethrow-without-cause.ts" <<'EOF'
import { log, work } from "./lib.js";
export async function run(): Promise<number> {
	try {
		return await work();
	} catch (error) {
		log(error);
		throw new Error("work failed");
	}
}
EOF
  cat > "$1/src/empty-catch.ts" <<'EOF'
import { work } from "./lib.js";
export async function run(): Promise<void> {
	try {
		await work();
	} catch (error) {}
}
EOF
  cat > "$1/src/throw-literal.ts" <<'EOF'
export function run(): never {
	throw "failed";
}
EOF
  cat > "$1/src/return-await.ts" <<'EOF'
import { log, work } from "./lib.js";
export async function run(): Promise<number> {
	try {
		return work();
	} catch (error) {
		log(error);
		throw new Error("work failed", { cause: error });
	}
}
EOF
  cat > "$1/src/stale-disable.ts" <<'EOF'
export function run(value: number): number {
	// eslint-disable-next-line no-console -- nothing here logs
	return value + 1;
}
EOF
  cat > "$1/src/coverage-ignore.ts" <<'EOF'
export function run(value: number): number {
	/* v8 ignore next */
	if (value > 1) return 2;
	return 1;
}
EOF
  cat > "$1/vitest.config.ts" <<'EOF'
export default { test: { coverage: { exclude: ["src/server.ts"] } } };
EOF
  # Clean: plain code, and a coverage ignore disabled with its reason.
  cat > "$1/src/clean.ts" <<'EOF'
import { log, work } from "./lib.js";
export async function run(): Promise<number> {
	try {
		return await work();
	} catch (error) {
		log(error);
		throw new Error("work failed", { cause: error });
	}
}
EOF
  cat > "$1/src/clean-ignore.ts" <<'EOF'
export function run(value: number): number {
	// eslint-disable-next-line no-warning-comments -- needs a dead peer. Logged 2026-12-14.
	/* v8 ignore next */
	if (value > 1) return 2;
	return 1;
}
EOF
}

# expect NAME FINDINGS FILE PATTERN: FINDINGS has a line for FILE that matches PATTERN.
expect() {
  if grep -F "$3:" "$2" | grep -qE "$4"; then
    pass "$1"
  else
    fail "$1" "no finding in $3 matches $4"
  fi
}

# clean NAME FINDINGS FILE: FINDINGS has no line for FILE.
clean() {
  if grep -qF "$3:" "$2"; then
    fail "$1" "$(grep -F "$3:" "$2" | head -1)"
  else
    pass "$1"
  fi
}

# cases PREFIX FINDINGS CATCH HANDLER EXCLUDE: the rows of the lint table. The
# last three arguments are the rule names for the three checks ESLint does with
# no-restricted-syntax.
cases() {
  expect "$1_floating_promise" "$2" src/floating-promise.ts 'no-floating-promises'
  expect "$1_misused_promise" "$2" src/misused-promise.ts 'no-misused-promises'
  expect "$1_catch_without_variable" "$2" src/catch-without-variable.ts "$3"
  expect "$1_catch_handler_empty" "$2" src/catch-handler-empty.ts "$4"
  expect "$1_catch_handler_null" "$2" src/catch-handler-null.ts "$4"
  expect "$1_caught_error_unused" "$2" src/caught-error-unused.ts 'no-unused-vars'
  expect "$1_rethrow_without_cause" "$2" src/rethrow-without-cause.ts 'preserve-caught-error'
  expect "$1_empty_catch" "$2" src/empty-catch.ts 'no-empty'
  expect "$1_throw_literal" "$2" src/throw-literal.ts 'only-throw-error'
  expect "$1_return_await" "$2" src/return-await.ts 'return-await'
  expect "$1_stale_disable" "$2" src/stale-disable.ts 'Unused eslint-disable directive'
  expect "$1_coverage_ignore" "$2" src/coverage-ignore.ts 'no-warning-comments'
  expect "$1_coverage_exclude" "$2" vitest.config.ts "$5"
  clean "$1_clean_file" "$2" src/clean.ts
  clean "$1_clean_ignore_with_reason" "$2" src/clean-ignore.ts
  clean "$1_clean_declarations" "$2" src/lib.ts
  clean "$1_clean_diff_coverage" "$2" scripts/coverage-diff.mjs
}

# --- templates/eslint.config.mjs on TypeScript 6.0 ---
p=$work/eslint
project "$p"
echo '{ "name": "lint-templates-eslint", "private": true, "type": "module" }' > "$p/package.json"
cp "$templates/eslint.config.mjs" "$p/eslint.config.mjs"
if (cd "$p" && npm install --ignore-scripts --no-audit --no-fund --save-exact -D "typescript@$ts6" "eslint@$eslint" "@eslint/js" \
  "typescript-eslint@$tseslint" "eslint-plugin-sonarjs@$sonarjs") > "$p/install.log" 2>&1; then
  # One line a finding: FILE: RULE MESSAGE, with the path relative to the project.
  (cd "$p" && node_modules/.bin/eslint --format json src vitest.config.ts scripts/coverage-diff.mjs) > "$p/eslint.json" 2> "$p/eslint.err" || true
  if jq -r --arg root "$(cd "$p" && pwd -P)/" \
    '.[] | (.filePath | ltrimstr($root)) as $f | .messages[] | "\($f): \(.ruleId // "") \(.message)"' \
    "$p/eslint.json" > "$p/findings" 2> /dev/null; then
    cases eslint "$p/findings" 'no-restricted-syntax' 'no-restricted-syntax' 'no-restricted-syntax'
  else
    fail eslint_runs "$(head -3 "$p/eslint.err" | tr '\n' ' ')"
  fi
else
  fail eslint_install "$(tail -3 "$p/install.log" | tr '\n' ' ')"
fi

# --- templates/oxlintrc.json and templates/lint-rules.mjs on TypeScript 7.0 ---
p=$work/oxlint
project "$p"
# No "type": "module": lint-rules.mjs must load in a CommonJS project too.
echo '{ "name": "lint-templates-oxlint", "private": true }' > "$p/package.json"
cp "$templates/oxlintrc.json" "$p/.oxlintrc.json"
cp "$templates/lint-rules.mjs" "$p/scripts/lint-rules.mjs"
if (cd "$p" && npm install --ignore-scripts --no-audit --no-fund --save-exact -D "typescript@$ts7" "oxlint@$oxlint" \
  "oxlint-tsgolint@$tsgolint") > "$p/install.log" 2>&1; then
  # oxlint prints FILE:LINE:COLUMN: MESSAGE [Error/PLUGIN(RULE)], with full paths.
  (cd "$p" && node_modules/.bin/oxlint --format unix) > "$p/oxlint.out" 2>&1 || true
  sed "s#^$(cd "$p" && pwd -P)/##" "$p/oxlint.out" > "$p/findings"
  if grep -q 'problem' "$p/findings"; then
    cases oxlint "$p/findings" 'catch-binds-error' 'catch-handler-takes-error' 'no-coverage-exclude'
    clean oxlint_clean_rules_file "$p/findings" scripts/lint-rules.mjs
    # The project's own compiler is the only TypeScript installed.
    if [ "$(cd "$p" && npm ls typescript --all 2> /dev/null | grep -c 'typescript@')" -eq 1 ]; then
      pass oxlint_one_typescript
    else
      fail oxlint_one_typescript "$(cd "$p" && npm ls typescript --all 2>&1 | tr '\n' ' ')"
    fi
    # templates/lint-baseline.mjs with the real oxlint: record the findings,
    # pass on the same findings, fail on one more, fail on one fewer.
    cp "$templates/lint-baseline.mjs" "$p/scripts/lint-baseline.mjs"
    base() { (cd "$p" && node scripts/lint-baseline.mjs "$@") > "$p/baseline.out" 2>&1; }
    # The script meets the lint rules it is copied beside.
    (cd "$p" && node_modules/.bin/oxlint --format unix scripts) 2>&1 | sed "s#^$(cd "$p" && pwd -P)/##" > "$p/scripts.findings"
    clean oxlint_clean_baseline_script "$p/scripts.findings" scripts/lint-baseline.mjs
    if base --init && base; then pass baseline_init_then_pass; else fail baseline_init_then_pass "$(tail -3 "$p/baseline.out" | tr '\n' ' ')"; fi
    cp "$p/src/empty-catch.ts" "$p/src/empty-catch.keep"
    printf 'export async function again(): Promise<void> {\n\ttry {\n\t\tawait work();\n\t} catch (error) {}\n}\n' >> "$p/src/empty-catch.ts"
    if base; then
      fail baseline_new_finding_fails "passed with a new finding"
    elif grep -q 'src/empty-catch.ts eslint(no-empty): 2, recorded 1' "$p/baseline.out"; then
      pass baseline_new_finding_fails
    else
      fail baseline_new_finding_fails "$(tail -3 "$p/baseline.out" | tr '\n' ' ')"
    fi
    mv "$p/src/empty-catch.keep" "$p/src/empty-catch.ts"
    mv "$p/src/throw-literal.ts" "$p/src/throw-literal.keep"
    if base; then
      fail baseline_fewer_findings_fail "passed with a stale baseline"
    elif grep -q 'fewer findings than recorded' "$p/baseline.out" && base --update && base; then
      pass baseline_fewer_findings_fail
    else
      fail baseline_fewer_findings_fail "$(tail -3 "$p/baseline.out" | tr '\n' ' ')"
    fi
  else
    fail oxlint_runs "$(head -3 "$p/findings" | tr '\n' ' ')"
  fi
else
  fail oxlint_install "$(tail -3 "$p/install.log" | tr '\n' ' ')"
fi

if [ "$failed" -ne 0 ]; then
  echo "test-lint-templates: failed"
  exit 1
fi
echo "test-lint-templates: both templates flag every case"
