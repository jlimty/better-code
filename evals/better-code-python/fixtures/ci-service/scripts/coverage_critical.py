"""Critical-module coverage gate, run by `make test` after the full suite.

Each `[[tool.critical-coverage]]` entry in pyproject.toml names a module (or
package) by path, the test files that are its own tests, and a minimum:

    [[tool.critical-coverage]]
    path = "src/app/booking.py"        # a file, or a glob "src/app/billing/*"
    tests = ["tests/test_booking.py"]  # only these tests count towards it
    min = 95

The module is measured from those tests alone, with branch coverage, so tests
written for other modules cannot meet its bar for it. Every Python file the
path matches is measured, including one that no test imports (it counts as
uncovered). The run fails if the tests fail, if the path matches no file, or
if coverage is below the minimum.
"""

import subprocess
import sys
import tempfile
import tomllib
from pathlib import Path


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
    raw_tests = entry["tests"]
    if not isinstance(raw_tests, list) or not raw_tests:
        print(f"FAIL: {path} lists no tests", file=sys.stderr)
        return False
    tests = [str(t) for t in raw_tests]
    minimum = str(entry["min"])
    rc = workdir / "coveragerc"
    data = workdir / "coverage.data"
    # A config of its own, so the project's [tool.coverage] (source, omit,
    # fail_under) cannot widen or loosen this measurement. `source` makes
    # coverage find every file in the directory, imported or not; the report
    # then keeps the files the path matches.
    lines = [
        "[run]",
        "branch = True",
        f"source = {source}",
        f"data_file = {data}",
        "[report]",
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
        "-p",
        "no:cacheprovider",
        "-o",
        "addopts=",
        *tests,
    ]
    if subprocess.run(run, check=False).returncode != 0:
        print(f"FAIL: the tests for {path} failed", file=sys.stderr)
        return False
    report = [
        sys.executable,
        "-m",
        "coverage",
        "report",
        f"--rcfile={rc}",
        "--show-missing",
        f"--fail-under={minimum}",
    ]
    if subprocess.run(report, check=False).returncode != 0:
        print(
            f"FAIL: {path} is below {minimum}% from its own tests, or matched nothing",
            file=sys.stderr,
        )
        return False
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
