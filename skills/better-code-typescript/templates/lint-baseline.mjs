// Copy to scripts/lint-baseline.mjs. Lets a repository with lint findings it
// cannot fix in one change still fail on a new one. oxlint has no baseline
// setting of its own (1.97, December 2026), so this script keeps one.
//
//   node scripts/lint-baseline.mjs           the lint gate: run oxlint, compare with the baseline
//   node scripts/lint-baseline.mjs --init    record today's findings; refuses if a baseline exists
//   node scripts/lint-baseline.mjs --update  lower the recorded counts after fixes; never raises one
//
// The baseline, .oxlint-baseline.json, holds one count for each file and rule.
// The gate fails when a file has more findings of a rule than recorded, and
// when it has fewer: run --update then, so that the fix cannot be undone
// unnoticed. It counts, it does not track lines: fixing one finding and adding
// another of the same rule to the same file passes. A reviewer reads the diff.
//
// Exit 0: no finding beyond the baseline. 1: a new finding, or a stale
// baseline. 2: oxlint did not run or its output could not be read.
import { spawnSync } from "node:child_process";
import { existsSync, readFileSync, writeFileSync } from "node:fs";

const BASELINE = ".oxlint-baseline.json";
const mode = process.argv[2] ?? "check";

function stop(status, message) {
	console.error(`lint-baseline: ${message}`);
	process.exit(status);
}

if (!["check", "--init", "--update"].includes(mode)) {
	stop(2, `unknown argument ${mode}; use --init, --update or nothing`);
}

// The project's own oxlint, by its path, run with this Node: nothing is looked
// up on PATH. Its exit status is 0 when clean and 1 when it has findings; a
// signal or any other status means oxlint failed and must never pass.
const OXLINT = "node_modules/oxlint/bin/oxlint";
if (!existsSync(OXLINT)) stop(2, `oxlint did not start: ${OXLINT} is not there. Install the dependencies and run this from the project root.`);
const run = spawnSync(process.execPath, [OXLINT, "--format", "json"], { encoding: "utf8", maxBuffer: 256 * 1024 * 1024 });
if (run.error) stop(2, `oxlint did not start: ${run.error.message}`);
if (run.signal) stop(2, `oxlint terminated by signal ${run.signal}${run.stderr ? `:\n${run.stderr}` : ""}`);
if (run.status !== 0 && run.status !== 1) {
	stop(2, `oxlint failed with exit ${run.status}:\n${run.stdout}${run.stderr}`);
}

let diagnostics;
try {
	diagnostics = JSON.parse(run.stdout)?.diagnostics;
} catch (error) {
	stop(2, `oxlint output is not JSON (${error.message}), exit ${run.status}:\n${run.stdout}${run.stderr}`);
}
if (!Array.isArray(diagnostics)) {
	stop(2, `oxlint printed no findings list (exit ${run.status}):\n${run.stdout}${run.stderr}`);
}

// Errors only: a warning does not fail oxlint either.
const current = Object.create(null);
for (const d of diagnostics) {
	if (d.severity !== "error") continue;
	const key = `${d.filename} ${d.code ?? "(no rule)"}`;
	current[key] = (current[key] ?? 0) + 1;
}

const sorted = (counts) => Object.fromEntries(Object.entries(counts).sort(([a], [b]) => (a < b ? -1 : a > b ? 1 : 0)));
const write = (counts) => writeFileSync(BASELINE, `${JSON.stringify(sorted(counts), null, "\t")}\n`);
const total = (counts) => Object.values(counts).reduce((sum, n) => sum + n, 0);

if (mode === "--init") {
	if (existsSync(BASELINE)) stop(2, `${BASELINE} exists; --init never replaces it. Use --update after fixes.`);
	write(current);
	console.log(`lint-baseline: recorded ${total(current)} findings in ${BASELINE}`);
	process.exit(0);
}

const baseline = Object.create(null);
if (existsSync(BASELINE)) {
	let parsed;
	try {
		parsed = JSON.parse(readFileSync(BASELINE, "utf8"));
	} catch (error) {
		stop(2, `${BASELINE} is not valid JSON: ${error.message}`);
	}
	if (parsed === null || typeof parsed !== "object" || Array.isArray(parsed)) {
		stop(2, `${BASELINE} must be a JSON object mapping "file rule" to a non-negative integer`);
	}
	for (const [key, value] of Object.entries(parsed)) {
		if (!Number.isInteger(value) || value < 0) {
			stop(2, `${BASELINE} has invalid count for ${JSON.stringify(key)}: ${JSON.stringify(value)} (expected a non-negative integer)`);
		}
		baseline[key] = value;
	}
}

const added = Object.keys(current).filter((key) => current[key] > (baseline[key] ?? 0));
const fixed = Object.keys(baseline).filter((key) => (current[key] ?? 0) < baseline[key]);

if (mode === "--update") {
	if (added.length > 0) {
		stop(1, `--update never raises a count. Fix these first:\n${added.map((key) => `  ${key}: ${current[key]}, recorded ${baseline[key] ?? 0}`).join("\n")}`);
	}
	const next = Object.create(null);
	for (const key of Object.keys(baseline)) if (current[key]) next[key] = current[key];
	write(next);
	console.log(`lint-baseline: ${total(next)} findings recorded, down from ${total(baseline)}`);
	process.exit(0);
}

if (added.length > 0) {
	console.error("lint-baseline: new findings (file, rule: found, recorded):");
	for (const key of added) {
		console.error(`  ${key}: ${current[key]}, recorded ${baseline[key] ?? 0}`);
		for (const d of diagnostics) {
			if (d.severity === "error" && `${d.filename} ${d.code ?? "(no rule)"}` === key) {
				console.error(`    line ${d.labels?.[0]?.span?.line ?? "?"}: ${d.message}`);
			}
		}
	}
	process.exit(1);
}
if (fixed.length > 0) {
	console.error("lint-baseline: fewer findings than recorded. Run --update and commit the baseline:");
	for (const key of fixed) console.error(`  ${key}: ${current[key] ?? 0}, recorded ${baseline[key]}`);
	process.exit(1);
}
console.log(`lint-baseline: no finding beyond the ${total(baseline)} recorded`);
