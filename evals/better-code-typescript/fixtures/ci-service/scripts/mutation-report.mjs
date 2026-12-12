#!/usr/bin/env node
// Summarises a StrykerJS run and fails when no mutant was tested. Copy to
// scripts/mutation-report.mjs; the mutation script runs it after Stryker:
//
//   "mutation": "rm -rf reports/mutation && stryker run && node scripts/mutation-report.mjs"
//
// Stryker exits 0 when nothing was mutated or every mutant errored, so a run
// must show at least one mutant that a test killed, survived or timed out
// against: anything else is a failure, never a score.
import { existsSync, readFileSync } from "node:fs";

const report = "reports/mutation/mutation.json";
if (!existsSync(report)) {
	console.error(
		`mutation: ${report} not found: Stryker did not finish, or "json" is missing from reporters in stryker.config.json`,
	);
	process.exit(1);
}
const fail = (message) => {
	console.error(`mutation: ${message}`);
	process.exit(1);
};
let parsed;
try {
	parsed = JSON.parse(readFileSync(report, "utf8"));
} catch (error) {
	fail(`${report} is not valid JSON (${error.message})`);
}
const files = parsed?.files;
if (typeof files !== "object" || files === null) fail(`${report} has no "files" object`);
// The statuses of the mutation-testing-report schema. An unknown one means the
// report is not what this script was written for, so it is no score.
const known = new Set([
	"Killed",
	"Survived",
	"NoCoverage",
	"Timeout",
	"CompileError",
	"RuntimeError",
	"Ignored",
	"Pending",
]);
const counts = {};
const survivors = [];
for (const [file, entry] of Object.entries(files)) {
	if (!Array.isArray(entry?.mutants)) fail(`${file} in ${report} has no "mutants" list`);
	for (const mutant of entry.mutants) {
		if (!known.has(mutant?.status)) {
			fail(`${file}:${mutant?.location?.start?.line} has unknown status ${JSON.stringify(mutant?.status)}`);
		}
		counts[mutant.status] = (counts[mutant.status] ?? 0) + 1;
		if (mutant.status === "Survived" || mutant.status === "NoCoverage") {
			survivors.push(`${file}:${mutant.location.start.line} ${mutant.mutatorName} (${mutant.status})`);
		}
	}
}
for (const [status, n] of Object.entries(counts).sort(([a], [b]) => a.localeCompare(b))) {
	console.log(`${String(n).padStart(6)} ${status}`);
}
const tested = (counts.Killed ?? 0) + (counts.Survived ?? 0) + (counts.Timeout ?? 0);
if (tested === 0) {
	console.error("mutation: no mutant was tested; a failure, not a score");
	process.exit(1);
}
const killed = (counts.Killed ?? 0) + (counts.Timeout ?? 0);
console.log(`score: ${killed} of ${tested + (counts.NoCoverage ?? 0)} killed`);
if (survivors.length > 0) {
	console.log("survived (add a test, or log it as equivalent in docs/ai-review-log.md):");
	for (const line of survivors) console.log(`  ${line}`);
}
