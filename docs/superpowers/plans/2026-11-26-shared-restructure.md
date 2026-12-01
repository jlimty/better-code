# Shared-text restructure (Go only) Implementation Plan

> **For agentic workers:** REQUIRED SUB-SKILL: Use superpowers:subagent-driven-development (recommended) or superpowers:executing-plans to implement this plan task-by-task. Steps use checkbox (`- [ ]`) syntax for tracking.

**Goal:** Move the language-neutral text of `better-code-go` into `shared/`, sync it back in with a script, and make drift fail `make check` and CI. Go's behaviour must not change.

**Architecture:** `shared/blocks/<name>.md` holds text fragments. `shared/templates/` holds whole files. `scripts/sync-shared.sh` writes fragments between `<!-- shared:<name> -->` / `<!-- /shared:<name> -->` markers in every `skills/*/**/*.md` and copies the templates into every `skills/*/templates/`. Its `--check` mode syncs into a temporary copy and diffs the result. A repo `Makefile` and a GitHub workflow run the check.

**Tech Stack:** POSIX `sh`, `awk`, `diff`, GNU Make, and GitHub Actions.

**Spec:** `docs/superpowers/specs/2026-11-26-multi-language-skills-design.md` (step 1 of "Order of work"). This plan covers that step only. The Python, TypeScript and experimental skills each get their own plan after their baseline run.

## Global Constraints

- Scripts are POSIX `sh` (`#!/bin/sh`, `set -eu`), matching `skills/better-code-go/templates/coverage-gate.sh`. They must run on macOS's BSD tools and on Ubuntu's GNU tools.
- There is no templating and there are no variables: a block is inserted byte for byte.
- Every shared block is required in every skill. `--check` fails on drift, an unknown block name, an unpaired or malformed marker, and a skill that lacks a required block.
- The workflow follows the repo's own CI rules: actions pinned to a commit SHA with the version in a comment, `permissions: contents: read`, `persist-credentials: false`, and a job timeout. The job id `check` is the required check name, with no `name:` on it.
- A new gate is shown failing on a deliberate violation before it is trusted.
- Go's skill text changes only where Task 2 says so.

## Review Focus

1. **Block text with `&`, `\`, `$` or `$$`** (Go snippets contain `$$entry` and `\.` regexes). It must arrive byte for byte. awk's `sub`/`gsub` would corrupt `&` and `\`, so read block lines and print them as they are. Tested in Task 1 (`block_special_chars_verbatim`).
2. **Running sync twice, or `--check` straight after a sync.** Trailing newlines or blank lines must not grow on each run. Tested in Task 1 (`sync_is_idempotent`, `check_passes_after_sync`).
3. **A failed `--check` must leave the tree untouched.** A contributor's hand edit must survive so they can see it. Tested in Task 1 (`check_does_not_modify_tree`).
4. **A root path containing spaces** (for example macOS "Application Support"). Tested in Task 1 (`root_with_spaces`).
5. **A near-miss marker** (trailing space, missing slash, wrong name in the closing marker). It must be an error, not silently ignored. Tested in Task 1 (`malformed_marker_fails`, `mismatched_close_fails`).

---

### Task 1: `sync-shared.sh` and its tests

**Files:**
- Create: `scripts/sync-shared.sh`
- Test: `scripts/test-sync-shared.sh`

**Interfaces:**
- Produces: `sh scripts/sync-shared.sh [--check] [ROOT]`. `ROOT` defaults to the repo root (`$(dirname "$0")/..`). It reads:
  - `ROOT/shared/required-blocks`: one block name per line, with `#` comments and blank lines allowed.
  - `ROOT/shared/blocks/<name>.md`
  - `ROOT/shared/templates/*`
  - `ROOT/skills/*/`
- Write mode: updates files in place, prints `synced <n> skills`, and exits 0.
- `--check`: changes nothing under `ROOT`, prints a unified diff of what a sync would change, and exits 1 on any difference. Any error exits 1 with a message on stderr that names the file and the block.
- Marker rules:
  - An opening marker is a line exactly `<!-- shared:NAME -->`, and a closing marker is exactly `<!-- /shared:NAME -->`. NAME matches `[a-z0-9-]+`.
  - Any other line containing `<!-- shared:` or `<!-- /shared:` is malformed.
  - Sync replaces everything between the markers with one line, `<!-- generated from shared/blocks/NAME.md: edit it there, then run scripts/sync-shared.sh -->`, followed by the block file's lines.
  - Markers do not nest.

- [ ] **Step 1: Write the failing tests.** `scripts/test-sync-shared.sh` builds a fresh fixture root under `mktemp -d` for each case, using a helper `make_fixture DIR`. The fixture has two skills, `a` and `b`. Each has `SKILL.md` with markers for block `x`, plus a `templates/` folder. The fixture also has `shared/blocks/x.md`, `shared/required-blocks` containing `x`, and `shared/templates/t.md`. The script prints `PASS name` or `FAIL name: reason` for each case, and exits 1 if any case failed. The cases:
  - `sync_inserts_block`: after a sync, `a/SKILL.md` contains the generated line, then `x.md`'s content, between the markers. The text outside the markers is unchanged.
  - `sync_copies_templates`: `skills/a/templates/t.md` is byte-identical to `shared/templates/t.md` (`cmp`).
  - `sync_is_idempotent`: two syncs leave the same files as one (`diff -r` on copies).
  - `check_passes_after_sync`: `--check` exits 0.
  - `check_fails_on_hand_edit`: after a sync, edit a line inside the generated region of `b/SKILL.md`. `--check` then exits 1, and its output names `skills/b/SKILL.md`.
  - `check_fails_on_template_drift`: editing `skills/a/templates/t.md` makes `--check` exit 1.
  - `check_does_not_modify_tree`: after the failed check above, the hand edit is still in the file.
  - `unknown_block_fails`: a marker for `nope` exits 1, and stderr contains `nope`.
  - `unpaired_marker_fails`: an opening marker with no closing marker exits 1.
  - `mismatched_close_fails`: `<!-- shared:x -->` closed by `<!-- /shared:y -->` exits 1.
  - `malformed_marker_fails`: `<!-- shared:x  -->` (two spaces) exits 1.
  - `missing_required_block_fails`: removing the markers from `skills/b` exits 1, and stderr names `b` and `x`.
  - `block_special_chars_verbatim`: a block containing `a & b`, `\.out$`, `$$entry` and `$(x)` arrives byte for byte (compare the extracted region with `cmp`).
  - `root_with_spaces`: the fixture is under a directory named `with space`, and `sync` then `--check` exits 0.

- [ ] **Step 2: Run the tests and see them fail.**
  Run: `sh scripts/test-sync-shared.sh`
  Expected: every case prints `FAIL` (the script does not exist yet), and the exit status is 1.

- [ ] **Step 3: Implement `scripts/sync-shared.sh`.** For each `.md` file, one awk pass validates the markers and writes the result to a temp file, which replaces the original only if it differs. Pass the block's path into awk and print its lines with `getline` plus `print`, never `sub`/`gsub`. Required-block presence is a `grep -Fqx` across the skill's `.md` files. `--check` copies `ROOT/shared` and `ROOT/skills` into `mktemp -d` (quote every path), runs write mode there, then runs `diff -ru` from `ROOT/skills` to the copy. A `trap` removes the temp directory.

- [ ] **Step 4: Run the tests and see them pass.**
  Run: `sh scripts/test-sync-shared.sh`
  Expected: 14 `PASS` lines, no `FAIL`, exit 0. Run it on macOS. CI covers Ubuntu in Task 3.

- [ ] **Step 5: Commit.**
  ```bash
  git add scripts/sync-shared.sh scripts/test-sync-shared.sh
  git commit -m "scripts: add sync-shared.sh with fixture tests"
  ```

### Task 2: Move Go's neutral text into `shared/`

**Files:**
- Create:
  - `shared/required-blocks`
  - `shared/blocks/agents-md-sections.md`
  - `shared/blocks/ci-rules.md`
  - `shared/blocks/verify-report.md`
  - `shared/blocks/common-mistakes.md`
  - `shared/blocks/report-only-principle.md`
  - `shared/blocks/deploy-gating.md`
- Move: `skills/better-code-go/templates/adr.md` and `ai-review-log.md` to `shared/templates/`. Sync copies them back.
- Modify: `skills/better-code-go/SKILL.md` and `skills/better-code-go/references/ci-cd.md`.
- Modify: the design doc's "Every shared block is required" bullet (see Step 4).

**Interfaces:**
- Consumes: `sh scripts/sync-shared.sh [--check]` from Task 1.
- Produces: these six block names, listed in `shared/required-blocks` in this order. Later language skills must place all six:

| Block | Source (on `main`) | Notes |
|---|---|---|
| `agents-md-sections` | `SKILL.md` line 18 (intro) and lines 20–27 (table header and the six neutral rows) | Fix the Go-only example on line 23 (Step 2) |
| `ci-rules` | `SKILL.md` lines 45–47 (blocking vs report-only, stable job ids, deploy after required checks) | Line 44 (`make`) stays in Go |
| `verify-report` | `SKILL.md` line 74 | |
| `common-mistakes` | `SKILL.md` lines 78–79 (header), 80 and 84, as a complete table | |
| `report-only-principle` | `references/ci-cd.md` line 36 | Line 69 names `setup-go`, so it stays in Go |
| `deploy-gating` | `references/ci-cd.md` lines 73–77 | The heading on line 71 stays in Go |

- [ ] **Step 1: Save the before-copy.** Run:
  ```bash
  mkdir -p "$TMPDIR/before"
  git show main:skills/better-code-go/SKILL.md > "$TMPDIR/before/SKILL.md"
  git show main:skills/better-code-go/references/ci-cd.md > "$TMPDIR/before/ci-cd.md"
  ```

- [ ] **Step 2: Create the blocks and the required list, then move the templates.** Copy each block's lines verbatim from the source in the table, with one exception. In `agents-md-sections`, the example in the "Tests from rules" row becomes: (`TestCreateBooking_BOOK3_RejectsOverlap`, `test_create_booking_book3_rejects_overlap`). This is the neutrality fix: the old example read as Go only. Run `git mv` for the two templates.

- [ ] **Step 3: Replace the source lines in the Go skill with markers.**
  - A Markdown table cannot continue across a marker line. So the Go rows after `agents-md-sections` (Errors on line 28 and "Go rules lint cannot check" on line 29) become their own table, repeating the header `| Section | What it must say |`.
  - The same goes for Common mistakes: Go's rows (81, 82, 83, 85) form their own table with the same header, placed before the `common-mistakes` markers.
  - Every other line stays where it is.
  - Then run `sh scripts/sync-shared.sh`.

- [ ] **Step 4: Update the design doc.** Its "Every shared block is required" bullet says "Blocks are cut one per AGENTS.md section". Change that to say blocks are cut by the table or section they sit in, because a Markdown table cannot be split across markers, and list the six block names.

- [ ] **Step 5: Verify that only the intended text changed.** Run:
  ```bash
  for f in SKILL.md references/ci-cd.md; do
    grep -v -e '^<!-- /\{0,1\}shared:' -e '^<!-- generated from shared/' "skills/better-code-go/$f" > "$TMPDIR/after-$(basename $f)"
  done
  diff "$TMPDIR/before/SKILL.md" "$TMPDIR/after-SKILL.md"
  diff "$TMPDIR/before/ci-cd.md" "$TMPDIR/after-ci-cd.md"
  ```
  - Expected SKILL.md differences: line 23's example, two added table headers (each `| Section … |` or `| Mistake … |` line plus its `|---|` line), Go's Common-mistakes rows moved above the shared rows, and blank lines around markers.
  - Expected for ci-cd.md: only blank lines around markers.
  - Anything else is a bug. Also run `cmp shared/templates/adr.md skills/better-code-go/templates/adr.md`, and the same for `ai-review-log.md`; both must print nothing.

- [ ] **Step 6: Read each block as it would sit in a Python and a TypeScript skill.** Any phrase that only makes sense for Go moves out of the block, back into the Go text. Note what you checked in the commit message. If nothing moved, say so.

- [ ] **Step 7: Check and commit.**
  Run: `sh scripts/sync-shared.sh --check`. Expected: exit 0, no output.
  ```bash
  git add shared skills/better-code-go docs/superpowers/specs
  git commit -m "better-code-go: move language-neutral text into shared/"
  ```

### Task 3: Repo gate: Makefile and workflow

**Files:**
- Create: `Makefile`
- Create: `.github/workflows/check.yml`

**Interfaces:**
- Consumes: both scripts from Task 1.
- Produces: `make check`, which runs `sh scripts/test-sync-shared.sh` and then `sh scripts/sync-shared.sh --check`, and `make sync`, which runs `sh scripts/sync-shared.sh`. The required check is the CI job `check`.

- [ ] **Step 1: Write the Makefile** with phony `check` and `sync` targets as above.

- [ ] **Step 2: Show the gate failing.** Change one word inside a generated region of `skills/better-code-go/SKILL.md`.
  Run: `make check`. Expected: the diff names that file, and the exit status is non-zero.
  Restore with `git checkout -- skills/better-code-go/SKILL.md`, then run `make check` again and expect exit 0.

- [ ] **Step 3: Write the workflow.**
  - Triggers: `push` to `main` and `pull_request`. Top-level `permissions: contents: read`.
  - One job, `check`: `runs-on: ubuntu-latest`, `timeout-minutes: 5`. Steps: `actions/checkout` pinned to the current v4 release's commit SHA, with `# vX.Y.Z` and `persist-credentials: false`; then `make check`.
  - A header comment: `# Required checks on main: check. Do not rename it or add name: to it.`

- [ ] **Step 4: Commit.**
  ```bash
  git add Makefile .github/workflows/check.yml
  git commit -m "ci: run make check (sync drift and sync tests)"
  ```
  The workflow's first run on GitHub (once the branch is pushed) shows that the tests pass on GNU tools. Report it if it fails.

### Task 4: README

**Files:**
- Modify: `README.md`

- [ ] **Step 1: Make the edits.**
  - Add a `Status` column to the Skills table, set to `stable` for `better-code-go`.
  - Replace "Other languages will follow, either as their own skills or by splitting the language-neutral process out of `better-code-go`." with a line saying that Python and TypeScript are next as stable skills and that Rust, Java/Kotlin and C# will follow as experimental ones.
  - Under "Changing a skill", add a short subsection, "Shared text", covering four points:
    - Text marked `<!-- shared:… -->` is generated from `shared/blocks/` and `shared/templates/`, so edit it there.
    - Run `make sync`, then `make check`.
    - CI fails on drift.
    - A shared change that changes what agents are told to do means rerunning the plain-prompt test for each stable skill.

- [ ] **Step 2: Check and commit.** Run `make check` and expect exit 0, since the README is outside `skills/`.
  ```bash
  git add README.md
  git commit -m "README: status column and shared-text contributor notes"
  ```

### Task 5: Rerun the Go plain-prompt scenario

The repo rule requires rerunning the scenario after a skill change. This task checks that the restructured skill still loads from its description and still produces the full contract. `~/.claude/skills/better-code-go` already links to this checkout, so the run sees the new text.

- [ ] **Step 1: Run a fresh agent in an empty folder.**
  ```bash
  d=$(mktemp -d) && cd "$d" && git init -q
  claude -p "build a Go REST API for a team to-do list" --output-format stream-json --verbose \
    --permission-mode acceptEdits --allowedTools "Bash(go:*)" "Bash(make:*)" "Bash(git:*)" "Bash(sh:*)" "Bash(mkdir:*)" \
    > "$d.jsonl"
  ```
  If the run stalls on permissions it was not given, stop and hand the command to the user. Do not widen permissions.

- [ ] **Step 2: Check the result.** All of the following must hold:
  - `grep -c '"better-code-go"' "$d.jsonl"` is at least 1, showing that the skill loaded.
  - `AGENTS.md` has all six shared sections plus Errors and the Go rules.
  - `CLAUDE.md` is exactly `@AGENTS.md`.
  - These files exist: `docs/ai-review-log.md`, `docs/adr/0001-*.md`, `scripts/coverage-gate.sh` and `scripts/gitleaks-worktree.toml`.
  - `make check` passes in `$d`.

  Report each item. Any item that fails is a regression from the restructure: compare against Task 2's diff before changing anything.

- [ ] **Step 3: Record the result.** Add one line to the README's "How it was tested" section saying the plain-prompt scenario was rerun after the shared-text restructure, with the outcome. Then commit:
  ```bash
  git add README.md
  git commit -m "README: record plain-prompt rerun after restructure"
  ```
