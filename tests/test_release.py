"""Tests for tools/release.py: python3 -m unittest discover -s tests

The flow tests run real git in a throwaway repository (and a bare one as
its remote); generate, the checks, the zip and gh are stand-ins, so nothing
leaves the temporary directory.
"""
import os
import shutil
import subprocess
import sys
import tempfile
import unittest
from unittest import mock

sys.path.insert(0, os.path.join(os.path.dirname(os.path.abspath(__file__)),
                                "..", "tools"))
import release  # noqa: E402

FOLDER = "hummer_age_of_mobility_1"

CHANGELOG = """# Changelog

Intro.

## [Unreleased]

### Added
- New thing.

### Fixed
- Old bug.

## [0.1.0] - 2026-01-01

### Added
- First.
"""

VERSION_LUA = '-- the version\nreturn "%s"\n'


def write(path, text):
    os.makedirs(os.path.dirname(path), exist_ok=True)
    with open(path, "w", encoding="utf-8") as f:
        f.write(text)


def read(path):
    with open(path, encoding="utf-8") as f:
        return f.read()


class VersionTest(unittest.TestCase):
    def test_bump_levels(self):
        self.assertEqual(release.bump("0.9.0", "patch"), "0.9.1")
        self.assertEqual(release.bump("0.9.3", "minor"), "0.10.0")
        self.assertEqual(release.bump("0.9.3", "major"), "1.0.0")
        self.assertEqual(release.bump("0.9.3", "1.2.3"), "1.2.3")

    def test_bump_refuses_a_part_above_99(self):
        with self.assertRaisesRegex(release.ReleaseError, "above 99"):
            release.bump("0.9.99", "patch")
        with self.assertRaisesRegex(release.ReleaseError, "above 99"):
            release.bump("0.99.0", "minor")

    def test_version_format(self):
        self.assertEqual(release.parse_version("10.99.0"), (10, 99, 0))
        for bad in ("1", "1.2", "1.2.3.4", "v1.2.3", "1.2.3-rc.1", "01.2.3",
                    "1.02.3", "1.100.0", "1000.0.0", "", None, "next"):
            with self.assertRaises(release.ReleaseError, msg=repr(bad)):
                release.parse_version(bad)
        with self.assertRaises(release.ReleaseError):
            release.bump("0.9.0", "pach")

    def test_version_file_rewritten_in_place(self):
        text = VERSION_LUA % "0.9.0"
        self.assertEqual(release.version_text(text, "0.9.1"),
                         VERSION_LUA % "0.9.1")


class ChangelogTest(unittest.TestCase):
    def test_section_bodies(self):
        self.assertEqual(release.section(CHANGELOG, "0.1.0"),
                         "### Added\n- First.")
        self.assertEqual(release.section(CHANGELOG, "Unreleased"),
                         "### Added\n- New thing.\n\n### Fixed\n- Old bug.")
        self.assertIsNone(release.section(CHANGELOG, "9.9.9"))

    def test_cut_moves_unreleased_into_the_version(self):
        out = release.cut_changelog(CHANGELOG, "0.2.0", "2026-11-18")
        self.assertIn("## [Unreleased]\n\n## [0.2.0] - 2026-11-18\n\n"
                      "### Added\n- New thing.", out)
        self.assertEqual(release.section(out, "Unreleased"), "")
        self.assertEqual(release.section(out, "0.2.0"),
                         "### Added\n- New thing.\n\n### Fixed\n- Old bug.")
        self.assertEqual(release.section(out, "0.1.0"), "### Added\n- First.")
        self.assertTrue(out.startswith("# Changelog\n\nIntro.\n\n"))

    def test_cut_refuses_an_empty_unreleased(self):
        once = release.cut_changelog(CHANGELOG, "0.2.0", "2026-11-18")
        with self.assertRaisesRegex(release.ReleaseError, "empty"):
            release.cut_changelog(once, "0.2.1", "2026-11-19")
        only_headings = CHANGELOG.replace("- New thing.\n", "").replace(
            "- Old bug.\n", "")
        with self.assertRaisesRegex(release.ReleaseError, "empty"):
            release.cut_changelog(only_headings, "0.2.0", "2026-11-18")

    def test_cut_refuses_a_missing_unreleased_or_a_repeated_version(self):
        with self.assertRaisesRegex(release.ReleaseError, "no ## \\[Unrel"):
            release.cut_changelog("# Changelog\n", "0.2.0", "2026-11-18")
        with self.assertRaisesRegex(release.ReleaseError, "already has"):
            release.cut_changelog(CHANGELOG, "0.1.0", "2026-11-18")

    def test_the_repository_changelog_has_entries_to_release(self):
        root = os.path.dirname(os.path.dirname(os.path.abspath(__file__)))
        text = read(os.path.join(root, "CHANGELOG.md"))
        self.assertTrue(release.has_entries(release.section(text,
                                                            "Unreleased"))
                        or release.section(text, release.read_version(root)))


class FlowTest(unittest.TestCase):
    """cut / github_only on a real throwaway git repository."""

    def setUp(self):
        self.tmp = tempfile.TemporaryDirectory()
        base = self.tmp.name
        gitconfig = os.path.join(base, "gitconfig")
        write(gitconfig, "")
        env = mock.patch.dict(os.environ, {
            "GIT_CONFIG_GLOBAL": gitconfig, "GIT_CONFIG_NOSYSTEM": "1",
            "GIT_AUTHOR_NAME": "Test", "GIT_AUTHOR_EMAIL": "test@example.com",
            "GIT_COMMITTER_NAME": "Test",
            "GIT_COMMITTER_EMAIL": "test@example.com"})
        env.start()
        self.addCleanup(env.stop)
        self.root = os.path.join(base, FOLDER)
        write(os.path.join(self.root, release.VERSION_FILE),
              VERSION_LUA % "0.9.0")
        write(os.path.join(self.root, release.CHANGELOG),
              CHANGELOG.replace("## [0.1.0] - 2026-01-01\n\n### Added\n"
                                "- First.\n", ""))
        for rel in release.GENERATED:
            write(os.path.join(self.root, rel), "gen\n")
        write(os.path.join(self.root, "mod.json"), '{"modId": "m_x"}\n')
        write(os.path.join(self.root, release.DEVELOPMENT_FILE),
              "-- true or false\nreturn false\n")
        self.git("init", "-q", "-b", "master")
        self.git("add", "-A")
        self.git("commit", "-q", "-m", "start")
        self.lines, self.cmds, self.built = [], [], []
        self.which = lambda name: "/usr/bin/gh"

    def tearDown(self):
        self.tmp.cleanup()

    def git(self, *args, root=None):
        return subprocess.run(["git"] + list(args), cwd=root or self.root,
                              check=True, capture_output=True,
                              text=True).stdout

    def generate(self, root):
        # what tools/generate.lua does with a new version: mod.json follows
        v = release.read_version(root)
        write(os.path.join(root, "mod.json"),
              '{"modId": "m_x", "revision": "%s"}\n' % v)

    def rel(self, checks=None):
        def run(cmd, root):
            self.cmds.append(cmd)
            if cmd[0] == "git":  # the push goes to the bare remote for real
                return subprocess.run(cmd, cwd=root, check=True,
                                      capture_output=True, text=True)
            return None

        def build(root, out):
            self.built.append(out)
        return release.Release(self.root, out=self.lines.append,
                               generate=self.generate,
                               checks=checks or (lambda root: ["tests OK"]),
                               build=build, run=run, which=self.which)

    def tags(self):
        return self.git("tag", "--list").split()

    def output(self):
        return "\n".join(self.lines)

    def test_first_release_without_a_remote_stops_after_the_tag(self):
        self.assertEqual(self.rel().cut("0.9.0", "2026-11-18"), "0.9.0")
        self.assertEqual(self.tags(), ["v0.9.0"])
        self.assertEqual(self.git("log", "-1", "--format=%s"),
                         "Release v0.9.0\n")
        self.assertEqual(self.git("status", "--porcelain"), "")
        cl = read(os.path.join(self.root, release.CHANGELOG))
        self.assertIn("## [0.9.0] - 2026-11-18", cl)
        self.assertEqual(read(os.path.join(self.root, "mod.json")),
                         '{"modId": "m_x", "revision": "0.9.0"}\n',
                         "generated and committed")
        # the tag is annotated and on the release commit
        self.assertEqual(self.git("cat-file", "-t", "v0.9.0"), "tag\n")
        self.assertEqual(self.git("rev-parse", "v0.9.0^{commit}"),
                         self.git("rev-parse", "HEAD"))
        self.assertEqual(self.cmds, [], "no push, no gh")
        self.assertEqual(len(self.built), 1)
        self.assertTrue(self.built[0].endswith(
            os.path.join("dist", "m_x-v0.9.0.zip")))
        out = self.output()
        self.assertIn("stopped before GitHub (no git remote 'origin')", out)
        self.assertIn("gh release create v0.9.0", out)
        self.assertIn("git push origin refs/tags/v0.9.0", out)

    def test_patch_after_a_release(self):
        self.rel().cut("0.9.0", "2026-11-18")
        path = os.path.join(self.root, release.CHANGELOG)
        write(path, read(path).replace(
            "## [Unreleased]\n", "## [Unreleased]\n\n### Fixed\n- A bug.\n"))
        self.git("commit", "-q", "-am", "fix")
        self.assertEqual(self.rel().cut("patch", "2026-11-20"), "0.9.1")
        self.assertEqual(sorted(self.tags()), ["v0.9.0", "v0.9.1"])
        self.assertEqual(release.read_version(self.root), "0.9.1")
        with self.assertRaisesRegex(release.ReleaseError, "empty"):
            self.rel().cut("patch", "2026-11-21")

    def test_refusals_change_nothing(self):
        head = self.git("rev-parse", "HEAD")
        write(os.path.join(self.root, "x.txt"), "dirty")
        with self.assertRaisesRegex(release.ReleaseError, "uncommitted"):
            self.rel().cut("patch")
        os.remove(os.path.join(self.root, "x.txt"))
        with self.assertRaisesRegex(release.ReleaseError, "below"):
            self.rel().cut("0.8.0")
        self.git("tag", "v1.0.0")
        with self.assertRaisesRegex(release.ReleaseError, "newest tag"):
            self.rel().cut("0.9.0")
        with self.assertRaisesRegex(release.ReleaseError, "already exists"):
            self.rel().cut("1.0.0")
        self.assertEqual(self.git("rev-parse", "HEAD"), head)
        self.assertEqual(self.tags(), ["v1.0.0"])

    def test_failed_checks_put_every_file_back(self):
        def failing(root):
            raise release.ReleaseError("tests failed")
        before = {rel: read(os.path.join(self.root, rel)) for rel in
                  [release.VERSION_FILE, release.CHANGELOG, "mod.json"]}
        with self.assertRaisesRegex(release.ReleaseError, "tests failed"):
            self.rel(checks=failing).cut("0.9.0", "2026-11-18")
        for rel, text in before.items():
            self.assertEqual(read(os.path.join(self.root, rel)), text, rel)
        self.assertEqual(self.git("status", "--porcelain"), "")
        self.assertEqual(self.tags(), [])
        self.assertEqual(self.git("log", "--format=%s"), "start\n")

    def test_only_on_the_release_branch_and_a_real_date(self):
        self.git("checkout", "-q", "-b", "feature")
        with self.assertRaisesRegex(release.ReleaseError,
                                    "on branch feature, not master"):
            self.rel().cut("0.9.0", "2026-11-18")
        self.assertEqual(self.rel().cut("0.9.0", "2026-11-18", dry_run=True,
                                        want_branch="feature"), "0.9.0")
        self.git("checkout", "-q", "--detach")
        with self.assertRaisesRegex(release.ReleaseError, "detached"):
            self.rel().cut("0.9.0", "2026-11-18")
        self.git("checkout", "-q", "master")
        for bad in ("2026-13-45", "18.11.2026", "2026-1-1"):
            with self.assertRaisesRegex(release.ReleaseError, "--date"):
                self.rel().cut("0.9.0", bad)
        self.assertEqual(self.tags(), [])

    def test_unreleased_found_at_a_line_start_only(self):
        text = ("# Changelog\n\nWrite under ## [Unreleased] as you go.\n\n"
                "## [Unreleased]\n\n- New.\n")
        out = release.cut_changelog(text, "1.0.0", "2026-11-18")
        self.assertIn("Write under ## [Unreleased] as you go.", out)
        self.assertEqual(release.section(out, "1.0.0"), "- New.")

    def test_dry_run_writes_nothing(self):
        head = self.git("rev-parse", "HEAD")
        self.assertEqual(self.rel().cut("minor", "2026-11-18", dry_run=True),
                         "0.10.0")
        self.assertEqual(self.git("rev-parse", "HEAD"), head)
        self.assertEqual(self.git("status", "--porcelain"), "")
        self.assertEqual(self.tags(), [])
        self.assertEqual(self.built, [])
        out = self.output()
        self.assertIn("dry run: nothing written", out)
        self.assertIn("notes:\n### Added\n- New thing.", out)

    def add_remote(self):
        bare = os.path.join(self.tmp.name, "remote.git")
        self.git("init", "-q", "--bare", bare, root=self.tmp.name)
        self.git("remote", "add", "origin", bare)
        return bare

    def test_with_a_remote_pushes_and_creates_the_release(self):
        bare = self.add_remote()
        self.rel().cut("0.9.0", "2026-11-18")
        self.assertEqual([c[:3] for c in self.cmds], [
            ["git", "push", "origin"], ["git", "push", "origin"],
            ["gh", "release", "create"]])
        gh = self.cmds[2]
        self.assertEqual(gh[3], "v0.9.0")
        self.assertTrue(gh[4].endswith("m_x-v0.9.0.zip"))
        self.assertIn("--verify-tag", gh)
        self.assertEqual(gh[gh.index("--notes") + 1],
                         "### Added\n- New thing.\n\n### Fixed\n- Old bug.")
        self.assertEqual(gh[gh.index("--title") + 1],
                         "Age of Mobility Rework v0.9.0")
        self.assertEqual(self.git("tag", "--list", root=bare).split(),
                         ["v0.9.0"])
        self.assertEqual(self.git("rev-parse", "master", root=bare),
                         self.git("rev-parse", "HEAD"))

    def test_local_only_and_missing_gh(self):
        self.add_remote()
        self.rel().cut("0.9.0", "2026-11-18", local_only=True)
        self.assertEqual(self.cmds, [])
        self.assertIn("stopped before GitHub (--local-only)", self.output())
        self.which = lambda name: None
        with self.assertRaisesRegex(release.ReleaseError, "gh is not"):
            self.rel().github_only()

    def test_github_only_for_the_tag_at_head(self):
        with self.assertRaisesRegex(release.ReleaseError, "no tag v0.9.0"):
            self.rel().github_only()
        self.rel().cut("0.9.0", "2026-11-18")
        # no remote yet: rebuilds the zip and lists what it did not do
        self.built.clear()
        self.rel().github_only()
        self.assertEqual(self.cmds, [])
        self.assertEqual(len(self.built), 1)
        self.assertIn("stopped before GitHub (no git remote 'origin')",
                      self.output())
        bare = self.add_remote()
        self.rel().github_only(dry_run=True)
        self.assertEqual(self.cmds, [])
        self.assertIn("would then run", self.output())
        # a detached checkout of the tag: only the tag goes up
        self.git("checkout", "-q", "--detach", "v0.9.0")
        self.rel().github_only()
        self.assertEqual([c[:2] + c[3:4] for c in self.cmds],
                         [["git", "push", "refs/tags/v0.9.0"],
                          ["gh", "release", "v0.9.0"]])
        self.assertEqual(self.git("tag", "--list", root=bare).split(),
                         ["v0.9.0"])
        self.git("checkout", "-q", "master")
        write(os.path.join(self.root, "y.txt"), "y")
        self.git("add", "y.txt")
        self.git("commit", "-q", "-m", "after")
        with self.assertRaisesRegex(release.ReleaseError, "HEAD is not at"):
            self.rel().github_only()

    def test_github_only_stops_on_a_development_build(self):
        self.add_remote()
        path = os.path.join(self.root, release.DEVELOPMENT_FILE)
        for text in ("-- return false\nreturn true\n", "return nil\n", None):
            if text is None:
                os.remove(path)
            else:
                write(path, text)
            self.git("commit", "-q", "-a", "-m", "development")
            self.git("tag", "-f", "-a", "v0.9.0", "-m", "x")
            for dry_run in (True, False):
                with self.assertRaisesRegex(release.ReleaseError,
                                            "development build"):
                    self.rel().github_only(dry_run=dry_run)
            self.assertEqual((self.built, self.cmds), ([], []))


REPO = os.path.dirname(os.path.dirname(os.path.abspath(__file__)))


def copy_head(repo, dest):
    """Writes repo's HEAD commit (not its working tree) into dest.

    The release tools run these tests in the middle of a cut, after the
    changelog and the version file are rewritten: a copy of the working
    tree would then have an empty Unreleased section and fail the cut it
    tries. What must hold is that the committed state can be cut.
    git archive honours export-ignore in .gitattributes: a path marked so
    would be missing from the copy."""
    os.makedirs(dest)
    # piped, so the pictures and music are never held in memory at once
    archive = subprocess.Popen(["git", "archive", "--format=tar", "HEAD"],
                               cwd=repo, stdout=subprocess.PIPE)
    try:
        subprocess.run(["tar", "-x", "-C", dest], stdin=archive.stdout,
                       check=True, capture_output=True)
    finally:
        archive.stdout.close()
        if archive.wait() != 0:
            raise subprocess.CalledProcessError(archive.returncode,
                                                "git archive HEAD")


@unittest.skipUnless(shutil.which("git"), "needs git")
class CopyHeadTest(unittest.TestCase):
    def test_copies_the_commit_not_a_changelog_rewritten_mid_release(self):
        # a cut rewrites CHANGELOG.md before it runs the tests; the copy
        # must still hold the committed Unreleased entries
        with tempfile.TemporaryDirectory() as base:
            repo = os.path.join(base, "repo")
            cl = "## [Unreleased]\n### Added\n- a thing\n"
            write(os.path.join(repo, "CHANGELOG.md"), cl)
            env = dict(os.environ, GIT_CONFIG_GLOBAL=os.devnull,
                       GIT_CONFIG_NOSYSTEM="1", GIT_AUTHOR_NAME="Test",
                       GIT_AUTHOR_EMAIL="test@example.com",
                       GIT_COMMITTER_NAME="Test",
                       GIT_COMMITTER_EMAIL="test@example.com")
            for cmd in (["init", "-q", "-b", "master"], ["add", "-A"],
                        ["commit", "-q", "-m", "c"]):
                subprocess.run(["git"] + cmd, cwd=repo, check=True,
                               capture_output=True, env=env)
            write(os.path.join(repo, "CHANGELOG.md"),
                  "## [Unreleased]\n\n## [0.9.0] - 2026-11-19\n")
            write(os.path.join(repo, "untracked.txt"), "x")
            dest = os.path.join(base, "copy")
            copy_head(repo, dest)
            self.assertEqual(read(os.path.join(dest, "CHANGELOG.md")), cl)
            self.assertEqual(sorted(os.listdir(dest)), ["CHANGELOG.md"])


def nothing_to_cut(changelog, version):
    """Why a tree whose CHANGELOG.md reads `changelog` and whose version
    file says `version` has no release to cut, or None when it has one.

    The working repository keeps no v* tags (its history is not published):
    a version is cut in the public repository and the cut's files are
    copied back. A tree past that copy has the version's section already,
    and a tree between it and the next change has an empty Unreleased.
    Neither is a broken tree, so a cut there is not tried. A missing
    Unreleased section is broken, so it gets None and the cut fails."""
    unreleased = release.section(changelog, "Unreleased")
    if unreleased is None:
        return None
    if release.section(changelog, version) is not None:
        return ("CHANGELOG.md has a [%s] section already: %s is cut, and "
                "this tree has the cut's files" % (version, version))
    if not release.has_entries(unreleased):
        return ("CHANGELOG.md's Unreleased section is empty: nothing to "
                "cut at %s" % version)
    return None


def cut_a_copy(case, repo, base, **kwargs):
    """Cuts the version in repo's version file on a fresh git repository
    holding repo's HEAD; kwargs go to release.Release. Skips the case when
    repo has that version's tag or nothing_to_cut gives a reason. Returns
    the copy's root."""
    root = os.path.join(base, "repo")
    copy_head(repo, root)
    gitconfig = os.path.join(base, "gitconfig")
    write(gitconfig, "")
    env = dict(os.environ, GIT_CONFIG_GLOBAL=gitconfig,
               GIT_CONFIG_NOSYSTEM="1", GIT_AUTHOR_NAME="Test",
               GIT_AUTHOR_EMAIL="test@example.com",
               GIT_COMMITTER_NAME="Test",
               GIT_COMMITTER_EMAIL="test@example.com")
    with mock.patch.dict(os.environ, env):
        for cmd in (["init", "-q", "-b", "master"], ["add", "-A"],
                    ["commit", "-q", "-m", "copy"]):
            subprocess.run(["git"] + cmd, cwd=root, check=True,
                           capture_output=True)
        version = release.read_version(root)
        if subprocess.run(["git", "tag", "--list", "v" + version],
                          cwd=repo, capture_output=True, text=True
                          ).stdout.strip():
            case.skipTest("v%s is released already" % version)
        reason = nothing_to_cut(read(os.path.join(root, release.CHANGELOG)),
                                version)
        if reason:
            case.skipTest(reason)
        lines = []
        rel = release.Release(root, out=lines.append, **kwargs)
        case.assertEqual(rel.cut(version, "2026-11-18"), version)
        case.assertEqual(subprocess.run(
            ["git", "tag", "--list"], cwd=root, capture_output=True,
            text=True).stdout.split(), ["v" + version])
    return root


class NothingToCutTest(unittest.TestCase):
    def test_a_cut_changelog_has_nothing_to_cut(self):
        once = release.cut_changelog(CHANGELOG, "0.2.0", "2026-11-18")
        self.assertIn("[0.2.0] section already", nothing_to_cut(once,
                                                                "0.2.0"))
        # entries written after the cut, the version not raised yet
        later = once.replace("## [Unreleased]\n",
                             "## [Unreleased]\n\n### Fixed\n- More.\n", 1)
        self.assertIn("already", nothing_to_cut(later, "0.2.0"))

    def test_an_empty_unreleased_has_nothing_to_cut(self):
        once = release.cut_changelog(CHANGELOG, "0.2.0", "2026-11-18")
        self.assertIn("empty", nothing_to_cut(once, "0.3.0"))
        only_headings = CHANGELOG.replace("- New thing.\n", "").replace(
            "- Old bug.\n", "")
        self.assertIn("empty", nothing_to_cut(only_headings, "0.2.0"))

    def test_entries_to_cut_or_a_broken_changelog_give_no_reason(self):
        self.assertIsNone(nothing_to_cut(CHANGELOG, "0.2.0"))
        # no Unreleased at all: the cut must fail, not be skipped
        self.assertIsNone(nothing_to_cut("# Changelog\n", "0.2.0"))
        self.assertIsNone(nothing_to_cut(
            "# Changelog\n\n## [0.2.0] - 2026-11-18\n- x\n", "0.2.0"))


@unittest.skipUnless(shutil.which("git"), "needs git")
class CutACopyTest(unittest.TestCase):
    """cut_a_copy on made-up trees: skipped only where there is nothing
    to cut, a real cut otherwise, and a failing check still fails."""

    def setUp(self):
        self.tmp = tempfile.TemporaryDirectory()
        self.addCleanup(self.tmp.cleanup)
        self.checked = []

    def tree(self, version, changelog):
        repo = os.path.join(self.tmp.name, "src")
        write(os.path.join(repo, release.VERSION_FILE), VERSION_LUA % version)
        write(os.path.join(repo, release.CHANGELOG), changelog)
        for rel in release.GENERATED:
            write(os.path.join(repo, rel), "gen\n")
        write(os.path.join(repo, "mod.json"), '{"modId": "m_x"}\n')
        env = dict(os.environ, GIT_CONFIG_GLOBAL=os.devnull,
                   GIT_CONFIG_NOSYSTEM="1", GIT_AUTHOR_NAME="Test",
                   GIT_AUTHOR_EMAIL="test@example.com",
                   GIT_COMMITTER_NAME="Test",
                   GIT_COMMITTER_EMAIL="test@example.com")
        for cmd in (["init", "-q", "-b", "master"], ["add", "-A"],
                    ["commit", "-q", "-m", "c"]):
            subprocess.run(["git"] + cmd, cwd=repo, check=True,
                           capture_output=True, env=env)
        return repo

    def cut(self, repo, checks=None):
        def ok(root):
            self.checked.append(root)
            return []
        return cut_a_copy(self, repo, os.path.join(self.tmp.name, "copy"),
                          generate=lambda r: None, checks=checks or ok,
                          build=lambda r, o: None, run=lambda c, r: None)

    def test_a_tree_past_the_cut_is_skipped_untouched(self):
        cut = release.cut_changelog(CHANGELOG, "0.2.0", "2026-11-18")
        repo = self.tree("0.2.0", cut)
        with self.assertRaisesRegex(unittest.SkipTest, r"\[0.2.0\] section"):
            self.cut(repo)
        self.assertEqual(self.checked, [], "no cut was tried")

    def test_a_tree_with_an_empty_unreleased_is_skipped_untouched(self):
        once = release.cut_changelog(CHANGELOG, "0.2.0", "2026-11-18")
        repo = self.tree("0.3.0", once)
        with self.assertRaisesRegex(unittest.SkipTest, "Unreleased section "
                                    "is empty"):
            self.cut(repo)
        self.assertEqual(self.checked, [], "no cut was tried")

    def test_a_tagged_version_is_skipped_untouched(self):
        repo = self.tree("0.2.0", CHANGELOG)
        subprocess.run(["git", "tag", "v0.2.0"], cwd=repo, check=True,
                       capture_output=True)
        with self.assertRaisesRegex(unittest.SkipTest, "released already"):
            self.cut(repo)
        self.assertEqual(self.checked, [], "no cut was tried")

    def test_a_tree_with_entries_is_cut(self):
        repo = self.tree("0.2.0", CHANGELOG)
        root = self.cut(repo)
        self.assertEqual(self.checked, [root])
        self.assertIn("## [Unreleased]\n\n## [0.2.0] - 2026-11-18",
                      read(os.path.join(root, release.CHANGELOG)))

    def test_a_failing_check_still_fails(self):
        def failing(root):
            raise release.ReleaseError("tests/run.lua: FAIL something")
        repo = self.tree("0.2.0", CHANGELOG)
        with self.assertRaisesRegex(release.ReleaseError, "FAIL something"):
            self.cut(repo, checks=failing)

    def test_a_tree_without_unreleased_still_fails(self):
        repo = self.tree("0.2.0", "# Changelog\n")
        with self.assertRaisesRegex(release.ReleaseError, "no ## \\[Unrel"):
            self.cut(repo)


@unittest.skipUnless(shutil.which("luajit") and shutil.which("git")
                     and os.path.exists(os.path.join(REPO, ".git")),
                     "needs luajit and a git checkout")
class RealTreeTest(unittest.TestCase):
    """A release cut on a copy of this repository with the real generate
    and the real Lua tests: what the tests check about the changelog and
    the version must still hold once a release section exists. A tree
    with nothing to cut (see nothing_to_cut) is skipped."""

    def test_cutting_the_current_version_passes_generate_and_lua_tests(self):
        def lua_tests(r):
            for cmd in (["luajit", "tools/generate.lua", "--check"],
                        ["luajit", "tests/run.lua"]):
                p = subprocess.run(cmd, cwd=r, capture_output=True,
                                   text=True)
                fails = [l for l in p.stdout.splitlines()
                         if l.startswith("FAIL")]
                if p.returncode != 0 or fails:
                    raise release.ReleaseError(
                        "%s: %s%s" % (cmd[1], "\n".join(fails), p.stderr))
            return []
        with tempfile.TemporaryDirectory() as base:
            cut_a_copy(self, REPO, base, checks=lua_tests,
                       build=lambda r, o: None, run=lambda c, r: None)


if __name__ == "__main__":
    unittest.main()
