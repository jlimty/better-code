#!/bin/sh
# Real Vitest/V8 companion to the offline LCOV suite. Needs the npm registry.
set -eu
root=$(cd "$(dirname "$0")/.." && pwd)
skill=$root/skills/better-code-typescript
work=$(mktemp -d "${TMPDIR:-/tmp}/diff-vitest.XXXXXX")
trap 'rm -rf "$work"' EXIT
trap 'exit 1' HUP INT TERM
unset CI GITHUB_BASE_REF GITHUB_EVENT_NAME COVERAGE_DIFF_BASE COVERAGE_DIFF_MIN
cd "$work"
mkdir src scripts
cp "$skill/templates/coverage-diff.mjs" "$skill/templates/coverage-critical.mjs" scripts/
# Exercise the documented command and both real gates on the same full run.
sed -n '/^   "test": /p' "$skill/references/adoption.md" | jq -Rse '
  {private:true, type:"module", scripts:(("{" + . + "}") | fromjson),
   criticalCoverage:[{path:"src/base.ts", tests:["base.test.ts"], min:100}]}
' > package.json
npm install --ignore-scripts --no-audit --no-fund --save-exact -D vitest@5.1.2 @vitest/coverage-v8@5.1.2
cat > vitest.config.ts <<'EOF'
export default { test: { coverage: {
  provider: "v8", reporter: ["lcov"], include: ["src/**/*.ts"]
} } };
EOF
echo 'export const base = 1;' > src/base.ts
cat > base.test.ts <<'EOF'
import { expect, test } from "vitest";
import { base } from "./src/base";
test("base", () => expect(base).toBe(1));
EOF
git init -q -b main
commit() {
  git add src scripts package.json vitest.config.ts ./*.test.ts
  git -c user.name=test -c user.email=test@example.invalid -c commit.gpgsign=false -c core.hooksPath=/dev/null commit -qm "$1"
}
commit baseline
git update-ref refs/remotes/origin/main HEAD
git checkout -qb feature
# Twenty covered lines can mask a five-line module at the aggregate floor.
awk 'BEGIN {for(i=1;i<=15;i++) print "export const n" i " = " i ";"}' > src/values.ts
cat >> src/values.ts <<'EOF'
export function label(n: number) {
  if (n === 1) return "one";
  if (n === 2) return "two";
  if (n === 3) return "three";
  if (n === 4) return "four";
  return "other";
}
EOF
cat > values.test.ts <<'EOF'
import { expect, test } from "vitest";
import * as values from "./src/values";
test("labels", () => expect([1, 2, 3, 4, 5].map(values.label))
  .toEqual(["one", "two", "three", "four", "other"]));
EOF
cat > src/price.ts <<'EOF'
export function price(allowed: boolean) {
  if (!allowed) throw Error("blocked");
  const amount = 10;
  const fee = 2;
  const tax = 1;
  return amount + fee + tax;
}
EOF
# Every run must exit 0: a miss is reported, not enforced. The arguments after
# the name are text the output must contain.
check() {
  name=$1
  shift
  commit "$name"
  result=0
  CI=true GITHUB_EVENT_NAME=pull_request GITHUB_BASE_REF=main npm test > output 2>&1 || result=$?
  for text in "$@"; do
    grep -Fq "$text" output || result=1
  done
  grep -q 'coverage-critical: src/base.ts .* ok' output || result=1
  if [ "$result" -ne 0 ]; then
    cat output >&2
    echo "FAIL $name" >&2
    exit 1
  fi
  echo "PASS $name"
}
below='BELOW the floor (reported, not enforced)'
check unimported "$below" 'overall PASS' 'FAIL src/price.ts:' 'uncovered lines: 2-6'
cat > price.test.ts <<'EOF'
import { expect, test } from "vitest";
import { price } from "./src/price";
test("price", () => expect(price(true)).toBe(13));
EOF
check missed_rejection "$below" 'overall PASS' 'FAIL src/price.ts:' 'uncovered branches on lines: 2'
echo 'test("denied", () => expect(() => price(false)).toThrow("blocked"));' >> price.test.ts
check covered 'branches 100.0% (10/10)' 'base origin/main) ok'
