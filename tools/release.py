#!/usr/bin/env python3
"""Cuts a release: version, changelog, commit, tag vX.Y.Z, GitHub release.

The version lives in content/core/version.lua (mod.json's revision is
derived from it by tools/generate.lua). A release:

1. checks that the working tree is committed, the new version is above the
   current one and every existing vX.Y.Z tag (the current one itself is
   allowed while it has no tag: the first release), and that CHANGELOG.md's
   Unreleased section has entries;
2. writes the version, turns Unreleased into "## [X.Y.Z] - <date>" (a new,
   empty Unreleased above it), runs tools/generate.lua, then the same
   checks as tools/package.py (generate --check, the Lua tests with the
   publish reference scan, the tool tests); on a failure every file it
   wrote is put back and nothing is committed;
3. commits those files ("Release vX.Y.Z") and makes the annotated tag;
4. builds dist/<modId>-vX.Y.Z.zip (tools/package.py's zip);
5. with a remote (origin by default): pushes the branch and the tag, then
   `gh release create vX.Y.Z` with the changelog section as the notes and
   the zip attached. Without a remote, or with --local-only, it stops after
   the zip and says what it did not do; `--github-only` later does step 5
   for the tag at HEAD (pushing the tag only). That one runs no tests, but
   stops on a development build (content/core/development.lua).

Cut on master only (--branch to change): a work branch's name would go to
the public remote. Run it in a checkout the game does not load: it
rewrites files and the game must not see them change while it runs.

The commit's author is git's own (user.name / user.email, or the
GIT_AUTHOR_* and GIT_COMMITTER_* variables); this tool sets none.
mod.io is updated separately, in game (tools/stage.py, docs/release.md).

Usage (from anywhere):
  python3 tools/release.py patch|minor|major|X.Y.Z [--date YYYY-MM-DD]
                           [--dry-run] [--local-only] [--remote NAME]
                           [--branch NAME]
  python3 tools/release.py --github-only [--dry-run] [--remote NAME]
"""
import argparse
import datetime
import json
import os
import re
import shutil
import subprocess
import sys

sys.path.insert(0, os.path.dirname(os.path.abspath(__file__)))
import package  # noqa: E402

ROOT = package.ROOT
VERSION_FILE = "content/core/version.lua"
DEVELOPMENT_FILE = "content/core/development.lua"
CHANGELOG = "CHANGELOG.md"
# what tools/generate.lua writes (its M.GENERATED)
GENERATED = ["mod.json", "strings.json", "content/core/build.lua",
             "content/mod.script.lua", "_metadata/modinfo.json"]
TITLE = "Age of Mobility Rework"
# same rule as tools/generate.lua's parseVersion: no leading zeros, no
# suffix, minor and patch below 100 (mod.json's revision is derived)
VERSION_RE = re.compile(r"^(0|[1-9]\d{0,2})\.(0|[1-9]\d?)\.(0|[1-9]\d?)$")
RETURN_RE = re.compile(r'^return "[^"\n]*"$', re.M)
HEADING_RE = re.compile(r"^## \[([^\]]+)\]", re.M)
UNRELEASED = "## [Unreleased]"


class ReleaseError(Exception):
    pass


def parse_version(text):
    m = VERSION_RE.match(text or "")
    if not m:
        raise ReleaseError("%r is not MAJOR.MINOR.PATCH (minor and patch "
                           "below 100, no leading zeros)" % (text,))
    return tuple(int(g) for g in m.groups())


def fmt(v):
    return "%d.%d.%d" % v


def bump(current, spec):
    """The version after current (a string) for spec: patch, minor, major
    or an explicit MAJOR.MINOR.PATCH (checked against current elsewhere)."""
    a, b, c = parse_version(current)
    if spec == "patch":
        return fmt((a, b, c + 1)) if c < 99 else _overflow(spec)
    if spec == "minor":
        return fmt((a, b + 1, 0)) if b < 99 else _overflow(spec)
    if spec == "major":
        return fmt((a + 1, 0, 0))
    return fmt(parse_version(spec))


def _overflow(spec):
    raise ReleaseError("%s would go above 99: raise the next part instead"
                       % spec)


def read_version(root):
    path = os.path.join(root, VERSION_FILE)
    try:
        with open(path, encoding="utf-8") as f:
            text = f.read()
    except OSError as e:
        raise ReleaseError("%s: %s" % (VERSION_FILE, e))
    found = RETURN_RE.findall(text)
    if len(found) != 1:
        raise ReleaseError('%s needs exactly one line return "X.Y.Z"'
                           % VERSION_FILE)
    v = found[0][len('return "'):-1]
    parse_version(v)
    return v


def version_text(text, version):
    return RETURN_RE.sub('return "%s"' % version, text, count=1)


def _sections(text):
    """[(name, start of heading, start of body)] of the "## [..]" headings."""
    return [(m.group(1), m.start(), m.end()) for m in HEADING_RE.finditer(text)]


def section(text, name):
    """The body of "## [name]" up to the next "## [" heading, stripped;
    None when there is no such section."""
    secs = _sections(text)
    for i, (n, _, body) in enumerate(secs):
        if n == name:
            end = secs[i + 1][1] if i + 1 < len(secs) else len(text)
            # drop the rest of the heading line (" - 2026-11-18")
            nl = text.find("\n", body)
            start = end if nl < 0 or nl > end else nl + 1
            return text[start:end].strip()
    return None


def has_entries(body):
    """Anything besides blank lines and "### Added" style headings."""
    return any(l.strip() and not l.lstrip().startswith("###")
               for l in (body or "").splitlines())


def cut_changelog(text, version, date):
    """Unreleased becomes "## [version] - date", with a new empty
    Unreleased above it."""
    body = section(text, "Unreleased")
    if body is None:
        raise ReleaseError("%s has no %s section" % (CHANGELOG, UNRELEASED))
    if not has_entries(body):
        raise ReleaseError("%s: the Unreleased section is empty; write what "
                           "changed first" % CHANGELOG)
    if section(text, version) is not None:
        raise ReleaseError("%s already has a [%s] section" % (CHANGELOG,
                                                              version))
    # at a line start, as section() reads it (not a mention in the intro)
    i = re.search(r"^" + re.escape(UNRELEASED) + r"[ \t]*$", text, re.M).start()
    head = text[:i]
    rest = text[i + len(UNRELEASED):]
    return head + UNRELEASED + "\n\n## [%s] - %s" % (version, date) + rest


def git(root, *args, check=True):
    try:
        r = subprocess.run(["git"] + list(args), cwd=root,
                           capture_output=True, text=True)
    except OSError as e:
        raise ReleaseError("cannot run git: %s" % e)
    if check and r.returncode != 0:
        raise ReleaseError("git %s: %s" % (" ".join(args),
                                           (r.stderr or r.stdout).strip()))
    return r


def tag_versions(root):
    out = git(root, "tag", "--list", "v*").stdout.split()
    vs = []
    for t in out:
        try:
            vs.append(parse_version(t[1:]))
        except ReleaseError:
            pass
    return sorted(vs)


def remote_url(root, remote):
    r = git(root, "remote", "get-url", remote, check=False)
    return r.stdout.strip() if r.returncode == 0 else None


def new_version(root, spec):
    """(current, new) after the checks on the version and the tags."""
    current = read_version(root)
    new = bump(current, spec)
    tags = tag_versions(root)
    if "v" + new in git(root, "tag", "--list", "v" + new).stdout.split():
        raise ReleaseError("tag v%s already exists" % new)
    if parse_version(new) < parse_version(current):
        raise ReleaseError("%s is below the current version %s"
                           % (new, current))
    if tags and parse_version(new) <= tags[-1]:
        raise ReleaseError("%s is not above the newest tag v%s"
                           % (new, fmt(tags[-1])))
    return current, new


def check_released(root):
    """Raises ReleaseError unless the tree is a build to publish: what is
    still being made would run in a player's game. tests/run.lua --release
    asks the same; this is for where no tests are run."""
    try:
        with open(os.path.join(root, DEVELOPMENT_FILE), encoding="utf-8") as f:
            lines = [l.strip() for l in f]
    except OSError as e:
        raise ReleaseError("not known whether this is a development build: "
                           "%s" % e)
    if [l for l in lines if l and not l.startswith("--")] != ["return false"]:
        raise ReleaseError("a development build: %s does not return false "
                           "(docs/release.md)" % DEVELOPMENT_FILE)


def default_checks(root):
    """tools/package.py's checks (generate --check, Lua tests, tool tests);
    returns the lines to print, raises ReleaseError."""
    try:
        return package.check(root)
    except package.PreflightError as e:
        raise ReleaseError(str(e))


def default_generate(root):
    r = package.run(["luajit", "tools/generate.lua"], root)
    if r.returncode != 0:
        raise ReleaseError("tools/generate.lua failed:\n" + r.stdout
                           + r.stderr)


def zip_path(root, version):
    """dist/<modId>-vX.Y.Z.zip: named by the modId, not the checkout's
    folder (a second checkout has another folder name)."""
    try:
        with open(os.path.join(root, "mod.json"), encoding="utf-8") as f:
            mod_id = json.load(f).get("modId")
    except (OSError, ValueError, AttributeError) as e:
        raise ReleaseError("mod.json: %s" % e)
    if not isinstance(mod_id, str) or not re.match(r"^\w+$", mod_id):
        raise ReleaseError("mod.json has no usable modId")
    return os.path.join(root, "dist", "%s-v%s.zip" % (mod_id, version))


def default_build(root, out):
    os.makedirs(os.path.dirname(out), exist_ok=True)
    package.build(root, out)


def run_cmd(cmd, root):
    r = subprocess.run(cmd, cwd=root, capture_output=True, text=True)
    if r.returncode != 0:
        raise ReleaseError("%s failed: %s" % (" ".join(cmd[:3]),
                                              (r.stderr or r.stdout).strip()))
    return r


def github_steps(version, notes, asset, remote, branch):
    """The commands of step 5, in order; branch None pushes the tag only."""
    tag = "v" + version
    push_branch = ([["git", "push", remote, "HEAD:refs/heads/" + branch]]
                   if branch else [])
    return push_branch + [
        ["git", "push", remote, "refs/tags/" + tag],
        ["gh", "release", "create", tag, asset, "--verify-tag",
         "--title", "%s %s" % (TITLE, tag), "--notes", notes],
    ]


def show(cmd):
    # the notes are long: show them apart, not inside the command line
    out = []
    skip = False
    for a in cmd:
        if skip:
            out.append("<notes>")
            skip = False
            continue
        out.append(a if re.match(r"^[\w./:@+=-]+$", a) else repr(a))
        skip = a == "--notes"
    return " ".join(out)


class Release:
    """One run; the hooks (generate, checks, build, run) are for the tests."""

    def __init__(self, root=ROOT, out=print, generate=default_generate,
                 checks=default_checks, build=default_build, run=run_cmd,
                 which=shutil.which):
        self.root, self.out = root, out
        self.generate, self.checks, self.build = generate, checks, build
        self.run, self.which = run, which

    def clean_tree(self):
        dirty = git(self.root, "status", "--porcelain").stdout.strip()
        if dirty:
            raise ReleaseError("uncommitted changes (commit or stash "
                               "first):\n" + dirty)

    def branch(self, want):
        """The checked-out branch, which must be want: a release cut on a
        work branch would push that branch's name to the public remote and
        leave its tag in the shared repository."""
        b = git(self.root, "symbolic-ref", "--short", "-q", "HEAD",
                check=False).stdout.strip()
        if not b:
            raise ReleaseError("HEAD is detached: check out %s first" % want)
        if b != want:
            raise ReleaseError("on branch %s, not %s: release from %s (or "
                               "pass --branch %s)" % (b, want, want, b))
        return b

    def github_ready(self, remote, local_only):
        """The remote's URL when step 5 will run; None when it stops after
        the zip. Raises when it would run but cannot (no gh)."""
        if local_only:
            return None
        url = remote_url(self.root, remote)
        if url and not self.which("gh"):
            raise ReleaseError("remote %s is set but gh is not installed: "
                               "install it or pass --local-only" % remote)
        return url

    def cut(self, spec, date=None, dry_run=False, local_only=False,
            remote="origin", want_branch="master"):
        self.clean_tree()
        branch = self.branch(want_branch)
        current, new = new_version(self.root, spec)
        date = date or datetime.date.today().isoformat()
        try:
            ok = (re.match(r"^\d{4}-\d{2}-\d{2}$", date)
                  and datetime.date.fromisoformat(date))
        except ValueError:
            ok = False
        if not ok:
            raise ReleaseError("--date wants a real YYYY-MM-DD, not %r"
                               % date)
        cl_path = os.path.join(self.root, CHANGELOG)
        try:
            with open(cl_path, encoding="utf-8") as f:
                cl = f.read()
        except OSError as e:
            raise ReleaseError("%s: %s" % (CHANGELOG, e))
        new_cl = cut_changelog(cl, new, date)
        notes = section(new_cl, new)
        url = self.github_ready(remote, local_only)
        tag = "v" + new
        asset = zip_path(self.root, new)
        self.out("release %s -> %s on %s (%s)" % (current, new, branch, date))
        if dry_run:
            self.out("dry run: nothing written. Would write %s and %s, run "
                     "tools/generate.lua and the tests, commit 'Release %s', "
                     "tag %s, build %s" % (VERSION_FILE, CHANGELOG, tag, tag,
                                           os.path.relpath(asset, self.root)))
            self.report_github(new, notes, asset, remote, branch, url,
                               local_only, dry_run=True)
            self.out("notes:\n" + notes)
            return new

        vpath = os.path.join(self.root, VERSION_FILE)
        with open(vpath, encoding="utf-8") as f:
            vtext = f.read()
        written = [VERSION_FILE, CHANGELOG] + GENERATED
        try:
            with open(vpath, "w", encoding="utf-8") as f:
                f.write(version_text(vtext, new))
            with open(cl_path, "w", encoding="utf-8") as f:
                f.write(new_cl)
            self.generate(self.root)
            for line in self.checks(self.root):
                self.out(line)
            git(self.root, "add", "--", *written)
            git(self.root, "commit", "-q", "-m", self.commit_message(new))
        except BaseException:
            # the tree was clean: putting the paths back loses nothing
            git(self.root, "reset", "-q", "--", *written, check=False)
            git(self.root, "checkout", "--", *written, check=False)
            raise
        try:
            git(self.root, "tag", "-a", tag, "-m", "%s %s" % (TITLE, tag))
        except ReleaseError as e:
            # committed already: say how to finish rather than cut again
            raise ReleaseError("%s\ncommitted 'Release %s' but not tagged: "
                               "git tag -a %s -m '%s %s', then python3 "
                               "tools/release.py --github-only"
                               % (e, tag, tag, TITLE, tag))
        self.out("committed and tagged " + tag)
        self.build(self.root, asset)
        self.out("built " + os.path.relpath(asset, self.root))
        self.report_github(new, notes, asset, remote, branch, url,
                           local_only)
        return new

    def commit_message(self, version):
        return ("Release v%s\n\nThe version, its changelog section and the "
                "files generated from them\n(mod.json's revision, the build "
                "id), so tag v%s and the GitHub release\npoint at the same "
                "state." % (version, version))

    def report_github(self, version, notes, asset, remote, branch, url,
                      local_only, dry_run=False):
        steps = github_steps(version, notes, asset, remote, branch)
        if url is None:
            why = ("--local-only" if local_only
                   else "no git remote %r" % remote)
            self.out("stopped before GitHub (%s). Not done:" % why)
            for cmd in steps:
                self.out("  " + show(cmd))
            self.out("When the remote exists: python3 tools/release.py "
                     "--github-only (with HEAD at v%s)" % version)
            return
        if dry_run:
            self.out("would then run (remote %s = %s):" % (remote, url))
            for cmd in steps:
                self.out("  " + show(cmd))
            return
        for cmd in steps:
            self.out("+ " + show(cmd))
            r = self.run(cmd, self.root)
            if r is not None and getattr(r, "stdout", "").strip():
                self.out(r.stdout.strip())
        self.out("GitHub release v%s created" % version)

    def github_only(self, dry_run=False, remote="origin"):
        """Step 5 for a release already cut: HEAD must be at the tag of the
        current version (a detached checkout of the tag is fine: only the
        tag is pushed, the branch goes up with plain git push). Without a
        remote it stops after rebuilding the zip."""
        self.clean_tree()
        branch = None
        version = read_version(self.root)
        tag = "v" + version
        r = git(self.root, "rev-parse", "-q", "--verify",
                "refs/tags/%s^{commit}" % tag, check=False)
        if r.returncode != 0:
            raise ReleaseError("no tag %s: cut the release first" % tag)
        head = git(self.root, "rev-parse", "HEAD").stdout.strip()
        if r.stdout.strip() != head:
            raise ReleaseError("HEAD is not at %s: check out the tagged "
                               "commit's branch state first" % tag)
        check_released(self.root)
        with open(os.path.join(self.root, CHANGELOG), encoding="utf-8") as f:
            notes = section(f.read(), version)
        if not notes:
            raise ReleaseError("%s has no [%s] section" % (CHANGELOG, version))
        url = self.github_ready(remote, False)
        asset = zip_path(self.root, version)
        if not dry_run:
            self.build(self.root, asset)
            self.out("built " + os.path.relpath(asset, self.root))
        self.report_github(version, notes, asset, remote, branch, url, False,
                           dry_run=dry_run)
        return version


def main(argv=None):
    ap = argparse.ArgumentParser(description=__doc__.splitlines()[0])
    ap.add_argument("level", nargs="?",
                    help="patch, minor, major or MAJOR.MINOR.PATCH")
    ap.add_argument("--date", help="release date (default: today)")
    ap.add_argument("--dry-run", action="store_true",
                    help="check and show the plan, change nothing")
    ap.add_argument("--local-only", action="store_true",
                    help="stop after the tag and the zip even with a remote")
    ap.add_argument("--github-only", action="store_true",
                    help="push and create the GitHub release for the tag at "
                    "HEAD")
    ap.add_argument("--remote", default="origin")
    ap.add_argument("--branch", default="master",
                    help="the branch a release is cut on (default master)")
    args = ap.parse_args(argv)
    if bool(args.level) == bool(args.github_only):
        ap.error("give a level (patch, minor, major, X.Y.Z) or --github-only")
    rel = Release()
    try:
        if args.github_only:
            rel.github_only(args.dry_run, args.remote)
        else:
            rel.cut(args.level, args.date, args.dry_run, args.local_only,
                    args.remote, args.branch)
    except ReleaseError as e:
        sys.exit("release: %s" % e)


if __name__ == "__main__":
    main()
