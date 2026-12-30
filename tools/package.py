#!/usr/bin/env python3
"""Builds the release zip for mod.io: dist/<folder>.zip.

Only what the game loads goes in (mod.json, strings.json, content/, and
_metadata/ with the mod list name and cover), the licence as LICENSE.txt
and the pictures' credits it points to (docs/era_image_credits.md). The
repository's .git, tests/, tools/, the rest of docs/ and CONTRIBUTING.md
stay out: players don't need
them, and the git history would otherwise ship with every download.

_metadata/ goes in although mod.io downloads normally lack it (the in-game
uploader sends it as mod.io data): a manual install from the zip needs it,
or the game lists the mod by its snake_case folder name.

Before packing it checks that the JSON files parse and the generated files
(mod.json, strings.json, build id, modinfo.json) match the features, runs
the Lua tests (--release: a development build is not packed, see
docs/release.md) and the tool tests, and warns about uncommitted changes, so a
zip is never built from a broken or unrecorded state. Backup and editor
files (.*, *~, *.bak, *.orig, *.swp, *.tmp) are left out.

Usage (from anywhere): python3 tools/package.py
"""
import json
import os
import subprocess
import sys
import zipfile

ROOT = os.path.dirname(os.path.dirname(os.path.abspath(__file__)))
INCLUDE_FILES = ["mod.json", "strings.json"]
# LICENSE goes in as LICENSE.txt: the licence (and the pictures' own
# licences it names) should travel with every copy, but the game's mod
# validation rejects files without an allowed extension ("File extension
# is not allowed", a bare LICENSE, found with Cursor Altitude Tooltip,
# 2026-11-12). .txt is taken to pass: TF3 mods published on mod.io carry
# license.txt, copyright.txt or readme.txt at their root (seen in the
# mod.io cache, 2026-11-21); to be confirmed with the in-game validation
# of the staged copy.
RENAMED_FILES = {"LICENSE": "LICENSE.txt"}
# The one file of docs/ that goes in, at the same path: LICENSE points to
# docs/era_image_credits.md for each picture's author, licence and source,
# and the licences that ask for it (CC BY, CC BY-SA) want that list to
# travel with every copy, not only with the repository. The rest of docs/
# stays out. A .md file at a mod's root passes the game's validation (seen
# in mod.io downloads, 2026-11-23); in docs/ it is to be confirmed with the
# in-game validation of the staged copy, as the .txt above.
DOC_FILES = ["docs/era_image_credits.md"]
INCLUDE_DIRS = ["content", "_metadata"]
SKIP_SUFFIXES = ("~", ".bak", ".orig", ".swp", ".tmp")
JSON_FILES = ("mod.json", "strings.json", "_metadata/modinfo.json")


class PreflightError(Exception):
    pass


def skipped(name):
    return name.startswith(".") or name.endswith(SKIP_SUFFIXES)


def run(cmd, root):
    try:
        return subprocess.run(cmd, cwd=root, capture_output=True, text=True)
    except OSError as e:
        # luajit or git not installed: a clear stop, not a traceback
        raise PreflightError("cannot run %s: %s" % (cmd[0], e))


def check(root=ROOT):
    """Raises PreflightError when the tree must not be packed; returns the
    lines to print (test summaries, a dirty-tree warning)."""
    out = []
    for name in JSON_FILES:
        try:
            with open(os.path.join(root, name), encoding="utf-8") as f:
                json.load(f)
        except (OSError, ValueError) as e:
            raise PreflightError("%s: %s" % (name, e))
    # the cover is what the in-game uploader refuses to publish without
    if not os.path.isfile(os.path.join(root, "_metadata", "0.png")):
        raise PreflightError("_metadata/0.png missing (cover image)")
    gen = run(["luajit", "tools/generate.lua", "--check"], root)
    if gen.returncode != 0:
        raise PreflightError(gen.stdout + gen.stderr
                             + "generated files out of date, no zip built")
    # --release: a development build (content/core/development.lua) stops it
    tests = run(["luajit", "tests/run.lua", "--release"], root)
    if tests.returncode != 0:
        raise PreflightError(tests.stdout + tests.stderr
                             + "tests failed, no zip built")
    lines = tests.stdout.strip().splitlines()
    out.append(lines[-1] if lines else "lua tests: OK")
    # the staging tool guards the mod.io file id; test it before every build
    py = run([sys.executable, "-m", "unittest", "discover", "-s", "tests"],
             root)
    if py.returncode != 0:
        raise PreflightError(py.stdout + py.stderr
                             + "tool tests failed, no zip built")
    ran = [l for l in py.stderr.splitlines() if l.startswith("Ran ")]
    out.append((ran[-1] if ran else "tool tests") + ": OK")
    try:
        dirty = run(["git", "status", "--porcelain"], root).stdout.strip()
    except PreflightError:
        dirty = ""
    if dirty:
        out.append("warning: uncommitted changes:\n" + dirty)
    return out


def preflight():
    try:
        for line in check():
            print(line)
    except PreflightError as e:
        sys.exit(str(e))


def files_to_pack(root=ROOT):
    for name in INCLUDE_FILES:
        path = os.path.join(root, name)
        if not os.path.isfile(path):
            sys.exit("missing " + name)
        yield path, name
    for name in DOC_FILES:
        path = os.path.join(root, name)
        if not os.path.isfile(path):
            sys.exit("missing " + name)
        yield path, name
    for name, arc in RENAMED_FILES.items():
        path = os.path.join(root, name)
        if not os.path.isfile(path):
            sys.exit("missing " + name)
        yield path, arc
    for top in INCLUDE_DIRS:
        for dirpath, dirnames, filenames in os.walk(os.path.join(root, top)):
            dirnames[:] = sorted(d for d in dirnames if not skipped(d))
            for f in sorted(filenames):
                if skipped(f):
                    continue
                path = os.path.join(dirpath, f)
                yield path, os.path.relpath(path, root).replace(os.sep, "/")


def build(root, out):
    """Writes the zip; files at the zip root, as mod.io unpacks a mod into
    its own folder. Returns the archive names."""
    names = []
    # written beside and renamed in, so a failed build leaves no half zip
    tmp = out + ".part"
    try:
        with zipfile.ZipFile(tmp, "w", zipfile.ZIP_DEFLATED) as z:
            for path, arc in files_to_pack(root):
                z.write(path, arc)
                names.append(arc)
        os.replace(tmp, out)
    finally:
        if os.path.exists(tmp):
            os.remove(tmp)
    return names


def main():
    preflight()
    out_dir = os.path.join(ROOT, "dist")
    os.makedirs(out_dir, exist_ok=True)
    out = os.path.join(out_dir, os.path.basename(ROOT) + ".zip")
    for arc in build(ROOT, out):
        print("  " + arc)
    print(out)


if __name__ == "__main__":
    main()
