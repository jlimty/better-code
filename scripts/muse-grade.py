#!/usr/bin/env python3
"""Grades one Muse Code eval run against a case's graders, as `claude plugin eval` does.

  muse-grade.py [--no-judge] GRADERS_DIR WORKSPACE < trace.jsonl

Reads the run's trace (`muse exec --json`) on stdin and prints the grade as
JSON. GRADERS_DIR must be a case's graders folder under this repository's
evals/. The workspace is agent-written: a file a grader names is read only if
its real path, symlinks resolved, stays inside the workspace. regex, file_exists and tool_used graders are checked here; an
llm grader gets three `claude -p --model haiku` votes (the eval tool's default
judge) and passes on a majority. --no-judge skips llm graders (they then count
as neither passed nor failed). Nothing in the workspace is run.

A tool_used grader on the Skill tool passes when Muse loaded the skill: through
its read_skill tool, or by opening the skill's SKILL.md itself (read_file, or
cat in its shell).
"""

import concurrent.futures as cf
import glob
import json
import os
import re
import subprocess
import sys

EVALS = os.path.realpath(os.path.join(os.path.dirname(os.path.abspath(__file__)), "..", "evals"))

args = sys.argv[1:]
judge_on = "--no-judge" not in args
args = [a for a in args if a != "--no-judge"]
if len(args) != 2:
    sys.exit("usage: muse-grade.py [--no-judge] GRADERS_DIR WORKSPACE < trace.jsonl")
graders_dir = os.path.realpath(args[0])
if not graders_dir.startswith(EVALS + os.sep):
    sys.exit(f"muse-grade: {args[0]} is not under {EVALS}")
ws = os.path.realpath(args[1])
if not os.path.isdir(ws):
    sys.exit(f"muse-grade: no workspace at {args[1]}")


def in_ws(rel):
    """The real path of rel in the workspace, or None if it resolves outside it."""
    p = os.path.realpath(os.path.join(ws, rel))
    return p if p.startswith(ws + os.sep) else None


trace_text = sys.stdin.read()
events = []
for line in trace_text.splitlines():
    try:
        events.append(json.loads(line))
    except ValueError:
        pass


def payload(e):
    return e.get("payload") or {}


def tool_name(e):
    return (payload(e).get("correlation_facts") or {}).get("tool_name")


final = ""
for e in events:
    if e.get("payload_type") == "run.terminal.completed":
        final = payload(e).get("text") or ""
if not final:
    final = "".join(payload(e).get("text") or "" for e in events
                    if e.get("payload_type") == "run.output.delta")
results = [e for e in events if e.get("payload_type") == "tool.result"]


def skill_loads(skill):
    by_tool = sum(1 for e in results if tool_name(e) == "read_skill"
                  and f'name="{skill}"' in (payload(e).get("text") or ""))
    # A file read or shell command names the path at the top of its result.
    by_file = sum(1 for e in results if tool_name(e) in ("bash", "read_file")
                  and f"{skill}/SKILL.md" in (payload(e).get("text") or "")[:600])
    return by_tool + by_file


def files():
    res = []
    for top, dirs, fs in os.walk(ws):  # does not follow directory symlinks
        dirs[:] = [d for d in dirs if d not in (".git", ".agents")]
        res += [os.path.relpath(os.path.join(top, f), ws) for f in fs]
    return sorted(res)


def parse(path):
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
    return meta, m.group(2).strip()


def text_of(target):
    if target == "trace":
        return trace_text
    if target == "files":
        return "\n".join(files())
    if target == "last_message":
        return final
    if isinstance(target, dict) and target.get("source") == "file":
        p = in_ws(target["path"])
        return open(p, errors="replace").read() if p and os.path.isfile(p) else None
    raise ValueError(f"unknown target {target!r}")


def judge(criterion, evidence):
    prompt = (
        "You are grading the output of an AI coding agent against a criterion.\n\n"
        f"<criterion>\n{criterion}\n</criterion>\n\n<evidence>\n{evidence}\n</evidence>\n\n"
        "Think it through in two or three sentences, then give your verdict on the "
        "last line as exactly VERDICT: PASS or VERDICT: FAIL.")
    r = subprocess.run(["claude", "-p", "--model", "haiku", "--tools", ""], input=prompt,
                       capture_output=True, text=True, timeout=300)
    verdicts = re.findall(r"VERDICT:\W*(PASS|FAIL)\b", r.stdout.upper())
    if not verdicts:
        raise RuntimeError("judge gave no verdict: " + (r.stdout or r.stderr)[:200])
    return verdicts[-1] == "PASS", r.stdout.strip()


def grade(path):
    name = os.path.basename(path)[:-3]
    meta, body = parse(path)
    kind = meta["type"]
    res = {"name": name, "type": kind}
    if kind == "regex":
        text = text_of(meta.get("target", "trace"))
        flags = re.M if "m" in meta.get("flags", "") else 0
        found = text is not None and re.search(meta["pattern"], text, flags) is not None
        if meta.get("match") == "not_contains":
            res["passed"] = text is not None and not found
        else:
            res["passed"] = found
        if text is None:
            res["note"] = "target file missing"
    elif kind == "file_exists":
        res["passed"] = any(in_ws(os.path.relpath(m, ws))
                            for m in glob.glob(os.path.join(glob.escape(ws), meta["path"])))
    elif kind == "tool_used":
        if meta.get("tool") != "Skill":
            raise ValueError(f"{name}: only tool_used on Skill is supported")
        skill = re.search(r"better-code-[a-z]+", meta["input_match"]).group(0)
        n = skill_loads(skill)
        lo, hi = int(meta.get("min", 1)), meta.get("max")
        res["passed"] = n >= lo and (hi is None or n <= int(hi))
        res["note"] = f"{skill} loaded {n}x"
    elif kind == "llm":
        evidence = text_of(meta["focus"])
        if not judge_on:
            res["passed"] = None
            res["note"] = "not judged"
        elif evidence is None:
            res["passed"] = False
            res["note"] = "focus file missing"
        else:
            with cf.ThreadPoolExecutor(3) as ex:
                votes = list(ex.map(lambda _: judge(body, evidence), range(3)))
            res["passed"] = sum(v for v, _ in votes) >= 2
            res["note"] = "votes: " + " ".join("PASS" if v else "FAIL" for v, _ in votes)
            res["reasons"] = [r for _, r in votes]
    else:
        raise ValueError(f"{name}: unknown grader type {kind}")
    return res


paths = sorted(os.path.join(graders_dir, f) for f in os.listdir(graders_dir) if f.endswith(".md"))
with cf.ThreadPoolExecutor(6) as ex:
    graded = list(ex.map(grade, paths))
print(json.dumps({"passed": all(g["passed"] is not False for g in graded),
                  "graders": graded, "final_message": final}, indent=2))
