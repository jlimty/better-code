"""Critical-module coverage gate, run by `make test` after the full suite.

Each `[[tool.critical-coverage]]` entry in pyproject.toml names a module (or
package) by path, the test files that are its own tests, and a minimum:

    [[tool.critical-coverage]]
    path = "src/app/booking.py"        # a file, or a glob "src/app/billing/*"
    tests = ["tests/test_booking.py"]  # only these tests count towards it
    min = 95
    # Optional CLI-only pytest flags (long --flag or --flag=value options only):
    # pytest_args = ["--import-mode=importlib", "--ds=myproject.settings.test"]

The module is measured from those tests alone, with branch coverage, so tests
written for other modules cannot meet its bar for it. Every Python file the
path matches is measured, including one that no test imports (it counts as
uncovered). The run fails if the tests fail, if the path matches no file, if
an entry lacks tests or a min from 0 to 100 (nan and inf are rejected), if a
coverage report command fails, or if coverage (lines and branches together,
as coverage.py counts them) is below the minimum, compared exactly, without
rounding. Every entry is checked, and any failure fails the run.

Needs Python 3.11 or later (tomllib).
"""

import json
import math
import os
import subprocess
import sys
import tempfile
import tomllib
from pathlib import Path

DISALLOWED_PYTEST_FLAGS = frozenset({
    "--config-file",
    "--cov",
    "--no-cov",
    "--no-cov-on-fail",
    "--override-ini",
    "--pyargs",
})


def parse_pytest_args(path: str, raw: object) -> list[str] | None:
    """Validate optional per-entry CLI-only pytest flags.

    Only long options (--flag or --flag=value) are accepted so positional test
    paths and bundled short flags (-o, -p, -c) cannot widen the test selection
    or interfere with the gate's own coverage measurement.
    """
    if raw is None:
        return []
    if not isinstance(raw, list):
        print(f"FAIL: {path} pytest_args must be a list of --flag strings", file=sys.stderr)
        return None
    parsed: list[str] = []
    for item in raw:
        if not isinstance(item, str) or not item.startswith("--") or len(item) <= 2:
            print(
                f"FAIL: {path} pytest_args entry {item!r} must be a --flag or --flag=value option",
                file=sys.stderr,
            )
            return None
        flag = item.split("=", 1)[0]
        if any(c.isspace() for c in flag):
            print(
                f"FAIL: {path} pytest_args entry {item!r} has whitespace in the option name",
                file=sys.stderr,
            )
            return None
        if flag in DISALLOWED_PYTEST_FLAGS or flag.startswith("--cov-"):
            print(f"FAIL: {path} pytest_args forbids {flag}", file=sys.stderr)
            return None
        parsed.append(item)
    return parsed


def parse_tests(path: str, raw: object) -> list[str] | None:
    """Validate the non-empty list of test paths for an entry."""
    if not isinstance(raw, list) or not raw:
        print(f"FAIL: {path} lists no tests", file=sys.stderr)
        return None
    tests: list[str] = []
    for item in raw:
        if not isinstance(item, str) or not item:
            print(f"FAIL: {path} has invalid test entry {item!r}", file=sys.stderr)
            return None
        tests.append(item)
    return tests


def parse_min(path: str, raw: object) -> int | float | None:
    """Validate the numeric minimum percentage (0..100, finite)."""
    if not isinstance(raw, int | float) or isinstance(raw, bool):
        print(f"FAIL: {path} has no numeric min", file=sys.stderr)
        return None
    # TOML allows nan and inf, and nan compares false with everything, so it
    # would pass any coverage.
    if not math.isfinite(raw) or not 0 <= raw <= 100:
        print(f"FAIL: {path} has min {raw}, not a number from 0 to 100", file=sys.stderr)
        return None
    return raw


def source_dir(path: str) -> Path:
    """The directory to measure: the part of path before any glob character."""
    parts = Path(path).parts
    plain = list(parts[:-1])
    for i, part in enumerate(parts[:-1]):
        if any(c in part for c in "*?["):
            plain = list(parts[:i])
            break
    return Path(*plain) if plain else Path()


def check(entry: dict[str, object], workdir: Path) -> bool:
    path = str(entry["path"])
    source = source_dir(path)
    if not any(f.suffix == ".py" for f in Path().glob(path)):
        print(f"FAIL: {path} matches no Python file", file=sys.stderr)
        return False
    tests = parse_tests(path, entry.get("tests"))
    if tests is None:
        return False
    pytest_args = parse_pytest_args(path, entry.get("pytest_args"))
    if pytest_args is None:
        return False
    minimum = parse_min(path, entry.get("min"))
    if minimum is None:
        return False
    rc = workdir / "coveragerc"
    data = workdir / "coverage.data"
    # A config of its own, so the project's [tool.coverage] (source, omit,
    # fail_under) cannot widen or loosen this measurement. `source` plus
    # `include_namespace_packages` makes coverage find every file in the
    # directory, imported or not (including PEP 420 namespace packages); the
    # report then keeps the files the path matches.
    lines = [
        "[run]",
        "branch = True",
        f"source = {source}",
        f"data_file = {data}",
        "[report]",
        "include_namespace_packages = True",
        f"include = {path}",
    ]
    rc.write_text("\n".join(lines) + "\n")
    print(f"== {path} from {' '.join(tests)} (minimum {minimum}%)", flush=True)
    run = [
        sys.executable,
        "-m",
        "coverage",
        "run",
        f"--rcfile={rc}",
        "-m",
        "pytest",
        "-q",
        *pytest_args,
        "-p",
        "no:cacheprovider",
        "-o",
        "addopts=",
        "--",
        *tests,
    ]
    # Neither addopts, PYTEST_ADDOPTS nor PYTEST_PLUGINS applies: a test path
    # there, or a plugin that adds one, would run the whole suite, and tests for
    # other modules would count towards this one.
    dropped = ("PYTEST_ADDOPTS", "PYTEST_PLUGINS")
    env = {k: v for k, v in os.environ.items() if k not in dropped}
    if subprocess.run(run, check=False, env=env).returncode != 0:
        print(f"FAIL: the tests for {path} failed", file=sys.stderr)
        return False
    coverage = [sys.executable, "-m", "coverage"]
    report = [*coverage, "report", f"--rcfile={rc}", "--show-missing"]
    if subprocess.run(report, check=False).returncode != 0:
        print(f"FAIL: the coverage report for {path} failed", file=sys.stderr)
        return False
    # The verdict comes from exact counts, not from `--fail-under`, which
    # rounds the total first (94.7% passes a minimum of 95).
    summary = workdir / "coverage.json"
    json_report = [*coverage, "json", f"--rcfile={rc}", "-q", "-o", str(summary)]
    if subprocess.run(json_report, check=False).returncode != 0 or not summary.exists():
        print(f"FAIL: {path} has no coverage report (nothing was measured)", file=sys.stderr)
        return False
    totals = json.loads(summary.read_text())["totals"]
    covered = int(totals["covered_lines"]) + int(totals.get("covered_branches", 0))
    measured = int(totals["num_statements"]) + int(totals.get("num_branches", 0))
    if measured == 0:
        print(f"FAIL: {path} has nothing to measure", file=sys.stderr)
        return False
    percent = f"{100 * covered / measured:.1f}%"
    if covered * 100 < minimum * measured:
        print(
            f"FAIL: {path} is {percent} from its own tests, below {entry['min']}%",
            file=sys.stderr,
        )
        return False
    print(f"coverage_critical: {path} {percent} (min {entry['min']}%) ok")
    return True


def main() -> int:
    config = tomllib.loads(Path("pyproject.toml").read_text())
    entries = config.get("tool", {}).get("critical-coverage", [])
    if not entries:
        print(
            "coverage_critical: no [[tool.critical-coverage]] entries",
            file=sys.stderr,
        )
        return 1
    ok = True
    for entry in entries:
        with tempfile.TemporaryDirectory() as tmp:
            ok = check(entry, Path(tmp)) and ok
    return 0 if ok else 1


if __name__ == "__main__":
    sys.exit(main())
