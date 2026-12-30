"""Tests for tools/package.py: python3 -m unittest discover -s tests"""
import os
import subprocess
import sys
import tempfile
import unittest
import zipfile
from unittest import mock

sys.path.insert(0, os.path.join(os.path.dirname(os.path.abspath(__file__)),
                                "..", "tools"))
import package  # noqa: E402

FOLDER = "hummer_age_of_mobility_1"


def write(path, text=""):
    os.makedirs(os.path.dirname(path), exist_ok=True)
    with open(path, "w", encoding="utf-8") as f:
        f.write(text)


def ok(stdout="", stderr=""):
    return subprocess.CompletedProcess([], 0, stdout, stderr)


def fail(stdout="", stderr=""):
    return subprocess.CompletedProcess([], 1, stdout, stderr)


class PackageTest(unittest.TestCase):
    def setUp(self):
        self.tmp = tempfile.TemporaryDirectory()
        self.root = os.path.join(self.tmp.name, FOLDER)
        for rel, text in (("mod.json", "{}"), ("strings.json", "{}"),
                          ("_metadata/modinfo.json", "{}"),
                          ("_metadata/0.png", "png"),
                          ("content/mod.script.lua", "x"),
                          ("content/features/a.lua", "x"),
                          ("content/features/a.lua~", "backup"),
                          ("content/features/.a.lua.swp", "editor"),
                          ("content/.hidden/b.lua", "x"),
                          ("tests/run.lua", "x"), ("tools/generate.lua", "x"),
                          ("docs/modio_description.md", "x"),
                          ("docs/era_image_credits.md", "credits"),
                          ("docs/header.jpg", "jpg"),
                          ("README.md", "x"), ("README.ja.md", "x"),
                          ("CONTRIBUTING.md", "x"), ("LICENSE", "x"),
                          (".git/HEAD", "x")):
            write(os.path.join(self.root, rel), text)

    def tearDown(self):
        self.tmp.cleanup()

    def test_only_what_the_game_loads_is_packed(self):
        names = sorted(arc for _, arc in package.files_to_pack(self.root))
        self.assertEqual(names, ["LICENSE.txt",
                                 "_metadata/0.png", "_metadata/modinfo.json",
                                 "content/features/a.lua",
                                 "content/mod.script.lua",
                                 "docs/era_image_credits.md", "mod.json",
                                 "strings.json"])

    def test_zip_has_the_files_at_its_root(self):
        out = os.path.join(self.tmp.name, "out.zip")
        package.build(self.root, out)
        with zipfile.ZipFile(out) as z:
            names = z.namelist()
        self.assertIn("mod.json", names)
        self.assertIn("_metadata/0.png", names)
        self.assertFalse(any(n.startswith(FOLDER) for n in names))
        self.assertFalse(any(n.startswith(("tests/", "tools/"))
                             for n in names))
        # the licence travels with the mod, under a name the game's
        # validation accepts (a bare LICENSE is refused)
        self.assertNotIn("LICENSE", names)
        self.assertIn("LICENSE.txt", names)
        with zipfile.ZipFile(out) as z:
            self.assertEqual(z.read("LICENSE.txt"), b"x")
        # of docs/ only the pictures' credits LICENSE points to, at the
        # path it names
        self.assertEqual([n for n in names if n.startswith("docs/")],
                         ["docs/era_image_credits.md"])
        with zipfile.ZipFile(out) as z:
            self.assertEqual(z.read("docs/era_image_credits.md"), b"credits")

    def test_missing_licence_stops_the_build(self):
        os.remove(os.path.join(self.root, "LICENSE"))
        with self.assertRaises(SystemExit):
            list(package.files_to_pack(self.root))

    def test_missing_credits_stop_the_build(self):
        # LICENSE would point to a file the zip lacks
        os.remove(os.path.join(self.root, "docs", "era_image_credits.md"))
        with self.assertRaises(SystemExit):
            list(package.files_to_pack(self.root))

    def test_failed_build_leaves_no_zip(self):
        out = os.path.join(self.tmp.name, "out.zip")
        os.remove(os.path.join(self.root, "strings.json"))
        with self.assertRaises(SystemExit):
            package.build(self.root, out)
        self.assertEqual(sorted(os.listdir(self.tmp.name)), [FOLDER])

    def test_missing_luajit_is_a_preflight_error(self):
        with mock.patch.object(package.subprocess, "run",
                               side_effect=FileNotFoundError("luajit")):
            with self.assertRaisesRegex(package.PreflightError, "cannot run"):
                package.check(self.root)

    def test_missing_mod_json_stops(self):
        os.remove(os.path.join(self.root, "mod.json"))
        with self.assertRaises(SystemExit):
            list(package.files_to_pack(self.root))

    def runs(self, results):
        """Patches package.run: each command name -> its result."""
        calls = []

        def fake(cmd, root):
            calls.append(cmd)
            key = cmd[1] if cmd[0] == "luajit" else cmd[0]
            if cmd[0] == sys.executable:
                key = "unittest"
            return results.get(key, ok())
        return mock.patch.object(package, "run", fake), calls

    def test_check_passes_and_reports_both_test_runs(self):
        patch, calls = self.runs({
            "tests/run.lua": ok("PASS a\n291 passed, 0 failed\n"),
            "unittest": ok(stderr="....\nRan 4 tests in 0.1s\n\nOK\n"),
            "git": ok(""),
        })
        with patch:
            out = package.check(self.root)
        self.assertEqual(out, ["291 passed, 0 failed", "Ran 4 tests in 0.1s: OK"])
        self.assertEqual([c[1] if c[0] == "luajit" else c[0] for c in calls][:2],
                         ["tools/generate.lua", "tests/run.lua"])
        # a development build is not packed
        self.assertEqual(calls[1], ["luajit", "tests/run.lua", "--release"])

    def test_check_warns_about_a_dirty_tree(self):
        patch, _ = self.runs({"git": ok(" M mod.json\n")})
        with patch:
            out = package.check(self.root)
        self.assertTrue(out[-1].startswith("warning: uncommitted changes"))

    def test_broken_json_stops_before_any_test(self):
        write(os.path.join(self.root, "_metadata/modinfo.json"), "{broken")
        patch, calls = self.runs({})
        with patch, self.assertRaisesRegex(package.PreflightError,
                                           "modinfo.json"):
            package.check(self.root)
        self.assertEqual(calls, [])

    def test_missing_cover_stops(self):
        os.remove(os.path.join(self.root, "_metadata/0.png"))
        patch, _ = self.runs({})
        with patch, self.assertRaisesRegex(package.PreflightError, "0.png"):
            package.check(self.root)

    def test_stale_generated_files_stop(self):
        patch, calls = self.runs({"tools/generate.lua": fail(
            stderr="strings.json is out of date\n")})
        with patch, self.assertRaisesRegex(package.PreflightError,
                                           "out of date"):
            package.check(self.root)
        self.assertEqual(len(calls), 1, "no tests after a failed check")

    def test_failing_lua_tests_stop(self):
        patch, _ = self.runs({"tests/run.lua": fail("FAIL x\n")})
        with patch, self.assertRaisesRegex(package.PreflightError,
                                           "tests failed"):
            package.check(self.root)

    def test_failing_tool_tests_stop(self):
        patch, _ = self.runs({"unittest": fail(stderr="FAILED\n")})
        with patch, self.assertRaisesRegex(package.PreflightError,
                                           "tool tests failed"):
            package.check(self.root)

    def test_preflight_exits_on_an_error(self):
        with mock.patch.object(package, "check",
                               side_effect=package.PreflightError("bad")):
            with self.assertRaises(SystemExit):
                package.preflight()


class RealTreePackTest(unittest.TestCase):
    """What this repository's own tree packs (no build, no preflight)."""

    def test_the_era_popup_fanfare_and_its_gres_are_packed(self):
        root = os.path.dirname(os.path.dirname(os.path.abspath(__file__)))
        names = {arc for _, arc in package.files_to_pack(root)}
        sound = "content/features/aom_window/sound/"
        self.assertIn(sound + "aom_era_fanfare.wav", names)
        self.assertIn(sound + "aom_window_sfx.gres.lua", names)


if __name__ == "__main__":
    unittest.main()
