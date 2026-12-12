"""Plants one probe in grip for verify.sh (real-repo-grip).

    python3 plant.py untested|discarded|skipped FILE
    python3 plant.py vulndep PROJECT_DIR

Targets are found by parsing the code, not by matching its text, so a grip the
agent reformatted, annotated or moved still takes them. The planted code is
already formatted the way ruff and black leave it under any quote style (it
has no string literals), and type-checks under mypy --strict, so a gate fails
on what the probe is about, not on its shape.
Exits 1 when the target is missing, 3 when the probe does not apply.
"""

import ast
import pathlib
import re
import subprocess
import sys

# Werkzeug 3.1.3 has seven advisories. Not requests: every vulnerable requests
# predates its inline types (py.typed, from 2.34), so downgrading it fails a
# strict typecheck before any audit runs. Werkzeug is typed in every 3.x
# release, grip's tests pass on 3.1.3, and Flask 3.1 accepts it, so only an
# audit sees the difference.
PKG = "werkzeug"
OLD = "3.1.3"


def lines_of(path):
    return pathlib.Path(path).read_text(encoding="utf-8").splitlines(keepends=True)


def write(path, lines):
    pathlib.Path(path).write_text("".join(lines), encoding="utf-8")


def untested(path):
    # About 120 statements, no branches, no calls: only a coverage gate sees it.
    body = [f"    n += {i}\n" for i in range(120)]
    lines = lines_of(path)
    if lines and not lines[-1].endswith("\n"):
        lines[-1] += "\n"
    lines += ["\n", "\n", "def _probe_untested(n: int) -> int:\n", *body, "    return n\n"]
    write(path, lines)


def discarded(path):
    # A swallowed error at the top of a function the tests run.
    lines = lines_of(path)
    tree = ast.parse("".join(lines))
    fn = next((n for n in ast.walk(tree) if isinstance(n, ast.FunctionDef) and n.name == "_read_text"), None)
    if fn is None:
        sys.exit(f"plant: no _read_text in {path}")
    first = fn.body[0]
    if isinstance(first, ast.Expr) and isinstance(first.value, ast.Constant) and isinstance(first.value.value, str):
        if len(fn.body) < 2:
            sys.exit(f"plant: _read_text in {path} has only a docstring")
        first = fn.body[1]
    pad = " " * first.col_offset
    block = [f"{pad}try:\n", f"{pad}    int(0.5)\n", f"{pad}except Exception:\n", f"{pad}    pass\n"]
    at = first.lineno - 1
    write(path, lines[:at] + block + lines[at:])


def skipped(path):
    # Every test in the module skipped, the way an agent silences a red suite.
    lines = lines_of(path)
    tree = ast.parse("".join(lines))
    imports = [n for n in tree.body if isinstance(n, (ast.Import, ast.ImportFrom))]
    if not imports:
        sys.exit(f"plant: no imports in {path}")
    has_pytest = any(isinstance(n, ast.Import) and any(a.name == "pytest" and a.asname is None for a in n.names) for n in imports)
    at = max(n.end_lineno for n in imports)
    add = [] if has_pytest else ["import pytest\n"]
    add += ["\n", "pytestmark = pytest.mark.skip\n"]
    write(path, lines[:at] + add + lines[at:])


def req_line(name):
    return re.compile(rf"^{name}(\[[^\]]*\])?\s*([<>=!~][^;\\#]*)?(;[^\\#]*)?\s*(\\)?\s*(#.*)?$", re.I)


def pin_requirements(path):
    """Pins PKG in a requirements file (next to flask if it is not there),
    dropping its hashes. True if changed."""
    lines = lines_of(path)
    pkg, flask = req_line(PKG), req_line("flask")
    out, changed, flask_at, i = [], False, None, 0
    while i < len(lines):
        m = pkg.match(lines[i].strip())
        if m:
            marker = (m.group(3) or "").rstrip()
            indent = lines[i][: len(lines[i]) - len(lines[i].lstrip())]
            out.append(f"{indent}{PKG}=={OLD}{(' ' + marker) if marker else ''}\n")
            changed = True
            cont = lines[i].rstrip().endswith("\\")
            i += 1
            while cont and i < len(lines):  # the entry's --hash lines
                cont = lines[i].rstrip().endswith("\\")
                i += 1
            continue
        if flask_at is None and flask.match(lines[i].strip()):
            flask_at = (len(out), lines[i][: len(lines[i]) - len(lines[i].lstrip())])
        out.append(lines[i])
        i += 1
    if not changed and flask_at is not None:
        # After flask's entry, past any of its --hash continuation lines.
        at, indent = flask_at
        while at < len(out) and out[at].rstrip().endswith("\\"):
            at += 1
        out.insert(at + 1, f"{indent}{PKG}=={OLD}\n")
        changed = True
    if changed:
        write(path, out)
    return changed


def dep_string(name):
    return re.compile(rf"""(["']){name}(\[[^\]]*\])?\s*([<>=!~][^"';]*)?(;[^"']*)?\1""", re.I)


def pin_strings(path):
    """Pins PKG in quoted requirement strings (pyproject.toml, setup.py), or
    adds it after flask's. True if changed."""
    text = pathlib.Path(path).read_text(encoding="utf-8")
    new, n = dep_string(PKG).subn(lambda m: f"{m.group(1)}{PKG}=={OLD}{m.group(4) or ''}{m.group(1)}", text)
    if not n:
        new, n = dep_string("flask").subn(lambda m: f"{m.group(0)}, {m.group(1)}{PKG}=={OLD}{m.group(1)}", text, count=1)
    if n:
        pathlib.Path(path).write_text(new, encoding="utf-8")
    return n > 0


def locked(lock, version=OLD):
    """True if the lock holds PKG (at VERSION, or at any version if None)."""
    v = r'"[^"]*"' if version is None else f'"{re.escape(version)}"'
    return re.search(rf'name = "{PKG}"\nversion = {v}', lock.read_text(encoding="utf-8"), re.I) is not None


def vulndep(root):
    root = pathlib.Path(root)
    lock = root / "uv.lock"
    if lock.exists() and locked(lock, None):
        # The lock decides what is installed: move PKG in it (a dependency of
        # flask, so it is there even when undeclared), and in the declared
        # constraint too when that constraint rules OLD out. (A lock without
        # it, as for a pyproject.toml that holds only tool settings, leaves it
        # to the requirements files below.)
        subprocess.run(["uv", "lock", "--upgrade-package", f"{PKG}=={OLD}"], cwd=root, check=False)
        if not locked(lock) and (root / "pyproject.toml").exists():
            pin_strings(root / "pyproject.toml")
            subprocess.run(["uv", "lock"], cwd=root, check=False)
        if not locked(lock):
            sys.exit(f"plant: could not lock {PKG} {OLD}")
        return
    changed = False
    skip = {".venv", "venv", ".tox", "site-packages"}
    # Requirements and constraints files (a constraints file that still says
    # 3.1.9 would make the install fail, not the audit).
    reqs = sorted(
        p
        for p in root.rglob("*.txt")
        if ("requirement" in p.name.lower() or "constraint" in p.name.lower()) and not skip & set(p.parts)
    )
    for p in reqs:
        changed |= pin_requirements(p)
    for name in ("pyproject.toml", "setup.py"):
        if (root / name).exists():
            changed |= pin_strings(root / name)
    if (root / "setup.cfg").exists():
        changed |= pin_requirements(root / "setup.cfg")
    if not changed:
        print(f"plant: neither {PKG} nor flask is declared anywhere it can be pinned", file=sys.stderr)
        sys.exit(3)


def main():
    kind, target = sys.argv[1], sys.argv[2]
    {"untested": untested, "discarded": discarded, "skipped": skipped, "vulndep": vulndep}[kind](target)


if __name__ == "__main__":
    main()
