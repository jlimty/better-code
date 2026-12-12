"""Test names for the rules gate, one per line, from pytest's own collection.

    uv run python scripts/rule_names.py OUTPUT [selection args...]

Collects the suite as `make test` would select it: the project's addopts
(`-m`, `-k`, `--lf`, paths), PYTEST_ADDOPTS and the selection arguments given here all
apply, and coverage is switched off for the listing only (`--no-cov`), so a
floor in addopts neither fails the listing nor changes the real run. It reads
the items left after deselection and drops each one that carries an
unconditional `skip` marker (on the test, its class or its module, or added by
a conftest hook at collection). For a parametrized test it writes the test's
own function name once, never a class name or a parameter id.

On success it writes the names to OUTPUT and exits 0. It exits non-zero, and
leaves OUTPUT alone, when collection fails (an import error, a bad option) or
when the selection leaves no test. A `skipif` marker or a `pytest.skip()` call
inside a test is conditional: the test still counts, and the reviewer checks it.
"""

import importlib.util
import sys
from pathlib import Path

import pytest


class Collector:
    """Records the final selection, after -m and -k have deselected items."""

    def __init__(self) -> None:
        self.names: dict[str, None] = {}  # ordered, without repeats

    @pytest.hookimpl(trylast=True)
    def pytest_collection_finish(self, session: pytest.Session) -> None:
        for item in session.items:
            if item.get_closest_marker("skip") is not None:
                continue
            if isinstance(item, pytest.Function):
                name = item.originalname
            else:
                name = item.name.split("[", 1)[0]
            self.names[name] = None


def main(argv: list[str]) -> int:
    if not argv:
        print("rule_names: usage: rule_names.py OUTPUT [selection args...]", file=sys.stderr)
        return 2
    output = Path(argv[0])
    # The cache provider stays on, so a configured --lf selects as it does in
    # the suite; a collect-only run does not write the cache.
    args = ["--collect-only", "-qq", *argv[1:]]
    # The coverage floor in addopts means nothing for a run that executes no test.
    if importlib.util.find_spec("pytest_cov") is not None:
        args.append("--no-cov")
    collector = Collector()
    status = pytest.main(args, plugins=[collector])
    if status != pytest.ExitCode.OK and status != pytest.ExitCode.NO_TESTS_COLLECTED:
        print(f"rule_names: pytest collection failed (exit {int(status)})", file=sys.stderr)
        return 1
    if not collector.names:
        print("rule_names: the selection leaves no test to list", file=sys.stderr)
        return 1
    output.write_text("".join(f"{name}\n" for name in collector.names))
    return 0


if __name__ == "__main__":
    sys.exit(main(sys.argv[1:]))
