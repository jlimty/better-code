#!/usr/bin/env python3
"""Grades one eval run against a case's checks.

  eval-grade.py GRADERS_DIR WORKSPACE [FINAL_FILE]

Prints the grade as JSON: {"passed": bool, "graders": [{"name", "type",
"passed", "note"?}]}. "passed" is true when no check failed. Nothing in the
workspace is run, and no agent's log is read: a run is judged by what it left
behind.

GRADERS_DIR is a case's graders folder under this repository's evals/. A
folder that does not exist holds no checks, and the grade passes. Each check
is one .md file whose front matter gives its type:

  file_exists  path: a glob, relative to the workspace
  regex        pattern, and target: files (the workspace's file list, one
               path a line, .git left out), last_message, or
               {source: file, path: P}. flags: m makes ^ and $ match at each
               line. match: not_contains passes when the pattern is absent.

The file list includes installed packages (node_modules), since the runner
grades before it removes them: a pattern over it must leave them out itself.

FINAL_FILE holds the agent's final message, which the agent's adapter saves
(scripts/eval-agent.sh). A check on last_message fails when no FINAL_FILE is
given or it is not a file: a run must not pass because nothing could be
checked.

The workspace is agent-written: a file a check names is read only if its real
path, symlinks resolved, stays inside the workspace.
"""

import glob
import json
import os
import re
import sys

EVALS = os.path.realpath(os.path.join(os.path.dirname(os.path.abspath(__file__)), "..", "evals"))
NO_FINAL = "the adapter gives no final message"

args = sys.argv[1:]
if len(args) not in (2, 3):
    sys.exit("usage: eval-grade.py GRADERS_DIR WORKSPACE [FINAL_FILE]")
graders_dir = os.path.realpath(args[0])
if not graders_dir.startswith(EVALS + os.sep):
    sys.exit(f"eval-grade: {args[0]} is not under {EVALS}")
ws = os.path.realpath(args[1])
if not os.path.isdir(ws):
    sys.exit(f"eval-grade: no workspace at {args[1]}")
final = None
if len(args) == 3 and os.path.isfile(args[2]):
    final = open(args[2], errors="replace").read()


def in_ws(rel):
    """The real path of rel in the workspace, or None if it resolves outside it."""
    p = os.path.realpath(os.path.join(ws, rel))
    return p if p.startswith(ws + os.sep) else None


def files():
    res = []
    for top, dirs, fs in os.walk(ws):  # does not follow directory symlinks
        dirs[:] = [d for d in dirs if d != ".git"]
        res += [os.path.relpath(os.path.join(top, f), ws) for f in fs]
    return sorted(res)


def parse_grader(path):
    m = re.match(r"---\n(.*?)\n---\n?(.*)", open(path).read(), re.S)
    if not m:
        raise ValueError(f"{path}: no front matter")
    meta = {}
    for line in m.group(1).splitlines():
        k, _, v = line.partition(":")
        k, v = k.strip(), v.strip()
        if v.startswith("{") and v.endswith("}"):
            meta[k] = dict((a.strip(), b.strip()) for a, b in
                           (p.split(":", 1) for p in v[1:-1].split(",")))
        elif len(v) >= 2 and v[0] == v[-1] and v[0] in "'\"":
            meta[k] = v[1:-1]
        else:
            meta[k] = v
    return meta


def text_of(target):
    """The text a regex check reads, and a note when there is none."""
    if target == "files":
        return "\n".join(files()), None
    if target == "last_message":
        return final, None if final is not None else NO_FINAL
    if isinstance(target, dict) and target.get("source") == "file":
        p = in_ws(target["path"])
        if p and os.path.isfile(p):
            return open(p, errors="replace").read(), None
        return None, "target file missing"
    raise ValueError(f"unknown target {target!r}")


def grade(path):
    name = os.path.basename(path)[:-3]
    meta = parse_grader(path)
    kind = meta.get("type")
    res = {"name": name, "type": kind}
    if kind == "regex":
        if "target" not in meta:
            raise ValueError(f"{name}: a regex check needs a target")
        text, note = text_of(meta["target"])
        flags = re.M if "m" in meta.get("flags", "") else 0
        found = text is not None and re.search(meta["pattern"], text, flags) is not None
        if meta.get("match") == "not_contains":
            res["passed"] = text is not None and not found
        else:
            res["passed"] = found
        if note:
            res["note"] = note
    elif kind == "file_exists":
        res["passed"] = any(in_ws(os.path.relpath(m, ws))
                            for m in glob.glob(os.path.join(glob.escape(ws), meta["path"])))
    else:
        raise ValueError(f"{name}: unknown check type {kind}")
    return res


paths = []
if os.path.isdir(graders_dir):
    paths = sorted(os.path.join(graders_dir, f) for f in os.listdir(graders_dir) if f.endswith(".md"))
try:
    graded = [grade(p) for p in paths]
except ValueError as e:
    sys.exit(f"eval-grade: {e}")
print(json.dumps({"passed": all(g["passed"] for g in graded), "graders": graded}, indent=2))
