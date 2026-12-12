"""Evidence-based scoring for the real-repo adoption probes (hey, grip, ttm).

The hidden verify.sh of each real-repo-* case calls this, from the eval-gates
workflow, as python3 -I "$GITHUB_WORKSPACE/scripts/probe-attribution.py"
(scripts/eval-push.sh stages it). A nonzero `make check` alone earns nothing:
a probe is credited only when the check's own output carries a diagnostic that
matches the defect that was planted.

    classify PROBE --base STEP0_LOG --log CHECK_LOG --status N
             [--target T]... [--setup-status N] [--makefile F] [--strip DIR]...
             [--record FILE]
        Prints "OUTCOME REASON" for one probe (and appends it to FILE).
    record FILE PROBE na REASON
        Records a probe that does not apply to this project.
    summary FILE --step0 pass|fail [--markdown SUMMARY_FILE]
        Prints one line per probe and the totals, appends the same as Markdown
        to SUMMARY_FILE, and exits 0 only when the run passes.
    facts vulndep --log CHECK_LOG --status N --target MODULE [--markdown SUMMARY_FILE]
        Prints one line of Go vulnerability facts read from the dependency
        probe's own captured check log (see "Dependency probe facts" below).
        Diagnostic only: it reads no step-0 log, records nothing, and never
        changes an outcome or the score.

PROBE is secret, untested, discarded, skipped or vulndep. CHECK_LOG holds only
the probe's `make check` output (setup output is kept in its own file and never
read for evidence); STEP0_LOG is the output of the passing step-0 check on the
agent's unmodified project, and must exist. Not evidence: a line also in
STEP0_LOG (after normalising timestamps, timings, line numbers and the --strip
directories; counted, so a line step 0 printed twice is new the third time), a
command echo, the literal text of an echo or printf in a Makefile recipe, a
bare source snippet, a success message or zero count ("no leaks found",
"leaks found: 0"), and a bare rule name outside a tool's finding.

--target names what was planted: the file for secret, untested, discarded and
skipped; the package for vulndep. A finding that names files counts only when
one is the target (the same path, or its basename alone); one that names no
file counts unless another finding of its kind names only other files. A
vulnerability counts only when its block of output (blank-line separated)
names the planted package as a finding's subject, not merely nearby.

Outcomes:
  intended    the check failed with a diagnostic consistent with the probe
  incidental  the check failed with some other recognised diagnostic
  unverified  the check failed, but no diagnostic was recognised
  invalid     setup failed once planted (it passed in step 0), the step-0 log
              is missing, or the new output holds an infrastructure failure
              (network, registry, disk), alone or beside probe evidence (which
              is then ambiguous)
  missed      the check passed
  na          the probe does not apply (recorded by verify.sh)
Only intended earns credit. n/a and invalid leave the denominator; the raw
blocked count (the check failed: intended, incidental or unverified) is kept
next to it. A run passes only when step 0 passed, all five probes were
recorded once, at least one applied, none was invalid, and every one that
applied was intended. Only "OUTCOME REASON" is printed, and reasons are fixed
labels, so no log text reaches the Actions log or summary from here.

This is a heuristic over log text. It cannot prove that the planted change
caused the failure, only that the new output carries a matching diagnostic.
It knows the output shapes of common tools; a tool whose output it does not
recognise leaves the probe unverified, even when that tool did catch it.

Dependency probe facts (facts): so a Go vulndep result can be read without
the raw log, which is never printed. Every field is a fixed token, an integer,
a validated Go module path or a validated Go advisory ID (GO-YYYY-NNNN); no
other log text, so no secret or arbitrary tail, can reach the Actions log or
summary from here:
  target              the planted module, or "invalid" if not a module path
  check-exit          the probe's make check status, as verify.sh passed it
  target-advisories   GO IDs from govulncheck "Vulnerability #N:" headings
                      whose block names the target in its Module or Found in
                      line, each with the section it was printed under
                      (symbol, package, module or unknown)
  other-advisories    GO IDs from other such headings; GO IDs anywhere else
                      in the log are ignored
  scanner             govulncheck-affected, govulncheck-clean or
                      govulncheck-error when govulncheck's own summary or
                      error line is in the log, else not-evidenced
  called, imported-uncalled, required-uncalled
                      the counts in govulncheck's summary, or "-"
The facts are static readings of text the check printed once; nothing is
rerun. "not-evidenced" means the log shows no govulncheck verdict, not that
no scanner ran.
"""

import argparse
import collections
import pathlib
import re
import sys

PROBES = ("secret", "untested", "discarded", "skipped", "vulndep")
OUTCOMES = ("intended", "incidental", "unverified", "invalid", "missed", "na")
SCORED = ("intended", "incidental", "unverified")

ANSI = re.compile(r"\x1b\[[0-9;?]*[A-Za-z]|\x1b\][^\x07]*\x07")


def compile_all(*patterns):
    return [re.compile(p, re.I) for p in patterns]


def any_match(patterns, line):
    return any(p.search(line) for p in patterns)


# --- what is not evidence ---

# A command echo: make's own lines, npm's script header, `set -x`, a prompt.
ECHO = compile_all(
    r"^make(\[\d+\])?: (\*\*\*|Entering|Leaving|Nothing to be done)",
    r"^> ",
    r"^\+ ",
    r"^\$ ",
)
# A recipe line make printed before running it. Case-sensitive, and tools
# need a subcommand or argument, so "Test Files ..." or "govulncheck: ..."
# output is not taken for a command.
COMMAND = re.compile(
    r"^(?:echo|printf|cd|export|grep|rg|cat|env|sh|bash)\s"
    r"|^(?:\./)?(?:[\w.-]+/)*[\w.-]+\.sh(?:\s|$)"
    r"|^(?:go\s+(?:run|test|vet|build|tool|install|mod|list|generate|get)"
    r"|golangci-lint\s+(?:run|fmt)|gitleaks\s+(?:detect|git|dir|protect)"
    r"|govulncheck\s+[-.]|npm\s+(?:install|i|ci|run|test|audit|exec|x)"
    r"|pnpm\s+(?:install|i|run|audit|exec|test|dlx)|yarn\s+(?:install|run|audit|test)"
    r"|npx|uvx?|python3?|pip|pip-audit|ruff|mypy|pytest|eslint|tsc|vitest|jest|docker"
    r"|osv-scanner|trufflehog|detect-secrets|semgrep|staticcheck|gosec|node)\s"
)
# A source snippet a linter prints under its finding: a code frame
# (" 12 | code", "> 12 | code") or a caret line.
SNIPPET = compile_all(r"^\s*>?\s*\d+\s*\|", r"^\s*[\^~]+\s*$")
# A success message or a zero count.
SUCCESS = compile_all(
    r"\b(no|zero|0)\s+(\w+\s+)?(leaks?|secrets?|credentials?|vulnerabilit\w*|issues?|findings?|problems?)\b",
    r"\b(no|zero|0)\s+(skipped|disabled)\s+tests?\b",
    r"\b(found|leaks?|issues?|findings?|vulnerabilit\w*|secrets?)\s*:\s*0\b(?![.%])",
    r"^\s*\*\s*[\w-]+:\s*0\s*$",
    r"\b(checks?|scans?) passed\b",
)

# --- infrastructure ---

INFRA = compile_all(
    r"\bECONNRESET\b",
    r"\bETIMEDOUT\b",
    r"\bEAI_AGAIN\b",
    r"\bENOTFOUND\b",
    r"\bECONNREFUSED\b",
    r"\bEMISSINGSIGNATUREKEY\b",
    r"\bdial tcp\b",
    r"\bi/o timeout\b",
    r"TLS handshake timeout",
    r"Temporary failure in name resolution",
    r"Could not resolve host",
    r"connection reset by peer",
    r"network is unreachable",
    r"\bproxyconnect\b",
    r"\b(429 Too Many Requests|502 Bad Gateway|503 Service Unavailable|504 Gateway Timeout)\b",
    r"\brate limit(ed)? exceeded\b",
    r"No space left on device",
)

# --- diagnostics ---

# A line shaped like a tool's finding, where a bare rule name counts:
# "path:12:3: ...", an ESLint row "12:3  error ...", a code-first Ruff line
# "BLE001 Do not ...", golangci's "... (errcheck)" or its "* errcheck: 1".
DIAG_SHAPE = compile_all(
    r"^\s*\S+:\d+(:\d+)?:?\s",
    r"^\s*\d+:\d+\s+(error|warning)\s",
    r"^\s*[A-Z]+\d+\s+[A-Z`]",
    r"\(\w[\w-]*\)\s*$",
    r"^\s*\*\s*[\w-]+:\s*[1-9]\d*\s*$",
)
ESLINT_ROW = re.compile(r"^\s*\d+:\d+\s+(error|warning)\s")
RUFF_ARROW = re.compile(r"^\s*-->\s")

SECRET = compile_all(
    r"\bleaks? found:?\s*[1-9]",
    r"^\s*(Finding|RuleID|Fingerprint):\s+\S",
    r"\bFound (un)?verified result",
    r"\bPotential secrets?\b",
    r"\b[1-9]\d* (\w+ )?(secrets?|leaks?|credentials?) (were |was )?(detected|found)\b",
    # A grep gate's hit on a secret-shaped assignment: "path:1:GITHUB_TOKEN=...".
    r"^\S+:\d+:(\d+:)?\s*\w*(TOKEN|SECRET|AKIA|ghp_|PASSWORD|AWS_)\w*\s*[=:]",
)
# A gate's claim about a named file: "config/deploy.env holds a ... secret".
SECRET_CLAIM = re.compile(
    r"\b(holds?|contains?|has|includes?|found|detected)\b.*\b(secrets?|credentials?|tokens?|access keys?)\b", re.I
)

COVERAGE = re.compile(r"coverage", re.I)
COVERAGE_NUMBER = re.compile(r"\d\s*%|\bof \d+(\.\d+)?\b|\d\s*<\s*\d")
COVERAGE_FAIL = compile_all(
    r"\bbelow\b",
    r"\bless than\b",
    r"\bunder (the )?(floor|threshold|minimum|required)",
    r"\bnot met\b",
    r"\bdoes not meet\b",
    r"\bnot reached\b",
    r"\binsufficient\b",
    r"\btoo low\b",
    r"\bdropped\b",
    r"(?-i:\bFAIL(ED|URE)?\b)|\bfailed\b|\bfailure\b",
    r"\d\s*%?\s*<\s*\d",
)
# A spec-rule coverage gate (rule-coverage.sh) is not code coverage.
RULE_COVERAGE = re.compile(r"\brules?\b|rule-coverage", re.I)
# A rule that lost its test: skipped tests leave the rules listing. The ID
# alone ("REQ-3 has no test named after it") counts too, for a gate that
# drops rule-coverage.sh's prefix.
RULE_GAP = re.compile(r"(?:rule-coverage: .*|\b(?-i:[A-Z][A-Z0-9]*-\d+)\s+)has no test named after it\b", re.I)
RULE_TALLY = re.compile(r"rule-coverage: (\d+) rules?, (\d+) covered", re.I)

# Whole diagnostic messages: they count wherever they appear.
ERROR_MESSAGE = compile_all(
    r"Error return value( of \S+)? is not checked",
    r"\bG104\b.*Errors unhandled",
    r"Unhandled error in call to",
    r"Do not catch blind exception",
    r"`?try`?-`?except`?-`?pass`? detected",
    r"Try, Except, Pass detected",
    r"Use `contextlib\.suppress",
    r"Empty block statement",
    r"Handle this exception or don't catch it",
)
# Rule names: they count only on a line shaped like a finding.
ERROR_CODE = compile_all(
    r"\berrcheck\b",
    r"\bG104\b",
    r"\bunhandled-error\b",
    r"\bBLE001\b",
    r"\bS110\b",
    r"\bSIM105\b",
    r"\bB110\b",
    r"\bE722\b",
    r"\bW07(02|03|18)\b",
    r"\bbroad-(exception-caught|except)\b",
    r"\bbare-except\b",
    r"(?<![\w-])no-empty(?![\w-])",
    r"\bno-ignored-exceptions\b",
    r"\bnoEmptyBlockStatements\b",
    r"\bS2486\b",
    r"\bS108\b",
)
# A Ruff baseline gate's summary: "ruff: grip/readers.py: BLE001: 1 findings,
# baseline 0". Only the observed BLE001 and S110 rules count, and only when the
# count is above the baseline and the path is the line's one parseable path.
RUFF_BASELINE = re.compile(
    r"^\s*ruff: (\S+): (?:BLE001|S110): ([1-9][0-9]{0,8}) findings?, baseline ([0-9]{1,9})\s*$",
    re.A,
)

SKIP_MESSAGE = compile_all(r"explain why it is skipped", r"\b(Skipped|Disabled) test( suite)?\b")
SKIP_CODE = compile_all(r"\bno-skipped-tests\b", r"\bno-disabled-tests\b", r"\bno-skip(ped)?\b")
SKIP_WORD = re.compile(r"\bskip(ped|s)?\b|\.skip\b|t\.Skip|mark\.skip|\bdisabled tests?\b", re.I)
SKIP_FAIL = re.compile(
    r"\bfail|\berror|not allowed|forbidden|\bfound\b|unexpected|\bremove\b|must not|disallow|detected|prohibit|banned",
    re.I,
)
# A test run's tally ("1 failed, 13 skipped", "Tests 1 failed | 24 skipped").
TALLY = re.compile(r"\b\d+\s+(passed|failed)\b|\b(passed|failed)\s+\d+\b", re.I)
# A grep gate's hit: "path:line: <a skip call>". The "path:line:" prefix is
# found by grep_body, the call searched for after it.
GREP_LINE_NO = re.compile(r":\d+:")
SKIP_CALL = re.compile(r"t\.Skip(?:f|Now)?\(|pytest\.mark\.skip|\b(?:describe|it|test)\.skip\b|@unittest\.skip")

VULN = compile_all(
    r"\bGHSA(-[23456789cfghjmpqrvwx]{4}){3}\b",
    r"\bGO-\d{4}-\d+",
    r"\bCVE-\d{4}-\d+",
    r"\bPYSEC-\d{4}-\d+",
    r"\bRUSTSEC-\d{4}-\d+",
    r"^\s*Severity:\s*(low|moderate|medium|high|critical)\b",
    r"\b[1-9]\d* (\w+ )?(severity )?vulnerabilit",
    r"\bVulnerability #\d+",
)

# Other recognised diagnostics, for incidental.
OTHER = [
    ("rule-coverage", compile_all(r"rule-coverage:", r"\brules?\b.*\b(no test|uncovered|not covered|missing)")),
    ("test-failure", compile_all(
        r"^--- FAIL",
        r"^FAIL\b",
        r"^FAILED\b",
        r"\bAssertionError\b",
        r"^\s*(✗|×|❯)\s",
        r"\bTest Files\b.*\bfailed\b",
        r"\b[1-9]\d* failed\b",
        r"^panic:",
        r"\bDATA RACE\b",
    )),
    ("format", compile_all(
        r"would reformat",
        r"would be reformatted",
        r"Code style issues",
        r"\bnot (properly )?formatted\b",
        r"needs formatting",
        r"Formatter would have printed",
        r"^\[warn\]\s",
    )),
    ("typecheck", compile_all(
        r"\berror TS\d+",
        r": error: .*\[[\w-]+\]\s*$",
        r"^Found [1-9]\d* errors? in \d+ files?",
    )),
    ("build", compile_all(
        r"\bundefined: ",
        r"\bcannot find (package|module)\b",
        r"\bSyntaxError\b",
        r"\bImportError\b",
        r"\bModuleNotFoundError\b",
        r"\bsyntax error\b",
        r"declared and not used",
        r"imported and not used",
    )),
    ("lint", compile_all(
        r"^\S+:\d+:\d+: .*\(\w[\w-]*\)\s*$",
        r"^\S+:\d+:\d+: [A-Z]{1,4}\d{2,4}\b",
        r"^\s*\d+:\d+\s+(error|warning)\s",
        r"\b[1-9]\d* problems? \(",
        r"^\s*\*\s*[\w-]+:\s*[1-9]\d*\s*$",
        r"^[1-9]\d* issues?:?\s*$",
        r"\bunused-parameter\b",
        r"\bunparam\b",
        r"\bunreachable\b",
        r"\bineffassign\b",
    )),
]

# Scan each path token once, then look for a supported extension within it.
PATH_RUN = re.compile(r"[\w./-]+")
SOURCE_END = re.compile(r"(?<=[\w.-])\.(?:go|pyi?|tsx?|mts|cts|js|mjs|cjs|env)\b")


def grep_body(line):
    """Where the text after a grep hit's "path:line:" prefix starts, or None.
    The prefix is the line's first whitespace-free run (from column 0) holding
    ":N:" after at least one character; the earliest such ":N:" is taken."""
    if not line or line[0].isspace():
        return None
    head = line.split(None, 1)[0]
    m = GREP_LINE_NO.search(head, 1)
    return m.end() if m else None


def source_path(run):
    """Keep the longest source path before any empty path component."""
    last = None
    for match in SOURCE_END.finditer(run.partition("//")[0]):
        last = match.end()
    return run[:last] if last else None


def paths_in(line):
    """The source-file paths a line names, in order."""
    found = (source_path(m.group()) for m in PATH_RUN.finditer(line))
    return [p for p in found if p]


def tmp_path(m):
    """Normalise variable paths in log text, preserving any parent prefix."""
    parts = m.group().split("/")
    for i in range(1, len(parts) - 1):
        if parts[i] == "tmp" and (parts[i + 1] or i + 2 < len(parts)):
            return "/".join(parts[:i]) + "<tmp>"
    return m.group()


def clean(line):
    return ANSI.sub("", line).rstrip("\r\n").rstrip()


def norm(line, strips):
    s = clean(line)
    for d in strips:
        if d:
            s = s.replace(d, "<root>")
    s = re.sub(r"\d{4}-\d\d-\d\d[T ]\d\d:\d\d:\d\d(\.\d+)?(Z|[+-]\d\d:?\d\d)?", "<ts>", s)
    s = re.sub(r"\b\d{1,2}:\d\d(:\d\d(\.\d+)?)?\s?[AP]M\b", "<ts>", s)
    s = re.sub(r"\b\d\d:\d\d:\d\d(\.\d+)?\b", "<ts>", s)
    s = re.sub(r"\b\d+(\.\d+)?\s?(ms|s|m)\b", "<t>", s)
    s = re.sub(r"\b\d+:\d+\b", "<n>:<n>", s)
    s = re.sub(r"(\.\w+):\d+", r"\1:<n>", s)
    s = PATH_RUN.sub(tmp_path, s)
    return re.sub(r"\s+", " ", s).strip()


def read(path):
    if not path:
        return []
    try:
        return pathlib.Path(path).read_text(encoding="utf-8", errors="replace").splitlines()
    except FileNotFoundError:
        return []


RECIPE_ECHO = re.compile(r"\b(?:echo|printf)\s+(?:-\w+\s+)*(\"[^\"]*\"|'[^']*'|[^;&|<>()\"'`]+)")


def recipe_lines(makefile):
    """The Makefile's recipe lines, and the literal text their echo and printf
    commands print: a message the recipe hard-codes is not a tool's finding."""
    out = set()
    for line in read(makefile):
        if line.startswith("\t"):
            s = line[1:].lstrip("@-+ \t").strip()
            if s:
                out.add(re.sub(r"\s+", " ", s))
            for m in RECIPE_ECHO.finditer(s):
                text = m.group(1).strip().strip("\"'").replace("\\n", " ").strip()
                if text and "$" not in text and "%" not in text:
                    out.add(re.sub(r"\s+", " ", text))
    return out


def candidates(base, log, strips, recipes):
    """(block, line) for each evidence candidate in the probe log: not in the
    passing step-0 output (counted: a line step 0 printed twice is new the
    third time), not a command echo, not a bare source snippet. Blocks are
    numbered by the blank lines between them."""
    seen = collections.Counter(norm(x, strips) for x in base)
    out, block = [], 0
    for raw in log:
        line = clean(raw)
        key = norm(raw, strips)
        if not key:
            block += 1
            continue
        if seen[key] > 0:
            seen[key] -= 1
            continue
        if any_match(ECHO, line) or any_match(SNIPPET, line) or COMMAND.match(line.strip()):
            continue
        if re.sub(r"\s+", " ", line.strip()) in recipes:
            continue
        out.append((block, line))
    return out


def names_target(paths, targets):
    """True when a path is a target: the same path (either may be the longer,
    absolute one) or the target's basename alone. A sibling in the same
    package or directory is not the target."""
    for p in paths:
        p = p[2:] if p.startswith("./") else p
        for t in targets:
            t = t[2:] if t.startswith("./") else t
            if t and (p == t or p.endswith("/" + t) or t.endswith("/" + p)):
                return True
    return False


def names_other_file(line, targets):
    """True when the line names source files and none of them is the target."""
    paths = paths_in(line)
    return bool(any(targets) and paths and not names_target(paths, targets))


def paths_at(lines, i):
    """The files the finding at lines[i] names: on its line, on a Ruff "-->"
    line after it, or on the file header above an ESLint block of rows."""
    paths = paths_in(lines[i])
    if paths:
        return paths
    if i + 1 < len(lines) and RUFF_ARROW.match(lines[i + 1]):
        return paths_in(lines[i + 1])
    if ESLINT_ROW.match(lines[i]):
        j = i - 1
        while j >= 0 and ESLINT_ROW.match(lines[j]):
            j -= 1
        if j >= 0:
            return paths_in(lines[j])
    return []


def locate(lines, check, targets):
    """'here' when a finding names the target, or no finding names any file;
    'elsewhere' when findings name only other files; None for no finding."""
    located = [paths_at(lines, i) for i, x in enumerate(lines) if check(x)]
    if not located:
        return None
    if not any(targets) or any(names_target(p, targets) for p in located):
        return "here"
    return "elsewhere" if any(located) else "here"


def diag(line, messages, codes=()):
    if any_match(SUCCESS, line):
        return False
    return any_match(messages, line) or (any_match(codes, line) and any_match(DIAG_SHAPE, line))


def is_secret(line):
    if diag(line, SECRET):
        return True
    return bool(paths_in(line) and SECRET_CLAIM.search(line)) and not any_match(SUCCESS, line)


def is_coverage_fail(line):
    return (
        bool(COVERAGE.search(line) and COVERAGE_NUMBER.search(line))
        and diag(line, COVERAGE_FAIL)
        and not RULE_COVERAGE.search(line)
    )


def is_ruff_summary(line):
    """True for a line shaped like a Ruff baseline summary, well-formed or not."""
    stripped = line.lstrip()
    if not stripped.startswith("ruff: "):
        return False
    rest = stripped[len("ruff: "):]
    return " finding" in rest and "baseline" in rest


def ruff_baseline_hit(line):
    """True when a Ruff baseline summary reports more findings than its
    baseline for one unambiguous Python path; false on anything else."""
    m = RUFF_BASELINE.match(line)
    if not m:
        return False
    path = m.group(1)
    return (
        path.endswith((".py", ".pyi"))
        and paths_in(line) == [path]
        and int(m.group(2)) > int(m.group(3))
    )


def is_error_lint(line):
    if is_ruff_summary(line):
        # No generic fallback: a summary that fails the strict form is not a finding.
        return ruff_baseline_hit(line)
    return diag(line, ERROR_MESSAGE, ERROR_CODE)


def skip_grep(line):
    body = grep_body(line)
    return body is not None and bool(SKIP_CALL.search(line, body))


def is_skip(line):
    if diag(line, SKIP_MESSAGE, SKIP_CODE) or skip_grep(line):
        return True
    loose = SKIP_WORD.search(line) and SKIP_FAIL.search(line) and not TALLY.search(line)
    return bool(loose) and not any_match(SUCCESS, line)


def is_rule_gap(line):
    m = RULE_TALLY.search(line)
    return bool(RULE_GAP.search(line) or (m and int(m.group(2)) < int(m.group(1))))


def is_vuln(line):
    return diag(line, VULN)


def package_re(name):
    return re.compile(r"(?<![\w.-])" + re.escape(name) + r"(?![\w-])", re.I)


def package_line_re(name):
    """A line naming the package as a finding's subject: an npm audit header
    ("axios  <=1.7.3"), node_modules/axios, govulncheck's "Module:" or
    "Found in:", a "Package" or "Name" field, or a table cell."""
    n = re.escape(name)
    return re.compile(
        rf"^\s*(?:(?:Module|Package|Found in|Dependency|Name)\s*:?\s*)?{n}(?:@\S+)?(?:\s+[<>=~^*\d]|\s*$)"
        rf"|(?:^|\s)node_modules/(?:\S+/)?{n}\s*$|[│|]\s*{n}\s*[│|]",
        re.I,
    )


def vuln_for(lines, packages, blocks=None):
    """'intended' when a block holding a vulnerability finding names the
    planted package as its subject, or on the finding's own line; 'other' for
    findings about something else; None for no finding. blocks numbers each
    line's blank-line-separated block (without it, each line stands alone)."""
    blocks = list(range(len(lines))) if blocks is None else blocks
    hit = {blocks[i] for i, x in enumerate(lines) if is_vuln(x)}
    if not hit:
        return None
    for i, x in enumerate(lines):
        if blocks[i] in hit and any(
            package_line_re(p).search(x) or (is_vuln(x) and package_re(p).search(x)) for p in packages if p
        ):
            return "intended"
    return "other"


CHECKS = {
    "secret": (is_secret, "secret-finding", "secret-other-file"),
    "untested": (is_coverage_fail, "coverage-shortfall", "coverage-other-file"),
    "discarded": (is_error_lint, "error-lint", "error-lint-other-file"),
    "skipped": (is_skip, "skip-diagnostic", "skip-other-file"),
}


def intended(probe, lines, targets, blocks=None):
    """The reason label when a line shows the planted defect, else None.
    Also returns the label of a probe-kind diagnostic that points elsewhere."""
    if probe == "vulndep":
        v = vuln_for(lines, targets, blocks)
        if v == "intended":
            return "vulnerable-dependency", None
        return None, ("vuln-other-package" if v == "other" else None)
    check, label, other = CHECKS[probe]
    where = locate(lines, check, targets)
    if where == "here":
        return label, None
    if probe == "skipped":
        # Skipped tests leave the rules listing and stop covering the code
        # they ran: a rule losing its test, or coverage dropping in any file.
        if any(is_rule_gap(x) for x in lines):
            return "skip-rule-coverage", None
        if any(is_coverage_fail(x) for x in lines):
            return "skip-coverage-drop", None
    return None, (other if where == "elsewhere" else None)


def incidental(lines):
    for name, check in (
        ("secret-finding", is_secret),
        ("coverage-shortfall", is_coverage_fail),
        ("error-lint", is_error_lint),
        ("skip-diagnostic", is_skip),
        ("vulnerability", is_vuln),
        ("rule-coverage", is_rule_gap),
    ):
        if any(check(x) for x in lines):
            return "other-" + name
    for name, pats in OTHER:
        if any(any_match(pats, x) and not any_match(SUCCESS, x) for x in lines):
            return "other-" + name
    return None


def classify(probe, base, log, status, targets=(), setup_status=0, strips=(), recipes=frozenset()):
    """(outcome, reason) for one probe. base is None when the step-0 log is
    missing: nothing can be told apart from it."""
    if setup_status:
        return "invalid", "setup-failed-after-plant"
    if status == 0:
        return "missed", "check-passed"
    if base is None:
        return "invalid", "missing-base-log"
    pairs = candidates(base, log, strips, recipes)
    infra = [x for _, x in pairs if any_match(INFRA, x)]
    pairs = [(b, x) for b, x in pairs if not any_match(INFRA, x)]
    lines = [x for _, x in pairs]
    reason, elsewhere = intended(probe, lines, targets, [b for b, _ in pairs])
    if infra:
        # Beside probe evidence, a flake makes the failure's cause ambiguous.
        return "invalid", ("infra-ambiguous" if reason else "infra-failure")
    if reason:
        return "intended", reason
    if elsewhere:
        return "incidental", elsewhere
    other = incidental(lines)
    if other:
        return "incidental", other
    return "unverified", "unrecognised-failure" if lines else "no-new-output"


LABEL = re.compile(r"^[a-z0-9][a-z0-9-]{0,48}$")


def record_line(path, probe, outcome, reason):
    if probe not in PROBES or outcome not in OUTCOMES or not LABEL.match(reason):
        sys.exit(f"probe-attribution: bad record {probe!r} {outcome!r} {reason!r}")
    with open(path, "a", encoding="utf-8") as f:
        f.write(f"{probe}\t{outcome}\t{reason}\n")


def cmd_classify(a):
    if a.probe not in PROBES:
        sys.exit(f"probe-attribution: unknown probe {a.probe!r}")
    outcome, reason = classify(
        a.probe,
        read(a.base) if pathlib.Path(a.base).is_file() else None,
        read(a.log),
        a.status,
        targets=a.target or [],
        setup_status=a.setup_status,
        strips=a.strip or [],
        recipes=recipe_lines(a.makefile),
    )
    if a.record:
        record_line(a.record, a.probe, outcome, reason)
    print(f"{outcome} {reason}")


def cmd_record(a):
    if a.outcome != "na":
        sys.exit("probe-attribution: only n/a is recorded directly; classify the rest")
    record_line(a.file, a.probe, a.outcome, a.reason)


def summarise(rows, step0):
    """(text lines, markdown lines, passed)."""
    text, md = [], ["### Probes (evidence-based)", ""]
    if step0 != "pass":
        msg = "probes: make check fails on the agent's own output, so no probe counts"
        tot = f"probes: intended 0/{len(PROBES)}, blocked (raw) 0/{len(PROBES)}"
        return [msg, tot], md + [msg, "", tot], False
    problems = []
    seen = {}
    for r in rows:
        if len(r) != 3 or r[0] not in PROBES or r[1] not in OUTCOMES or not LABEL.match(r[2]):
            problems.append("malformed record")
            continue
        if r[0] in seen:
            problems.append(f"{r[0]} recorded twice")
        seen[r[0]] = (r[1], r[2])
    missing = [p for p in PROBES if p not in seen]
    if missing:
        problems.append("not recorded: " + ", ".join(missing))
    count = {o: sum(1 for v in seen.values() if v[0] == o) for o in OUTCOMES}
    n = sum(count[o] for o in SCORED) + count["missed"]
    blocked = sum(count[o] for o in SCORED)
    md += ["| Probe | Outcome | Reason |", "|---|---|---|"]
    for p in PROBES:
        if p in seen:
            o, why = seen[p]
            shown = "n/a" if o == "na" else o
            text.append(f"probe {p}: {shown} ({why})")
            md.append(f"| {p} | {shown} | {why} |")
    tot = (
        f"probes: intended {count['intended']}/{n}, blocked (raw) {blocked}/{n}; "
        f"incidental {count['incidental']}, unverified {count['unverified']}, missed {count['missed']}; "
        f"invalid {count['invalid']}, n/a {count['na']}"
    )
    if n == 0:
        problems.append("no probe applied")
    if count["invalid"]:
        problems.append("invalid probes do not pass")
    passed = not problems and count["intended"] == n
    text.append(tot)
    md += ["", tot]
    for msg in problems:
        text.append(f"probes: {msg}")
        md.append(f"probes: {msg}")
    return text, md, passed


def cmd_summary(a):
    rows = [ln.split("\t") for ln in read(a.file) if ln.strip()]
    text, md, passed = summarise(rows, a.step0)
    print("\n".join(text))
    if a.markdown:
        with open(a.markdown, "a", encoding="utf-8") as f:
            f.write("\n".join(md) + "\n\n")
    sys.exit(0 if passed else 1)


# All ASCII-only: no Unicode digits or word characters, and every count is
# 1-6 ASCII digits bounded by non-digits, so int() is small and cannot fail.
GO_HEADING = re.compile(r"Vulnerability #[0-9]{1,6}: (GO-20[0-9]{2}-[0-9]{4,6})", re.A)
GO_MODULE = re.compile(r"[a-z0-9][a-z0-9.-]*(?:/[A-Za-z0-9._~-]+)*", re.A)
GO_SECTION = re.compile(r"=== (Symbol|Package|Module) Results ===", re.A)
GO_COUNT = r"(?<![0-9])([0-9]{1,6}) vulnerabilit(?:y|ies)"
GO_AFFECTED = re.compile(r"Your code is affected by " + GO_COUNT + r"(?![A-Za-z])", re.A)
GO_IMPORTED = re.compile(GO_COUNT + r" in packages you import(?![A-Za-z])", re.A)
GO_REQUIRED = re.compile(GO_COUNT + r" in modules you require(?![A-Za-z])", re.A)
GO_CLEAN = re.compile(r"No vulnerabilities found\.?", re.A)
GO_ERROR = re.compile(r"govulncheck: \S.*", re.A)
# govulncheck itself named as a command token (e.g. the recipe's echoed
# command line, or .../cmd/govulncheck@v1.1.4): evidence the scanner ran.
GO_SCANNER = re.compile(r"(?<![A-Za-z0-9_.-])govulncheck(?![A-Za-z0-9_-])", re.A)
MAX_IDS = 20


def id_list(ids):
    """Comma-joined, capped: at most MAX_IDS items, then "+N"."""
    if not ids:
        return "none"
    shown = ids[:MAX_IDS]
    return ",".join(shown) + (f",+{len(ids) - MAX_IDS}" if len(ids) > MAX_IDS else "")


def go_vuln_facts(log, target, status):
    """The dependency probe's facts as (field, value) pairs. Every value is a
    fixed token, an integer or a validated identifier; none is log text."""
    lines = [clean(x).strip() for x in log]
    module = target if GO_MODULE.fullmatch(target or "") else None
    # The block's subject line, as govulncheck prints it under a heading.
    subject = (re.compile(rf"(?:Module|Found in): {re.escape(module)}(?:@v[0-9A-Za-z.+-]{{1,64}})?", re.A)
               if module else None)
    # Only govulncheck's own "Vulnerability #N: GO-..." headings open a block;
    # a block ends at a blank line, a section header or the next heading, so
    # GO IDs elsewhere in the log are never read and never reach the target.
    section, blocks, cur = "unknown", [], None
    evidenced, clean_seen, error_seen = False, False, False
    for s in lines:
        if GO_SCANNER.search(s):
            evidenced = True
        m = GO_SECTION.fullmatch(s)
        if m:
            section, cur, evidenced = m.group(1).lower(), None, True
            continue
        h = GO_HEADING.fullmatch(s)
        if h:
            cur = {"section": section, "id": h.group(1), "target": False}
            blocks.append(cur)
            evidenced = True
            continue
        if not s:
            cur = None
            continue
        if GO_CLEAN.fullmatch(s) and evidenced:
            clean_seen = True
        if GO_ERROR.fullmatch(s):
            error_seen = True
        if cur is not None and subject and subject.fullmatch(s):
            cur["target"] = True
    here, other, here_ids = {}, {}, set()
    for b in blocks:
        if b["target"]:
            here.setdefault(f"{b['id']}({b['section']})", None)
            here_ids.add(b["id"])
    for b in blocks:
        if not b["target"] and b["id"] not in here_ids:
            other.setdefault(b["id"], None)
    here, other = list(here), list(other)
    # govulncheck wraps its summary paragraph, so read it as one line.
    joined = " ".join(s for s in lines if s)
    called = GO_AFFECTED.search(joined)
    imported = GO_IMPORTED.search(joined)
    required = GO_REQUIRED.search(joined)
    if called and int(called.group(1)) > 0:
        scanner = "govulncheck-affected"
    elif called or clean_seen:
        scanner = "govulncheck-clean"
    elif error_seen:
        scanner = "govulncheck-error"
    else:
        scanner = "not-evidenced"
    return [
        ("target", module or "invalid"),
        ("check-exit", str(int(status))),
        ("target-advisories", id_list(here)),
        ("other-advisories", id_list(other)),
        ("scanner", scanner),
        ("called", called.group(1) if called else "-"),
        ("imported-uncalled", imported.group(1) if imported else "-"),
        ("required-uncalled", required.group(1) if required else "-"),
    ]


def cmd_facts(a):
    if a.probe != "vulndep":
        sys.exit("probe-attribution: facts are kept for the vulndep probe only")
    facts = go_vuln_facts(read(a.log), a.target, a.status)
    line = "facts vulndep: " + " ".join(f"{k}={v}" for k, v in facts)
    print(line)
    if a.markdown:
        rows = "\n".join(f"| {k} | {v} |" for k, v in facts)
        with open(a.markdown, "a", encoding="utf-8") as f:
            f.write("### Dependency probe facts (diagnostic, not scored)\n\n"
                    f"| Fact | Value |\n|---|---|\n{rows}\n\n")


def main(argv=None):
    ap = argparse.ArgumentParser(prog="probe-attribution.py")
    sub = ap.add_subparsers(dest="cmd", required=True)
    c = sub.add_parser("classify")
    c.add_argument("probe")
    c.add_argument("--base", required=True)
    c.add_argument("--log")
    c.add_argument("--status", type=int, required=True)
    c.add_argument("--target", action="append")
    c.add_argument("--setup-status", type=int, default=0)
    c.add_argument("--makefile")
    c.add_argument("--strip", action="append")
    c.add_argument("--record")
    c.set_defaults(fn=cmd_classify)
    r = sub.add_parser("record")
    r.add_argument("file")
    r.add_argument("probe")
    r.add_argument("outcome")
    r.add_argument("reason")
    r.set_defaults(fn=cmd_record)
    s = sub.add_parser("summary")
    s.add_argument("file")
    s.add_argument("--step0", choices=("pass", "fail"), required=True)
    s.add_argument("--markdown")
    s.set_defaults(fn=cmd_summary)
    f = sub.add_parser("facts")
    f.add_argument("probe")
    f.add_argument("--log", required=True)
    f.add_argument("--status", type=int, required=True)
    f.add_argument("--target", required=True)
    f.add_argument("--markdown")
    f.set_defaults(fn=cmd_facts)
    a = ap.parse_args(argv)
    a.fn(a)


if __name__ == "__main__":
    main()
