"""Ruff lint baseline for adopting rules in an existing Python repository.

Copy to scripts/lint_baseline.py. Lets a repository with lint findings it
cannot fix in one change still fail on any new one without bulk `# noqa`
suppressions. Ruff has no native baseline file, so this script keeps one.

    uv run python scripts/lint_baseline.py           compare Ruff with baseline
    uv run python scripts/lint_baseline.py --init    record today's findings
    uv run python scripts/lint_baseline.py --update  lower counts after fixes

The baseline, .ruff-baseline.json, holds one count for each file and rule.
The gate fails when a file has more findings of a rule than recorded, and
when it has fewer: run --update then, so that the fix cannot be undone
unnoticed. It counts, it does not track lines: fixing one finding and adding
another of the same rule to the same file passes. A reviewer reads the diff.

Exit 0: no finding beyond the baseline. 1: a new finding, or a stale
baseline. 2: Ruff did not run, its output could not be read, or the baseline
file is invalid.
"""

from __future__ import annotations

import json
import subprocess
import sys
from pathlib import Path
from typing import NoReturn

BASELINE = Path(".ruff-baseline.json")


def stop(status: int, message: str) -> NoReturn:
    print(f"lint-baseline: {message}", file=sys.stderr)
    sys.exit(status)


def relative_path(raw: str, root: Path) -> str:
    path = Path(raw)
    try:
        return path.resolve().relative_to(root).as_posix()
    except ValueError:
        return path.as_posix()


def run_ruff() -> list[dict[str, object]]:
    # Run the environment's own Ruff via sys.executable: no PATH lookup.
    # Ruff exits 0 when clean, 1 when findings exist, and 2 on config/CLI errors.
    cmd = [sys.executable, "-m", "ruff", "check", "--output-format=json", "."]
    try:
        proc = subprocess.run(cmd, capture_output=True, text=True, check=False)
    except OSError as exc:
        stop(2, f"ruff did not start: {exc}")

    if proc.returncode < 0:
        detail = f":\n{proc.stderr}" if proc.stderr else ""
        stop(2, f"ruff terminated by signal {-proc.returncode}{detail}")
    if proc.returncode not in (0, 1):
        stop(2, f"ruff failed with exit {proc.returncode}:\n{proc.stdout}{proc.stderr}")

    try:
        parsed: object = json.loads(proc.stdout)
    except json.JSONDecodeError as exc:
        stop(
            2,
            f"ruff output is not JSON ({exc}), exit {proc.returncode}:\n"
            f"{proc.stdout}{proc.stderr}",
        )
    if not isinstance(parsed, list):
        stop(
            2,
            f"ruff printed no findings list (exit {proc.returncode}):\n"
            f"{proc.stdout}{proc.stderr}",
        )
    diagnostics: list[dict[str, object]] = []
    for item in parsed:
        if not isinstance(item, dict):
            stop(2, f"ruff printed a malformed diagnostic: {item!r}")
        diagnostics.append(item)
    return diagnostics


def count_findings(
    diagnostics: list[dict[str, object]],
    root: Path,
) -> tuple[dict[str, int], list[tuple[str, object, object]]]:
    current: dict[str, int] = {}
    details: list[tuple[str, object, object]] = []
    for diag in diagnostics:
        severity = diag.get("severity", "error")
        if severity != "error":
            continue
        raw_file = diag.get("filename")
        if not isinstance(raw_file, str) or not raw_file:
            stop(2, f"ruff diagnostic has no filename: {diag!r}")
        raw_code = diag.get("code")
        if raw_code is None:
            code = "(no rule)"
        elif isinstance(raw_code, str) and raw_code:
            code = raw_code
        else:
            stop(2, f"ruff diagnostic has invalid code: {diag!r}")
        key = f"{relative_path(raw_file, root)} {code}"
        current[key] = current.get(key, 0) + 1
        loc = diag.get("location")
        row: object = loc.get("row", "?") if isinstance(loc, dict) else "?"
        details.append((key, row, diag.get("message", "")))
    return current, details


def load_baseline(path: Path) -> dict[str, int]:
    if not path.exists():
        return {}
    try:
        parsed: object = json.loads(path.read_text(encoding="utf-8"))
    except (OSError, json.JSONDecodeError) as exc:
        stop(2, f"{path} is not valid JSON: {exc}")
    if not isinstance(parsed, dict):
        stop(
            2,
            f'{path} must be a JSON object mapping "file rule" '
            "to a non-negative integer",
        )
    baseline: dict[str, int] = {}
    for key, value in parsed.items():
        if (
            not isinstance(key, str)
            or isinstance(value, bool)
            or not isinstance(value, int)
            or value < 0
        ):
            stop(
                2,
                f"{path} has invalid count for {key!r}: {value!r} "
                "(expected a non-negative integer)",
            )
        baseline[key] = value
    return baseline


def write_baseline(path: Path, counts: dict[str, int]) -> None:
    ordered = dict(sorted(counts.items()))
    path.write_text(f"{json.dumps(ordered, indent=2)}\n", encoding="utf-8")


def main(argv: list[str]) -> int:
    if len(argv) > 2:
        args_str = " ".join(argv[1:])
        stop(
            2,
            f"unexpected arguments {args_str}; use --init, --update or nothing",
        )
    mode = argv[1] if len(argv) == 2 else "check"
    if mode not in ("check", "--init", "--update"):
        stop(2, f"unknown argument {mode}; use --init, --update or nothing")

    diagnostics = run_ruff()
    current, details = count_findings(diagnostics, Path.cwd().resolve())

    if mode == "--init":
        if BASELINE.exists():
            stop(
                2,
                f"{BASELINE} exists; --init never replaces it. "
                "Use --update after fixes.",
            )
        write_baseline(BASELINE, current)
        print(f"lint-baseline: recorded {sum(current.values())} findings in {BASELINE}")
        return 0

    baseline = load_baseline(BASELINE)
    added = sorted(
        key for key, count in current.items() if count > baseline.get(key, 0)
    )
    fixed = sorted(
        key for key, count in baseline.items() if current.get(key, 0) < count
    )

    if mode == "--update":
        if added:
            lines = "\n".join(
                f"  {key}: {current[key]}, recorded {baseline.get(key, 0)}"
                for key in added
            )
            stop(1, f"--update never raises a count. Fix these first:\n{lines}")
        updated = {key: current[key] for key in baseline if current.get(key, 0) > 0}
        write_baseline(BASELINE, updated)
        before_total = sum(baseline.values())
        after_total = sum(updated.values())
        print(
            f"lint-baseline: {after_total} findings recorded, down from {before_total}"
        )
        return 0

    if added:
        print(
            "lint-baseline: new findings (file, rule: found, recorded):",
            file=sys.stderr,
        )
        for key in added:
            print(
                f"  {key}: {current[key]}, recorded {baseline.get(key, 0)}",
                file=sys.stderr,
            )
            for d_key, row, message in details:
                if d_key == key:
                    print(f"    line {row}: {message}", file=sys.stderr)
        return 1

    if fixed:
        print(
            "lint-baseline: fewer findings than recorded. "
            "Run --update and commit the baseline:",
            file=sys.stderr,
        )
        for key in fixed:
            print(
                f"  {key}: {current.get(key, 0)}, recorded {baseline[key]}",
                file=sys.stderr,
            )
        return 1

    print(f"lint-baseline: no finding beyond the {sum(baseline.values())} recorded")
    return 0


if __name__ == "__main__":
    sys.exit(main(sys.argv))
