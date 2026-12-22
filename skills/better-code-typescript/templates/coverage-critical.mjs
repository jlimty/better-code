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
// Add "config": "vitest.integration.config.ts" to an entry whose tests run
// under a secondary Vitest config. For each entry it runs Vitest on the listed
// test files only, with coverage
// limited to `path` (a file or a glob), and fails when those tests fail, when
// any listed file did not run or another one did, when `path` matches no
// measured file, or when `min` is not from 0 to 100. Line or branch coverage
// below `min` is reported, not enforced: its line ends in BELOW and the script
// still exits 0. The project's own thresholds are switched off for these runs, so the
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

for (const entry of entries) {
	if (entry === null || typeof entry !== "object" || Array.isArray(entry)) {
		fail(`bad entry ${JSON.stringify(entry)}: needs path, tests and min`);
	}
	const { path, tests, min, config } = entry;
	if (
		typeof path !== "string" ||
		!Array.isArray(tests) ||
		tests.length === 0 ||
		!tests.every((test) => typeof test === "string") ||
		typeof min !== "number"
	) {
		fail(`bad entry ${JSON.stringify({ path, tests, min })}: needs path, tests and min`);
	}
	if (config !== undefined && (typeof config !== "string" || config.length === 0)) {
		fail(`${path}: config ${JSON.stringify(config)} must be a non-empty path`);
	}
	// JSON reads 1e999 as Infinity, which no coverage can meet.
	if (!Number.isFinite(min) || min < 0 || min > 100) fail(`${path}: min ${min} is not a number from 0 to 100`);
	if (config !== undefined && !existsSync(config)) {
		fail(`${path}: Vitest config ${config} does not exist`);
	}
	for (const test of tests) {
		if (!existsSync(test)) fail(`${path}: test file ${test} does not exist`);
	}
	const dir = mkdtempSync(join(tmpdir(), "coverage-critical-"));
	tmpDirs.push(dir);
	// Do not pass --exclude on the CLI: Vitest replaces the project's
	// test.exclude with CLI --exclude flags. The project config excludes
	// .stryker-tmp/** (and any excluded test suites), and the check below
	// still fails loudly if any extra test file ran.
	const args = [
		vitest, "run", ...tests,
		...(config !== undefined ? [`--config=${config}`] : []),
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
	if (run.error) {
		rmSync(dir, { recursive: true, force: true });
		fail(`${path}: Vitest did not start (${run.error.message})`);
	}
	if (run.status !== 0) {
		rmSync(dir, { recursive: true, force: true });
		fail(`${path}: its tests failed (exit ${run.status ?? run.signal})`);
	}
	const testsFile = join(dir, "tests.json");
	if (!existsSync(testsFile)) fail(`${path}: Vitest wrote no test report`);
	const results = JSON.parse(readFileSync(testsFile, "utf8")).testResults;
	if (!Array.isArray(results)) fail(`${path}: the test report has no testResults list`);
	const ran = new Set(results.map((r) => resolve(String(r?.name))));
	const wanted = new Set(tests.map((test) => resolve(test)));
	const extra = [...ran].filter((name) => !wanted.has(name));
	if (extra.length > 0) fail(`${path}: other test files ran too (${extra.join(", ")}); name each file exactly`);
	// A listed file that did not run (a project include that leaves it out) gives
	// coverage from fewer tests than the entry claims, or from none.
	const missing = tests.filter((test) => !ran.has(resolve(test)));
	if (missing.length > 0) fail(`${path}: listed test files did not run (${missing.join(", ")})`);
	const summaryFile = join(dir, "coverage-summary.json");
	if (!existsSync(summaryFile)) fail(`${path}: Vitest wrote no coverage summary`);
	const summary = JSON.parse(readFileSync(summaryFile, "utf8"));
	rmSync(dir, { recursive: true, force: true });
	const count = (n) => Number.isInteger(n) && n >= 0;
	for (const metric of ["lines", "branches"]) {
		const m = summary?.total?.[metric];
		if (!count(m?.total) || !count(m?.covered) || m.covered > m.total) {
			fail(`${path}: the coverage summary has bad ${metric} counts ${JSON.stringify(m)}`);
		}
	}
	const files = Object.keys(summary).filter((key) => key !== "total");
	if (files.length === 0 || summary.total.lines.total === 0) {
		fail(`${path}: matched no measured file (a typo, or excluded by the project's coverage.exclude)`);
	}
	const { lines, branches } = summary.total;
	// From the counts, not pct, which is rounded to two places (94.996% shows as 95).
	const ok =
		lines.covered * 100 >= min * lines.total && (branches.total === 0 || branches.covered * 100 >= min * branches.total);
	const branchPct = branches.total === 0 ? "n/a" : String(branches.pct) + "%";
	console.log(
		`coverage-critical: ${path} from ${tests.join(", ")}: lines ${lines.pct}%, branches ${branchPct} (min ${min}%) ${ok ? "ok" : "BELOW (reported, not enforced)"}`,
	);
}
