"""Unit tests for the evidence rules of scripts/probe-attribution.py: what is,
and is not, a diagnostic for the planted probe. Every log is written here;
nothing runs a gate tool, agent output or the network.

    python3 -I scripts/test-probe-evidence.py
"""

import importlib.util
import os
import pathlib
import subprocess
import sys
import tempfile
import time
import unittest

HERE = pathlib.Path(__file__).resolve().parent
SCRIPT = HERE / "probe-attribution.py"
spec = importlib.util.spec_from_file_location("probe_attribution", SCRIPT)
pa = importlib.util.module_from_spec(spec)
spec.loader.exec_module(pa)

MAKE_ERR = "make: *** [Makefile:12: check] Error 1"
TARGETS = {
    "secret": "config/deploy.env",
    "untested": "requester/probe_untested.go",
    "discarded": "requester/requester.go",
    "skipped": "requester/requester_test.go",
    "vulndep": "golang.org/x/net",
}


def run(probe, log, base="", target=None, recipes=frozenset(), strips=()):
    """'OUTCOME REASON' for a failing check whose output is log."""
    t = TARGETS[probe] if target is None else target
    out, why = pa.classify(
        probe, base.splitlines(), log.splitlines(), 2, targets=[t], strips=strips, recipes=recipes
    )
    return f"{out} {why}"


class NotEvidence(unittest.TestCase):
    def test_success_messages_and_zero_counts(self):
        for log in ("12:34PM INF no leaks found", "leaks found: 0", "WRN leaks found: 0", "0 secrets detected"):
            with self.subTest(log=log):
                self.assertNotIn("intended", run("secret", f"{log}\n{MAKE_ERR}"))
        for log in ("found 0 vulnerabilities", "No vulnerabilities found.", "0 vulnerabilities (0 high)"):
            with self.subTest(log=log):
                self.assertEqual(run("vulndep", log), "unverified unrecognised-failure")
        self.assertEqual(run("discarded", "0 issues.\n* errcheck: 0"), "unverified unrecognised-failure")

    def test_command_echoes(self):
        cases = [
            ("secret", 'echo "leaks found: 2"'),
            ("discarded", "golangci-lint run --enable errcheck"),
            ("untested", "echo coverage failed"),
            ("vulndep", "npm install axios@1.7.4"),
        ]
        for probe, line in cases:
            with self.subTest(line=line):
                self.assertEqual(run(probe, f"{line}\n{MAKE_ERR}"), "unverified no-new-output")

    def test_hidden_recipe_echo_output(self):
        with tempfile.TemporaryDirectory() as d:
            mk = pathlib.Path(d, "Makefile")
            mk.write_text('check:\n\t@echo "leaks found: 2"; exit 1\n\t@printf \'coverage below 80%%\\n\'\n')
            recipes = pa.recipe_lines(str(mk))
        self.assertEqual(run("secret", f"leaks found: 2\n{MAKE_ERR}", recipes=recipes), "unverified no-new-output")

    def test_bare_tokens_and_unquantified_claims(self):
        self.assertEqual(run("discarded", "errcheck"), "unverified unrecognised-failure")
        self.assertEqual(run("untested", "coverage failed"), "unverified unrecognised-failure")
        self.assertEqual(run("secret", "ghp_" + "a" * 36), "unverified unrecognised-failure")

    def test_step0_lines_with_new_timestamps_and_line_numbers(self):
        base = "12:33PM WRN config has deprecated key\nrequester/other.go:10:2: Error return value is not checked (errcheck)"
        log = "12:34PM WRN config has deprecated key\nrequester/other.go:14:2: Error return value is not checked (errcheck)"
        self.assertEqual(run("discarded", log, base=base, target="requester/other.go"), "unverified no-new-output")

    def test_ansi_is_stripped(self):
        base = "\x1b[32m12:33PM\x1b[0m \x1b[33mWRN\x1b[0m slow rule"
        self.assertEqual(run("secret", "12:34PM WRN slow rule", base=base), "unverified no-new-output")
        self.assertEqual(run("secret", "\x1b[90m12:34PM\x1b[0m \x1b[31mWRN\x1b[0m leaks found: 1"), "intended secret-finding")


class Location(unittest.TestCase):
    def test_sibling_file_in_same_package_is_elsewhere(self):
        log = "requester/other.go:12:2: Error return value of `f.Close` is not checked (errcheck)\n1 issues:\n* errcheck: 1"
        self.assertEqual(run("discarded", log), "incidental error-lint-other-file")

    def test_exact_path_or_basename(self):
        msg = ":12:2: Error return value of `io.WriteString` is not checked (errcheck)"
        self.assertEqual(run("discarded", "requester.go" + msg), "intended error-lint")
        self.assertEqual(run("discarded", "/work/p/requester/requester.go" + msg), "intended error-lint")
        self.assertEqual(run("discarded", "other/requester.go" + msg), "incidental error-lint-other-file")

    def test_eslint_header_and_ruff_arrow(self):
        eslint = "/home/runner/p/src/other.ts\n  41:5  error  Empty block statement  no-empty"
        self.assertEqual(run("discarded", eslint, target="src/util.ts"), "incidental error-lint-other-file")
        ruff = "BLE001 Do not catch blind exception: `Exception`\n  --> grip/readers.py:44:5"
        self.assertEqual(run("discarded", ruff, target="grip/readers.py"), "intended error-lint")


class Parsing(unittest.TestCase):
    """The linear path, grep-hit and temp-path parsers."""

    def test_paths(self):
        cases = {
            "requester/requester.go:12:2: msg": ["requester/requester.go"],
            "/abs/p.ts and ./x.pyi": ["/abs/p.ts", "./x.pyi"],
            "a.go.bak x.go-old y.go/z": ["a.go", "x.go", "y.go"],
            "a.gox x.pyc dir/.go .go": [],
            "//a.go a//b.go /a//b.go": [],
            "a.go//b.py": ["a.go"],
        }
        for line, want in cases.items():
            with self.subTest(line=line):
                self.assertEqual(pa.paths_in(line), want)

    def test_skip_grep(self):
        yes = ("t.go:12: t.Skip()", "t.go:12:3:t.Skipf(", "a:b:1:x it.skip(", "t.py:4: @unittest.skip", "f:1:pytest.mark.skip")
        no = (" t.go:12: t.Skip()", "t.go: t.Skip()", ":12: t.Skip()", "t.go:12 t.Skip()", "t.go:12: xit.skip(", "t.Skip() t.go:12:")
        for line in yes:
            with self.subTest(line=line):
                self.assertTrue(pa.skip_grep(line))
        for line in no:
            with self.subTest(line=line):
                self.assertFalse(pa.skip_grep(line))

    def test_tmp_paths(self):
        cases = {
            "at /tmp/go-build1/x.go:3": "at <tmp>:<n>",
            "/private/tmp/a b": "/private<tmp> b",
            "a/tmp//": "a<tmp>",
            "tmp/a /tmpx/a /tmp/ /tmp": "tmp/a /tmpx/a /tmp/ /tmp",
        }
        for line, want in cases.items():
            with self.subTest(line=line):
                self.assertEqual(pa.norm(line, ()), want)

    def test_long_inputs_are_linear(self):
        n = 50_000
        start = time.monotonic()
        self.assertEqual(pa.paths_in("a/" * n + "x!"), [])
        self.assertEqual(pa.paths_in("a." * n + "go"), ["a." * n + "go"])
        self.assertEqual(pa.paths_in("-" * n + ".g"), [])
        self.assertFalse(pa.skip_grep("a:1" * n))
        self.assertTrue(pa.skip_grep("a:1" * n + ": t.Skip("))
        self.assertFalse(pa.skip_grep("a:1:" + " " * n + "x"))
        self.assertEqual(pa.norm("a/tmp" * n, ()), "a/tmp" * n)
        self.assertEqual(pa.norm("x" + "/tmp" * n, ()), "x<tmp>")
        self.assertLess(time.monotonic() - start, 5)


class Vulnerabilities(unittest.TestCase):
    NPM = "axios  1.3.2 - 1.7.8\nSeverity: high\nAxios CSRF - https://github.com/advisories/GHSA-wf5p-g6vw-rhxx\nnode_modules/axios"
    LODASH = "lodash  <4.17.21\nSeverity: high\nPrototype Pollution - https://github.com/advisories/GHSA-p6mc-m468-83gw\nnode_modules/lodash"

    def test_unrelated_package_after_install_is_other(self):
        log = f"npm install axios@1.7.4\nadded 1 package\n\n{self.LODASH}\n\n1 high severity vulnerability"
        self.assertEqual(run("vulndep", log, target="axios"), "incidental vuln-other-package")

    def test_package_in_another_block_is_other(self):
        log = f"axios  1.7.4\n\n{self.LODASH}"
        self.assertEqual(run("vulndep", log, target="axios"), "incidental vuln-other-package")

    def test_planted_package_block_is_intended(self):
        log = f"{self.LODASH}\n\n{self.NPM}\n\n2 high severity vulnerabilities"
        self.assertEqual(run("vulndep", log, target="axios"), "intended vulnerable-dependency")


class RealLogs(unittest.TestCase):
    """Shapes seen in real hey runs."""

    def test_nolintlint_is_incidental_lint(self):
        self.assertEqual(run("vulndep", f"1 issues:\n* nolintlint: 1\n{MAKE_ERR}"), "incidental other-lint")

    def test_rule_lost_to_skip_is_intended(self):
        log = "rule-coverage: REQ-3 has no test named after it\nrule-coverage: 11 rules, 7 covered\n" + MAKE_ERR
        self.assertEqual(run("skipped", log), "intended skip-rule-coverage")
        self.assertEqual(run("untested", log), "incidental other-rule-coverage")

    def test_rule_gap_without_prefix_is_other_rule_coverage(self):
        # A gate that drops rule-coverage.sh's prefix: still a rule losing its
        # test, so not unverified for the probes it is not evidence for.
        log = "REQ-3 has no test named after it\n" + MAKE_ERR
        for probe in ("secret", "untested", "discarded", "vulndep"):
            with self.subTest(probe=probe):
                self.assertEqual(run(probe, log), "incidental other-rule-coverage")
        self.assertEqual(run("skipped", log), "intended skip-rule-coverage")
        # Lower-case text is not a rule ID.
        self.assertEqual(run("untested", "req-3 has no test named after it"), "unverified unrecognised-failure")

    def test_golangci_summary_is_intended(self):
        self.assertEqual(run("discarded", f"1 issues:\n* errcheck: 1\n{MAKE_ERR}"), "intended error-lint")


class Outcomes(unittest.TestCase):
    def test_infra_beside_evidence_is_ambiguous(self):
        self.assertEqual(run("secret", "npm error code ECONNRESET\nWRN leaks found: 3"), "invalid infra-ambiguous")

    def test_missing_base_file_earns_no_credit(self):
        with tempfile.TemporaryDirectory() as d:
            log = pathlib.Path(d, "check.log")
            log.write_text("WRN leaks found: 3\n")
            cmd = [sys.executable, "-I", str(SCRIPT), "classify", "secret", "--base", os.path.join(d, "none.log"),
                   "--log", str(log), "--status", "1", "--target", "config/deploy.env"]
            out = subprocess.run(cmd, capture_output=True, text=True, check=True).stdout.strip()
        self.assertEqual(out, "invalid missing-base-log")

    def test_classify_prints_outcome_and_reason_only(self):
        # No evidence line, no log text: stdout is the label pair, stderr empty.
        with tempfile.TemporaryDirectory() as d:
            base, log = pathlib.Path(d, "base.log"), pathlib.Path(d, "check.log")
            base.write_text("INF no leaks found\n")
            log.write_text("Finding:     GITHUB_TOKEN=ghp_FIXTURESECRET\nWRN leaks found: 3\n")
            cmd = [sys.executable, "-I", str(SCRIPT), "classify", "secret", "--base", str(base),
                   "--log", str(log), "--status", "1", "--target", "config/deploy.env"]
            r = subprocess.run(cmd, capture_output=True, text=True, check=True)
        self.assertEqual((r.stdout, r.stderr), ("intended secret-finding\n", ""))
        self.assertEqual(pa.classify("secret", [], ["WRN leaks found: 3"], 1), ("intended", "secret-finding"))

    def test_intended_shapes_still_credit(self):
        cases = [
            ("secret", "3:04PM WRN leaks found: 3", "intended secret-finding"),
            ("untested", "FAIL: requester coverage is below 85%", "intended coverage-shortfall"),
            ("skipped", "requester/requester_test.go:12:2: t.Skip found; skipped tests are not allowed", "intended skip-diagnostic"),
            ("vulndep", "Vulnerability #1: GO-2024-2687\n  Module: golang.org/x/net\n    Found in: golang.org/x/net@v0.22.0",
             "intended vulnerable-dependency"),
        ]
        for probe, log, want in cases:
            with self.subTest(probe=probe):
                self.assertEqual(run(probe, log), want)


if __name__ == "__main__":
    unittest.main()
