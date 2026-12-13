#!/usr/bin/env python3
"""Grades one eval run against a case's graders, as `claude plugin eval` does.

  eval-grade.py --agent AGENT [--no-judge] GRADERS_DIR WORKSPACE < trace

Reads the run's trace on stdin and prints the grade as JSON. AGENT names the
trace format: one parser below for each adapter in scripts/agents/ (claude,
codex, copilot, dsh, agy, muse). GRADERS_DIR must be a case's graders folder
under this repository's evals/. The workspace is agent-written: a file a grader
names is read only if its real path, symlinks resolved, stays inside the
workspace. regex, file_exists and tool_used graders are checked here; an llm
grader gets three votes from the judge and passes on a majority. --no-judge
skips llm graders. "passed" counts every grader that is not an llm grader; the
llm graders are listed apart as "judged" and do not decide it. Nothing in
the workspace is run.

The judge is EVAL_JUDGE, one of JUDGES below: claude (the default, as the eval
tool's own judge is Claude Haiku), codex, copilot, agy, dsh or muse, so a run
needs a login to only one of them. EVAL_JUDGE_MODEL picks its model. Claude's
default is pinned by full id, so results stay comparable across alias moves;
the others default to the CLI's own model, recorded as "". Each judge runs
headless with no tools, or read-only where its CLI has no switch for none, in
an empty folder of its own, without your settings where its CLI allows. The
grade records {"cli", "model"} as "judge" (null with --no-judge): verdicts
from different judges are not comparable.

Each parser turns its agent's trace into the same two things: the final
message, and a list of tool calls as {"tool", "input"}. A call to the agent's
own skill tool becomes a Claude-style {"tool": "Skill", "input": {"skill": NAME}}.
Agents without a skill tool load a skill by opening its SKILL.md, so a file
read or shell command that names NAME/SKILL.md (the parser says which calls
are reads) adds the same Skill call. A tool_used grader then counts the calls
to its tool whose input, as JSON, matches its input_match pattern, for every
agent alike.

The parsers live here rather than in the shell adapters because traces are
JSON and differ in shape; parsing them in sh and jq in each adapter would be
longer, and harder to test, than one small function each.
"""

import concurrent.futures as cf
import glob
import json
import os
import re
import shutil
import subprocess
import sys
import tempfile

EVALS = os.path.realpath(os.path.join(os.path.dirname(os.path.abspath(__file__)), "..", "evals"))


def skill_call(name):
    return {"tool": "Skill", "input": {"skill": name.split(":")[-1]}}


def read_call(tool, text):
    """A call that opens files or runs a command; text is what it names."""
    return {"tool": tool, "input": {"text": text}, "reads": text}


def lines(trace):
    for line in trace.splitlines():
        try:
            e = json.loads(line)
        except ValueError:
            continue
        if isinstance(e, dict):
            yield e


def parse_claude(trace):
    """`claude -p --output-format stream-json --verbose`."""
    final, calls = "", []
    for e in lines(trace):
        if e.get("type") == "result":
            final = e.get("result") or ""
        if e.get("type") != "assistant":
            continue
        for c in (e.get("message") or {}).get("content") or []:
            if not isinstance(c, dict) or c.get("type") != "tool_use":
                continue
            inp = c.get("input") or {}
            if c.get("name") == "Skill":
                calls.append(skill_call(str(inp.get("skill", ""))))
            elif c.get("name") in ("Read", "Bash"):
                calls.append(read_call(c["name"], json.dumps(inp)))
            else:
                calls.append({"tool": c.get("name"), "input": inp})
    return final, calls


def parse_codex(trace):
    """`codex exec --json`: Codex has no skill tool; it reads SKILL.md in its shell."""
    final, calls = "", []
    for e in lines(trace):
        if e.get("type") != "item.completed":
            continue
        item = e.get("item") or {}
        if item.get("type") == "agent_message":
            final = item.get("text") or ""
        elif item.get("type") == "command_execution":
            calls.append(read_call("shell", item.get("command") or ""))
        elif item.get("type"):
            calls.append({"tool": item["type"], "input": {}})
    return final, calls


def parse_copilot(trace):
    """`copilot -p --output-format json`."""
    final, calls = "", []
    for e in lines(trace):
        d = e.get("data") or {}
        if e.get("type") == "assistant.message" and d.get("content"):
            final = d["content"]
        if e.get("type") != "tool.execution_start":
            continue
        args = d.get("arguments") or {}
        name = d.get("toolName")
        if name == "skill":
            calls.append(skill_call(str(args.get("skill", ""))))
        elif name in ("view", "bash", "shell", "powershell"):
            calls.append(read_call(name, json.dumps(args)))
        else:
            calls.append({"tool": name, "input": args})
    return final, calls


def parse_dsh(trace):
    """DeepSeek Harness, `dsh --profile headless --json`."""
    final, calls = "", []
    for e in lines(trace):
        if e.get("type") == "final":
            final = e.get("text") or ""
        if e.get("type") != "tool_call":
            continue
        inp = e.get("input") or {}
        if e.get("tool") == "skill":
            calls.append(skill_call(str(inp.get("name", ""))))
        elif e.get("tool") in ("read", "bash"):
            calls.append(read_call(e["tool"], json.dumps(inp)))
        else:
            calls.append({"tool": e.get("tool"), "input": inp})
    return final, calls


def parse_agy(trace):
    """Antigravity, `agy -p --output-format stream-json`: a tool step is
    reported ACTIVE and then DONE, so only DONE steps count. No skill tool."""
    final, calls = "", []
    for e in lines(trace):
        if e.get("event") == "result":
            final = (e.get("result") or {}).get("response") or ""
        s = e.get("step_update") or {}
        if e.get("event") != "step_update" or s.get("step_type") != "tool" or s.get("state") != "DONE":
            continue
        info = s.get("tool_info") or {}
        params = info.get("parameters") or {}
        if info.get("name") in ("view_file", "read_file", "run_command"):
            calls.append(read_call(info["name"], json.dumps(params)))
        else:
            calls.append({"tool": info.get("name"), "input": params})
    return final, calls


def parse_muse(trace):
    """`muse exec --json`. A tool result names its tool but not its input, so a
    file read or shell command is matched on the path at the top of its result."""
    final, deltas, calls = "", [], []
    for e in lines(trace):
        p = e.get("payload") or {}
        kind = e.get("payload_type")
        if kind == "run.terminal.completed":
            final = p.get("text") or ""
        elif kind == "run.output.delta":
            deltas.append(p.get("text") or "")
        elif kind == "tool.result":
            name = (p.get("correlation_facts") or {}).get("tool_name")
            text = p.get("text") or ""
            m = re.search(r'name="([^"]+)"', text)
            if name == "read_skill" and m:
                calls.append(skill_call(m.group(1)))
            elif name in ("bash", "read_file"):
                calls.append(read_call(name, text[:600]))
            else:
                calls.append({"tool": name, "input": {}})
    return final or "".join(deltas), calls


PARSERS = {"claude": parse_claude, "codex": parse_codex, "copilot": parse_copilot,
           "dsh": parse_dsh, "agy": parse_agy, "muse": parse_muse}


def with_skill_reads(calls):
    """Adds a Skill call for each skill whose SKILL.md a read or command names."""
    out = []
    for c in calls:
        out.append(c)
        for name in sorted(set(re.findall(r"([\w.-]+)/SKILL\.md", c.get("reads") or ""))):
            out.append(skill_call(name))
    return out


def usage():
    sys.exit("usage: eval-grade.py --agent " + "|".join(PARSERS) +
             " [--no-judge] GRADERS_DIR WORKSPACE < trace")


args = sys.argv[1:]
judge_on = "--no-judge" not in args
args = [a for a in args if a != "--no-judge"]
if len(args) != 4 or args[0] != "--agent":
    usage()
if args[1] not in PARSERS:
    sys.exit(f"eval-grade: no trace parser for agent {args[1]!r}")
parse = PARSERS[args[1]]
graders_dir = os.path.realpath(args[2])
if not graders_dir.startswith(EVALS + os.sep):
    sys.exit(f"eval-grade: {args[2]} is not under {EVALS}")
ws = os.path.realpath(args[3])
if not os.path.isdir(ws):
    sys.exit(f"eval-grade: no workspace at {args[3]}")

trace_text = sys.stdin.read()
final, calls = parse(trace_text)
calls = with_skill_reads(calls)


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


def judge_claude(model, d, prompt):
    return ["claude", "-p", "--model", model, "--tools", ""], prompt


def judge_codex(model, d, prompt):
    # As scripts/agents/codex.sh, but read-only, and the answer from -o.
    return (["codex", "exec", "--ephemeral", "--ignore-user-config", "--ignore-rules",
             "--disable", "plugins", "--disable", "apps", "--disable", "hooks",
             "--disable", "memories", "--skip-git-repo-check", "-s", "read-only",
             "-c", 'approval_policy="never"'] + (["-m", model] if model else []) +
            ["-o", os.path.join(d, "answer.txt"), "-"]), prompt


def judge_copilot(model, d, prompt):
    # An empty --available-tools leaves the model no tools; -s prints only the answer.
    return (["copilot", "-p", prompt, "-s", "--available-tools="] +
            (["--model", model] if model else []) +
            ["--no-ask-user", "--no-auto-update", "--no-remote", "--disable-builtin-mcps"]), None


def judge_agy(model, d, prompt):
    # Plan mode makes no edits, and the sandbox with no allow-rule refuses commands.
    return (["agy", "-p", prompt, "--mode", "plan", "--sandbox"] +
            (["--model", model] if model else [])), None


def judge_dsh(model, d, prompt):
    # The headless profile's read-only preset, approvals refused; the model, as in
    # scripts/agents/dsh.sh, through a --patch overlay; DSH_AGENTS_HOME (set in
    # judge()) leaves out ~/.agents/skills.
    patch = []
    if model:
        with open(os.path.join(d, "model.patch.yml"), "w") as f:
            f.write("- id: agent-default-model\n  name: \"@deepseek-ai/dsh-agent-default-model\"\n"
                    f"  config:\n    provider: {os.environ.get('DSH_PROVIDER', 'deepseek-account')}\n"
                    f"    model: {model}\n")
        patch = ["--patch", os.path.join(d, "model.patch.yml")]
    return ([dsh_bin(), "--profile", "headless"] + patch +
            ["--permission-mode", "read-only", "--approval-policy", "never", "-"]), prompt


def judge_muse(model, d, prompt):
    with open(os.path.join(d, "prompt.txt"), "w") as f:
        f.write(prompt)
    return (["muse", "exec", "--prompt-file", os.path.join(d, "prompt.txt")] +
            (["--model", model] if model else []) +
            ["--no-foreign-personal-context", "--approval-mode", "never", "--disable-shell",
             "--disable-write", "--disable-web-tools", "--user-input-auto-resolve",
             "--disable-request-user-input"]), None


def dsh_bin():
    app = "/Applications/DeepSeek Harness.app/Contents/Resources/runtime/cli/bin/dsh"
    if os.environ.get("DSH_BIN"):
        return os.environ["DSH_BIN"]
    return "dsh" if shutil.which("dsh") or not os.access(app, os.X_OK) else app


JUDGES = {"claude": judge_claude, "codex": judge_codex, "copilot": judge_copilot,
          "agy": judge_agy, "dsh": judge_dsh, "muse": judge_muse}
JUDGE_DEFAULT_MODEL = {"claude": "claude-haiku-5-5"}
judge_cli = os.environ.get("EVAL_JUDGE") or "claude"
if judge_cli not in JUDGES:
    sys.exit(f"eval-grade: EVAL_JUDGE is {judge_cli!r}; use one of " + ", ".join(JUDGES))
judge_model = os.environ.get("EVAL_JUDGE_MODEL") or JUDGE_DEFAULT_MODEL.get(judge_cli, "")


def judge(criterion, evidence):
    prompt = (
        "You are grading the output of an AI coding agent against a criterion.\n\n"
        f"<criterion>\n{criterion}\n</criterion>\n\n<evidence>\n{evidence}\n</evidence>\n\n"
        "Think it through in two or three sentences, then give your verdict on the "
        "last line as exactly VERDICT: PASS or VERDICT: FAIL.")
    with tempfile.TemporaryDirectory(prefix="eval-judge-") as d:
        os.mkdir(os.path.join(d, "cwd"))
        os.mkdir(os.path.join(d, "agents-home"))
        argv, stdin = JUDGES[judge_cli](judge_model, d, prompt)
        env = dict(os.environ, DSH_AGENTS_HOME=os.path.join(d, "agents-home"))
        r = subprocess.run(argv, input=stdin or "", capture_output=True, text=True,
                           timeout=300, cwd=os.path.join(d, "cwd"), env=env)
        answer = os.path.join(d, "answer.txt")
        out = open(answer, errors="replace").read() if os.path.isfile(answer) else r.stdout
    verdicts = re.findall(r"VERDICT:\W*(PASS|FAIL)\b", out.upper())
    if not verdicts:
        raise RuntimeError(f"{judge_cli} judge gave no verdict: " + (out or r.stderr)[:200])
    return verdicts[-1] == "PASS", out.strip()


def grade(path):
    name = os.path.basename(path)[:-3]
    meta, body = parse_grader(path)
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
        pattern = re.compile(meta.get("input_match") or "")
        n = sum(1 for c in calls if c["tool"] == meta["tool"]
                and pattern.search(json.dumps(c["input"])))
        lo, hi = int(meta.get("min", 1)), meta.get("max")
        res["passed"] = n >= lo and (hi is None or n <= int(hi))
        res["note"] = f"{meta['tool']} matched {n}x"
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
# The verdict rests on the deterministic graders. llm graders are listed apart
# as "judged": they advise, and a failed one does not fail the run.
print(json.dumps({"passed": all(g["passed"] is not False for g in graded if g["type"] != "llm"),
                  "judged": [{"name": g["name"], "passed": g["passed"], "note": g.get("note", "")}
                             for g in graded if g["type"] == "llm"],
                  "judge": {"cli": judge_cli, "model": judge_model} if judge_on else None,
                  "graders": graded, "final_message": final,
                  "skills_loaded": sorted({c["input"]["skill"] for c in calls if c["tool"] == "Skill"})},
                 indent=2))
