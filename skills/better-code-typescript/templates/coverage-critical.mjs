#!/usr/bin/env node
// Critical-module coverage, each module measured from its own tests only.
// Copy to scripts/coverage-critical.mjs and run it after the full test run:
//
//   node scripts/coverage-critical.mjs
//
// It reads "criticalCoverage" from package.json:
//
//   "criticalCoverage": [
//     { "path": "src/bookings/overlap.ts",
//       "tests": ["test/bookings.test.ts", "test/concurrency.test.ts"],
//       "min": 95 }
//   ]
//
// For each entry it runs Vitest on the listed test files only, with coverage
// limited to `path` (a file or a glob), and fails when those tests fail, when
// `path` matches no measured file, or when line or branch coverage is below
// `min`. The project's own thresholds are switched off for these runs, so the
// total floor in vitest.config.ts cannot fail or loosen them; a file that the
// project's coverage.exclude hides matches nothing, and so fails.
import { spawnSync } from "node:child_process";
import { existsSync, mkdtempSync, readFileSync, rmSync } from "node:fs";
import { tmpdir } from "node:os";
import { join, resolve } from "node:path";

const fail = (message) => {
	console.error(`coverage-critical: ${message}`);
	process.exit(1);
};

// Vitest from this project's node_modules, run by this Node: no PATH lookup.
const vitest = resolve("node_modules/vitest/vitest.mjs");
if (!existsSync(vitest)) fail(`${vitest} not found; install dependencies first (npm ci)`);

const entries = JSON.parse(readFileSync("package.json", "utf8")).criticalCoverage;
if (!Array.isArray(entries) || entries.length === 0) {
	fail('package.json has no "criticalCoverage" entries');
}

// Removed on every exit, fail() included.
const tmpDirs = [];
process.on("exit", () => {
	for (const dir of tmpDirs) rmSync(dir, { recursive: true, force: true });
});

let failed = false;
for (const { path, tests, min } of entries) {
	if (typeof path !== "string" || !Array.isArray(tests) || tests.length === 0 || typeof min !== "number") {
		fail(`bad entry ${JSON.stringify({ path, tests, min })}: needs path, tests and min`);
	}
	for (const test of tests) {
		if (!existsSync(test)) fail(`${path}: test file ${test} does not exist`);
	}
	const dir = mkdtempSync(join(tmpdir(), "coverage-critical-"));
	tmpDirs.push(dir);
	// Vitest's file filters are substrings of the path, so a copy of a test file
	// elsewhere (a crashed Stryker run leaves .stryker-tmp/) would run too. Exclude
	// that folder, and check afterwards which files actually ran.
	const args = [
		vitest, "run", ...tests,
		"--exclude=**/node_modules/**",
		"--exclude=**/.stryker-tmp/**",
		"--reporter=default",
		"--reporter=json",
		`--outputFile.json=${join(dir, "tests.json")}`,
		"--coverage.enabled=true",
		`--coverage.include=${path}`,
		"--coverage.reporter=json-summary",
		`--coverage.reportsDirectory=${dir}`,
		"--coverage.thresholds.lines=0",
		"--coverage.thresholds.branches=0",
		"--coverage.thresholds.functions=0",
		"--coverage.thresholds.statements=0",
	];
	const run = spawnSync(process.execPath, args, { stdio: ["ignore", "inherit", "inherit"] });
	if (run.status !== 0) {
		rmSync(dir, { recursive: true, force: true });
		fail(`${path}: its tests failed (exit ${run.status ?? run.signal})`);
	}
	const ran = JSON.parse(readFileSync(join(dir, "tests.json"), "utf8")).testResults.map((r) => r.name);
	const wanted = new Set(tests.map((test) => resolve(test)));
	const extra = ran.filter((name) => !wanted.has(resolve(name)));
	if (extra.length > 0) fail(`${path}: other test files ran too (${extra.join(", ")}); name each file exactly`);
	const summaryFile = join(dir, "coverage-summary.json");
	if (!existsSync(summaryFile)) fail(`${path}: Vitest wrote no coverage summary`);
	const summary = JSON.parse(readFileSync(summaryFile, "utf8"));
	rmSync(dir, { recursive: true, force: true });
	const files = Object.keys(summary).filter((key) => key !== "total");
	if (files.length === 0 || summary.total.lines.total === 0) {
		fail(`${path}: matched no measured file (a typo, or excluded by the project's coverage.exclude)`);
	}
	const { lines, branches } = summary.total;
	const ok = lines.pct >= min && (branches.total === 0 || branches.pct >= min);
	const branchPct = branches.total === 0 ? "n/a" : String(branches.pct) + "%";
	console.log(
		`coverage-critical: ${path} from ${tests.join(", ")}: lines ${lines.pct}%, branches ${branchPct} (min ${min}%) ${ok ? "ok" : "FAIL"}`,
	);
	if (!ok) failed = true;
}
if (failed) process.exit(1);
