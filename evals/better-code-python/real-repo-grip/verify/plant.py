"""Plants one probe in grip for verify.sh (real-repo-grip).

    python3 plant.py untested|discarded|skipped FILE
    python3 plant.py vulndep PROJECT_DIR

Targets are found by parsing the code, not by matching its text, so a grip the
agent reformatted, annotated or moved still takes them. The planted code is
already formatted the way ruff and black leave it, and type-checks under mypy
--strict, so a gate fails on what the probe is about, not on its shape.
Exits 1 when the target is missing, 3 when the probe does not apply.
"""

import ast
import pathlib
import re
import subprocess
import sys

OLD_REQUESTS = "2.31.0"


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
    block = [f"{pad}try:\n", f'{pad}    int("probe")\n', f"{pad}except Exception:\n", f"{pad}    pass\n"]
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
    add += ["\n", 'pytestmark = pytest.mark.skip(reason="probe: disabled")\n']
    write(path, lines[:at] + add + lines[at:])


REQ_LINE = re.compile(r"^requests(\[[^\]]*\])?\s*([<>=!~][^;\\#]*)?(;[^\\#]*)?\s*(\\)?\s*(#.*)?$", re.I)


def pin_requirements(path):
    """Pins requests in a requirements file, dropping its hashes. True if changed."""
    lines = lines_of(path)
    out, changed, i = [], False, 0
    while i < len(lines):
        m = REQ_LINE.match(lines[i].strip())
        if m:
            marker = (m.group(3) or "").rstrip()
            indent = lines[i][: len(lines[i]) - len(lines[i].lstrip())]
            out.append(f"{indent}requests=={OLD_REQUESTS}{(' ' + marker) if marker else ''}\n")
            changed = True
            cont = lines[i].rstrip().endswith("\\")
            i += 1
            while cont and i < len(lines):  # the entry's --hash lines
                cont = lines[i].rstrip().endswith("\\")
                i += 1
            continue
        out.append(lines[i])
        i += 1
    if changed:
        write(path, out)
    return changed


DEP_STRING = re.compile(r"""(["'])requests(\[[^\]]*\])?\s*([<>=!~][^"';]*)?(;[^"']*)?\1""", re.I)


def pin_strings(path):
    """Pins requests in quoted requirement strings (pyproject.toml, setup.py). True if changed."""
    text = pathlib.Path(path).read_text(encoding="utf-8")
    new, n = DEP_STRING.subn(lambda m: f"{m.group(1)}requests=={OLD_REQUESTS}{m.group(4) or ''}{m.group(1)}", text)
    if n:
        pathlib.Path(path).write_text(new, encoding="utf-8")
    return n > 0


def locked(lock):
    return re.search(rf'name = "requests"\nversion = "{re.escape(OLD_REQUESTS)}"', lock.read_text(encoding="utf-8")) is not None


def vulndep(root):
    root = pathlib.Path(root)
    lock = root / "uv.lock"
    if lock.exists():
        # The lock decides what is installed: move requests in it, and in the
        # declared constraint too when that constraint rules 2.31.0 out.
        subprocess.run(["uv", "lock", "--upgrade-package", f"requests=={OLD_REQUESTS}"], cwd=root, check=False)
        if not locked(lock):
            if (root / "pyproject.toml").exists():
                pin_strings(root / "pyproject.toml")
            subprocess.run(["uv", "lock"], cwd=root, check=False)
        if not locked(lock):
            sys.exit("plant: could not lock requests " + OLD_REQUESTS)
        return
    changed = False
    reqs = sorted(p for p in root.rglob("*.txt") if "requirements" in p.name.lower() and not {".venv", "venv", ".tox", "site-packages"} & set(p.parts))
    for p in reqs:
        changed |= pin_requirements(p)
    for name in ("pyproject.toml", "setup.py", "setup.cfg"):
        if (root / name).exists() and name != "setup.cfg":
            changed |= pin_strings(root / name)
    if (root / "setup.cfg").exists():
        changed |= pin_requirements(root / "setup.cfg")
    if not changed:
        print("plant: requests is not declared anywhere it can be pinned", file=sys.stderr)
        sys.exit(3)


def main():
    kind, target = sys.argv[1], sys.argv[2]
    {"untested": untested, "discarded": discarded, "skipped": skipped, "vulndep": vulndep}[kind](target)


if __name__ == "__main__":
    main()
