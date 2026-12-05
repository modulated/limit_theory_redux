#!/usr/bin/env python3
"""Unit tests for lua_check.py's handling of checker output.

They feed recorded (and deliberately broken) luacheck / lua-language-server
results through the interpreters, so they run in well under a second and need
neither tool installed: python3 tools/ci/test_lua_check.py
"""

from __future__ import annotations

import json
import sys
import unittest
from pathlib import Path

sys.path.insert(0, str(Path(__file__).resolve().parent))

import lua_check as lc  # noqa: E402

ROOT_URI = lc.REPO_ROOT.resolve().as_uri()
DONE_CLEAN = "Diagnosis completed, no problems found\n"
DONE_FOUND = "Diagnosis complete, 3 problems found, see /tmp/check.json\n"


def diag(line: int, severity: int, code: str = "need-check-nil") -> dict:
    return {
        "code": code,
        "message": "Need check nil.",
        "range": {"start": {"line": line - 1, "character": 4}, "end": {"line": line - 1, "character": 9}},
        "severity": severity,
    }


REPORT = json.dumps({
    f"{ROOT_URI}/script/UI/Window.lua": [diag(12, 1), diag(30, 2, "inject-field"), diag(40, 3, "unused-local")],
    # Engine files are part of the workspace but outside the checked tree.
    f"{ROOT_URI}/engine/lib/phx/script/meta/Quat.lua": [diag(18, 1, "redundant-parameter")],
})


class LuaLSInterpretation(unittest.TestCase):
    def interpret(self, returncode=1, output=DONE_FOUND, report=REPORT, missing=(), targets=None, level="Warning"):
        return lc.interpret_luals(returncode, output, report, list(missing), targets, level)

    def test_reports_script_diagnostics_at_or_above_level(self):
        diags = self.interpret()
        self.assertEqual([(d.file, d.line, d.code) for d in diags], [
            ("script/UI/Window.lua", 12, "need-check-nil"),
            ("script/UI/Window.lua", 30, "inject-field"),
        ])
        self.assertEqual(diags[0].col, 5)
        self.assertEqual(diags[0].severity, "error")

    def test_checklevel_filters(self):
        self.assertEqual(len(self.interpret(level="Error")), 1)
        self.assertEqual(len(self.interpret(level="Information")), 3)

    def test_changed_mode_filters_to_targets(self):
        self.assertEqual(self.interpret(targets={"script/Main.lua"}), [])

    def test_clean_run(self):
        self.assertEqual(self.interpret(returncode=0, output=DONE_CLEAN, report="[]"), [])
        self.assertEqual(self.interpret(returncode=0, output=DONE_CLEAN, report="{}"), [])

    def test_crash_mid_run_is_a_failure_not_a_pass(self):
        output = "simulated crash\nstack traceback:\n\t[C]: in function 'error'\n" + DONE_CLEAN
        with self.assertRaises(lc.CheckError):
            self.interpret(returncode=0, output=output, report="[]")

    def test_lua_text_mentioning_tracebacks_is_not_a_crash(self):
        output = "    print('stack traceback: ' .. msg)\n" + DONE_FOUND
        self.assertEqual(len(self.interpret(output=output)), 2)

    def test_missing_worker_results(self):
        with self.assertRaises(lc.CheckError):
            self.interpret(missing=[3])

    def test_no_completion_report(self):
        with self.assertRaises(lc.CheckError):
            self.interpret(returncode=0, output="Initializing...\n", report="[]")

    def test_no_report_file(self):
        with self.assertRaises(lc.CheckError):
            self.interpret(report=None)

    def test_failure_exit_without_diagnostics(self):
        with self.assertRaises(lc.CheckError):
            self.interpret(returncode=1, output=DONE_CLEAN, report="[]")

    def test_unexpected_exit_code(self):
        with self.assertRaises(lc.CheckError):
            self.interpret(returncode=-9)


LUACHECK_OUT = """\
script/Main.lua:5:7: (W211) unused variable 'x'
./script/UI/Window.lua:9:1: (E011) expected expression near 'end'

Total: 1 warning / 1 error in 2 files
"""


class LuacheckInterpretation(unittest.TestCase):
    def test_parses_warnings_and_errors(self):
        diags = lc.interpret_luacheck(2, LUACHECK_OUT, "")
        self.assertEqual([(d.file, d.line, d.col, d.severity, d.code) for d in diags], [
            ("script/Main.lua", 5, 7, "warning", "W211"),
            ("script/UI/Window.lua", 9, 1, "error", "E011"),
        ])

    def test_clean(self):
        self.assertEqual(lc.interpret_luacheck(0, "Total: 0 warnings / 0 errors in 740 files\n", ""), [])

    def test_fatal_exit(self):
        with self.assertRaises(lc.CheckError):
            lc.interpret_luacheck(3, "", "Critical error: couldn't load config")

    def test_failure_exit_with_unparseable_output(self):
        with self.assertRaises(lc.CheckError):
            lc.interpret_luacheck(1, "something in a new format\n", "")

    def test_issues_with_success_exit(self):
        with self.assertRaises(lc.CheckError):
            lc.interpret_luacheck(0, LUACHECK_OUT, "")


class Helpers(unittest.TestCase):
    def test_uri_to_rel_path(self):
        self.assertEqual(lc.uri_to_rel_path(f"{ROOT_URI}/script/a%20b.lua"), "script/a b.lua")

    def test_annotation_properties_are_escaped(self):
        self.assertEqual(lc.escape_gh_property("luacheck (W211): a,b"), "luacheck (W211)%3A a%2Cb")

    def test_preload_limits_hold_for_this_tree(self):
        lc.check_preload_limits()


if __name__ == "__main__":
    unittest.main(verbosity=1)
