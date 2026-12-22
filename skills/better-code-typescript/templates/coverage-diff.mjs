#!/usr/bin/env node
// Run after the full Vitest run with the lcov reporter. All reported files
// count, regardless of the critical-module list. Align this extra check for
// *missing* files with the project's production paths, relative to the package.
// Coverage below the floors is reported, not enforced: the script prints it and
// exits 0. Errors still fail: no lcov report, a production file missing from it,
// or git unable to find the base.
import { spawnSync } from "node:child_process";
import { accessSync, constants, readFileSync, realpathSync } from "node:fs";
import { delimiter, isAbsolute, join, relative, resolve, sep } from "node:path";

function expectsCoverage(file) {
	return file.startsWith("src/") && /\.[cm]?[jt]sx?$/.test(file)
		&& !/\.(?:d|test|spec)\.[cm]?[jt]sx?$/.test(file) && !file.includes("/__tests__/");
}

function fail(message) {
	console.error("coverage-diff: " + message);
	process.exit(1);
}

// --base (or COVERAGE_DIFF_BASE, ignored on a GitHub pull request, where the
// PR base decides) compares from the merge base to the working tree. Add --head to check a committed range, ignoring local edits.
// Thresholds come only from flags, so the required command shows them.
function options(args) {
	const flags = new Map();
	for (let i = 0; i < args.length; i += 2) {
		const flag = args[i];
		if (!["--base", "--head", "--lcov", "--min", "--min-lines", "--min-branches", "--min-changed"].includes(flag)) {
			fail("unknown argument " + flag);
		}
		if (!args[i + 1]?.trim() || args[i + 1].startsWith("--")) fail(flag + " requires a value");
		flags.set(flag, args[i + 1]);
	}
	const pullRequest = process.env.GITHUB_BASE_REF || /^pull_request/.test(process.env.GITHUB_EVENT_NAME ?? "");
	const base = flags.get("--base") ?? (pullRequest ? undefined : process.env.COVERAGE_DIFF_BASE);
	const head = flags.get("--head");
	if (base !== undefined && !base.trim()) fail("empty coverage base");
	if (head && !base) fail("--head requires --base");
	const min = flags.get("--min") ?? "80";
	function percent(flag) {
		const value = flags.get(flag) ?? min;
		if (!/^\d+(?:\.\d+)?$/.test(value) || Number(value) > 100) fail(value + " is not a number from 0 to 100");
		// Kept as an exact fraction, so 64.4% of 250 is exactly 161.
		const [whole, fraction = ""] = value.split(".");
		return { text: value, num: BigInt(whole + fraction), den: 10n ** BigInt(fraction.length) };
	}
	const count = flags.get("--min-changed") ?? "5";
	if (!/^\d+$/.test(count) || !Number.isSafeInteger(Number(count))) fail("--min-changed must be a non-negative integer");
	return {
		base, head, lcov: flags.get("--lcov") ?? "coverage/lcov.info",
		minLines: percent("--min-lines"), minBranches: percent("--min-branches"), minChanged: Number(count),
	};
}

// Package managers prepend project binaries to PATH. Use an installed Git,
// skipping relative directories and node_modules/.bin shims.
function installedGit() {
	for (const dir of (process.env.PATH ?? "").split(delimiter)) {
		if (!isAbsolute(dir) || dir.split(sep).includes("node_modules")) continue;
		const path = join(dir, process.platform === "win32" ? "git.exe" : "git");
		try {
			accessSync(path, constants.X_OK);
			return path;
		} catch (error) {
			if (!["ENOENT", "ENOTDIR", "EACCES"].includes(error.code)) throw error;
		}
	}
	fail("git not found on PATH");
}

const gitPath = installedGit();

function git(args, optional = false) {
	const result = spawnSync(gitPath, args, { encoding: "utf8", maxBuffer: 64 * 1024 * 1024 });
	if (result.error) fail(result.error.message);
	if (result.status === 0) return result.stdout;
	if (optional && result.status === 1) return null; // not found; 128 is a real error
	fail("git " + args[0] + " failed: " + result.stderr.trim());
}

// Only a directory outside any repository may skip. Any other Git error
// (dubious ownership, a broken config) fails with Git's own message.
function repositoryRoot() {
	const env = { ...process.env, LC_ALL: "C", LANGUAGE: "C" };
	const result = spawnSync(gitPath, ["rev-parse", "--show-toplevel"], { encoding: "utf8", env });
	if (result.error) fail(result.error.message);
	if (result.status === 0) return result.stdout.trimEnd();
	if (/not a git repository \(or any/.test(result.stderr)) return undefined;
	fail("git rev-parse failed: " + result.stderr.trim());
}

function commit(ref) {
	return git(["rev-parse", "--verify", "--quiet", "--end-of-options", ref + "^{commit}"], true)?.trim();
}

function localBase() {
	const remote = git(["symbolic-ref", "--quiet", "--short", "refs/remotes/origin/HEAD"], true)?.trim();
	const head = commit("HEAD");
	for (const ref of [remote, "origin/main", "origin/master", "main", "master"]) {
		const id = ref && commit(ref);
		if (id) return id === head ? "HEAD" : ref;
	}
	return "HEAD";
}

function comparison(opts) {
	const pr = !opts.base && process.env.GITHUB_BASE_REF;
	const label = opts.base || (pr ? "origin/" + pr : localBase());
	const hint = pr ? "; set fetch-depth: 0 on actions/checkout" : "";
	const head = opts.head || "HEAD";
	const target = commit(head);
	if (!target && !pr && !opts.base) return { label: "unborn HEAD" };
	if (!target) fail("head ref " + JSON.stringify(head) + " not found" + hint);
	const base = commit(pr ? "refs/remotes/" + label : label);
	if (!base) fail("base ref " + JSON.stringify(label) + " not found" + hint);
	const from = git(["merge-base", base, target], true)?.trim();
	if (!from) fail("cannot find merge-base with " + label + hint);
	return { label, from, to: pr || opts.head ? target : undefined };
}

function posix(path) {
	return path.split(sep).join("/");
}

function addRecord(record, line, number) {
	if (line.startsWith("DA:")) {
		const match = /^DA:([1-9]\d*),(\d+)(?:,[^,]+)?$/.exec(line);
		if (!match) fail("malformed DA record at line " + number);
		const n = Number(match[1]);
		record.lines.set(n, record.lines.get(n) || Number(match[2]) > 0);
	} else {
		const match = /^BRDA:([1-9]\d*),(\d+),(\d+),(-|\d+)$/.exec(line);
		if (!match) fail("malformed BRDA record at line " + number);
		const id = match.slice(1, 4).join(",");
		record.branches.set(id, { line: Number(match[1]), hit: record.branches.get(id)?.hit || Number(match[4]) > 0 });
	}
}

function readReport(path) {
	try {
		return readFileSync(path, "utf8");
	} catch (error) {
		if (error.code === "ENOENT") fail(path + ' not found; enable the "lcov" coverage reporter');
		fail(error.message);
	}
}

function startRecord(files, root, name) {
	if (!name) fail("empty SF in coverage report");
	const key = posix(relative(root, resolve(name)));
	if (!files.has(key)) files.set(key, { lines: new Map(), branches: new Map() });
	return { name: key, file: files.get(key), declared: {}, listed: { DA: 0, BRDA: 0 } };
}

// A block must list at least as many lines (DA) and branches (BRDA) as it
// declares (LF, BRF), so a stripped record cannot hide a changed file.
function endRecord(block, number) {
	for (const [total, detail] of [["LF", "DA"], ["BRF", "BRDA"]]) {
		if (block.listed[detail] < (block.declared[total] ?? 0)) {
			fail(block.name + " declares " + total + ":" + block.declared[total] + " but lists " + block.listed[detail] + " " + detail + " records (line " + number + ")");
		}
	}
}

// Reads one line inside or between SF blocks; returns the open block, if any.
function readLine(files, root, record, line, number) {
	if (line.startsWith("SF:")) {
		if (record) fail("missing end_of_record before line " + number);
		return startRecord(files, root, line.slice(3));
	}
	if (line === "end_of_record") {
		if (record) endRecord(record, number);
		return undefined;
	}
	if (/^(?:DA|BRDA):/.test(line)) {
		const kind = line.split(":")[0];
		if (!record) fail(kind + " record outside SF block at line " + number);
		addRecord(record.file, line, number);
		record.listed[kind]++;
	} else if (record && /^(?:LF|BRF):\d+$/.test(line)) {
		const [total, n] = line.split(":");
		record.declared[total] = Number(n);
	}
	return record;
}

function readCoverage(path, root) {
	const contents = readReport(path);
	const files = new Map();
	let record;
	for (const [i, line] of contents.split(/\r?\n/).entries()) record = readLine(files, root, record, line, i + 1);
	if (record) fail("missing end_of_record at end of " + path);
	if (![...files.values()].some(file => file.lines.size)) fail(path + " has no executable line records");
	return files;
}

// Read only the new side of zero-context hunks. A pure rename or a deletion
// contributes nothing. A line in the patch body can itself start with +++.
function addHunk(changed, file, line) {
	const hunk = /^@@ -\d+(?:,\d+)? \+(\d+)(?:,(\d+))? @@/.exec(line);
	if (!hunk) fail("invalid git hunk: " + line);
	const count = Number(hunk[2] ?? 1);
	if (!count) return;
	if (!file) fail("missing target path for " + line);
	const lines = changed.get(file) ?? new Set();
	for (let i = 0; i < count; i++) lines.add(Number(hunk[1]) + i);
	changed.set(file, lines);
}

function trackedChanges(patch) {
	const changed = new Map();
	let inHeader = false;
	let file;
	for (const line of patch.split("\n")) {
		if (line.startsWith("diff --git ")) {
			inHeader = true;
			file = undefined;
		} else if (inHeader && line.startsWith("+++ ")) {
			const name = line.slice(4).replace(/\t$/, "");
			const path = name.startsWith('"') ? JSON.parse(name) : name;
			if (path.startsWith("b/")) file = path.slice(2);
		} else if (line.startsWith("@@ ")) {
			inHeader = false;
			addHunk(changed, file, line);
		}
	}
	return changed;
}

function changes({ from, to }) {
	const changed = from ? trackedChanges(git([
		"-c", "core.quotePath=false", "diff", "--text", "--no-color", "--no-ext-diff", "--no-textconv",
		"--src-prefix=a/", "--dst-prefix=b/", "-M", "--unified=0", "--inter-hunk-context=0",
		from, ...(to ? [to] : []), "--",
	])) : new Map();
	if (!to) {
		const files = git(["ls-files", "-z", "--others", "--exclude-standard", ...(from ? [] : ["--cached"])]);
		for (const name of files.split("\0")) if (name) changed.set(name, null); // whole file
	}
	return changed;
}

function ranges(numbers) {
	const sorted = [...new Set(numbers)].sort((a, b) => a - b);
	const result = [];
	for (let i = 0; i < sorted.length; i++) {
		const start = sorted[i];
		while (sorted[i + 1] === sorted[i] + 1) i++;
		result.push(start === sorted[i] ? start : start + "-" + sorted[i]);
	}
	return result.join(", ");
}

function score(covered, total) {
	return total ? ((covered * 100) / total).toFixed(1) + "% (" + covered + "/" + total + ")" : "n/a";
}

function measure(file, record, added) {
	const includes = n => !added || added.has(n);
	const lines = [...record.lines].filter(([n]) => includes(n));
	const branches = [...record.branches.values()].filter(branch => includes(branch.line));
	const missing = lines.filter(([, hit]) => !hit).map(([n]) => n);
	const missedBranches = branches.filter(branch => !branch.hit).map(branch => branch.line);
	const lineHits = lines.length - missing.length;
	const branchHits = branches.length - missedBranches.length;
	let detail = file + ": lines " + score(lineHits, lines.length) + ", branches " + score(branchHits, branches.length);
	if (missing.length) detail += "; uncovered lines: " + ranges(missing);
	if (missedBranches.length) detail += "; uncovered branches on lines: " + ranges(missedBranches);
	return { lineHits, lineCount: lines.length, branchHits, branchCount: branches.length, detail };
}

// Use exact counts for both scopes. Zero branch outcomes satisfy the branch
// floor automatically. Even one outcome counts when the line minimum is met.
function meets(hits, count, min) {
	return BigInt(hits) * 100n * min.den >= min.num * BigInt(count);
}

function passes(stats, opts) {
	return meets(stats.lineHits, stats.lineCount, opts.minLines)
		&& meets(stats.branchHits, stats.branchCount, opts.minBranches);
}

function fileStatus(stats, opts) {
	if (stats.lineCount < opts.minChanged) return "aggregate only";
	return passes(stats, opts) ? "PASS" : "FAIL";
}

function check(opts, plan, files, cwd) {
	const measured = [];
	const total = { lineHits: 0, lineCount: 0, branchHits: 0, branchCount: 0 };
	for (const [file, added] of changes(plan)) {
		const record = files.get(file);
		if (!record) {
			if (expectsCoverage(posix(relative(cwd, file)))) fail(file + " missing from " + opts.lcov + "; check coverage.include");
			continue;
		}
		const stats = measure(file, record, added);
		total.lineHits += stats.lineHits;
		total.lineCount += stats.lineCount;
		total.branchHits += stats.branchHits;
		total.branchCount += stats.branchCount;
		if (stats.lineCount || stats.branchCount) {
			measured.push({ status: fileStatus(stats, opts), detail: stats.detail });
		}
	}
	if (total.lineCount < opts.minChanged) {
		console.log("coverage-diff: " + total.lineCount + " executable changed lines (< " + opts.minChanged + ", base " + plan.label + "), skipped");
		return;
	}
	const overall = passes(total, opts);
	const summary = "lines " + score(total.lineHits, total.lineCount)
		+ ", branches " + score(total.branchHits, total.branchCount)
		+ " (min " + opts.minLines.text + "%/" + opts.minBranches.text + "%, base " + plan.label + ")";
	if (!overall || measured.some(file => file.status === "FAIL")) {
		const details = measured.map(file => "  " + file.status + " " + file.detail);
		console.log("coverage-diff: BELOW the floor (reported, not enforced)\n  overall " + (overall ? "PASS" : "FAIL") + ": "
			+ summary + "\n" + details.join("\n"));
		return;
	}
	console.log("coverage-diff: " + summary + " ok");
}

const opts = options(process.argv.slice(2));
const ci = ![undefined, "", "0", "false"].includes(process.env.CI);
if (!opts.base && !process.env.GITHUB_BASE_REF && process.env.GITHUB_EVENT_NAME === "pull_request") {
	fail("pull_request is missing GITHUB_BASE_REF");
}
const root = repositoryRoot();
if (!root) {
	if (ci || opts.base || process.env.GITHUB_BASE_REF) fail("not a git repository");
	console.log("coverage-diff: skipped (not a git repository)");
} else {
	const cwd = realpathSync(".");
	const files = readCoverage(opts.lcov, realpathSync(root));
	if (ci && !opts.base && !process.env.GITHUB_BASE_REF) {
		console.log("coverage-diff: skipped (no PR base ref in CI)");
	} else {
		process.chdir(root);
		check(opts, comparison(opts), files, cwd);
	}
}
