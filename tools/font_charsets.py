#!/usr/bin/env python3
"""Make tools/font_charsets.lua from the game's fonts.

    python3 tools/font_charsets.py [path/to/locale.zip]
    python3 tools/font_charsets.py --check [path/to/locale.zip]

A text may use only characters its language's font has: the game draws a
missing one as "?" and does not take it from another font. The font of a
language is the "regular" face of its locale/<code>.lang.lua (Lato for the
Latin-script languages and Russian, a Noto Sans CJK font for Japanese,
Korean and Chinese). The table keeps, per font family, the code points that
its Regular, Medium and Bold faces all have; tools/locale.lua checks the
translations against it. The fonts themselves are not kept in the
repository (licence and size), only this table. --check: exit 1 when the
table is not what the game's fonts give now (after a game update).

No third-party module: the cmap table is read with struct (TrueType and
CFF-flavoured OpenType share it).
"""
import os
import re
import struct
import sys
import zipfile

OUT = os.path.join(os.path.dirname(os.path.abspath(__file__)), "font_charsets.lua")
LOCALE_ZIP = os.path.expanduser(
    "~/.local/share/Steam/steamapps/common/Transport Fever 3/base/content/"
    "locale.zip")


def tables(data):
    """The table directory of an sfnt: tag -> offset."""
    num = struct.unpack(">H", data[4:6])[0]
    out = {}
    for i in range(num):
        tag, _, off, _ = struct.unpack(">4sIII", data[12 + 16 * i:28 + 16 * i])
        out[tag.decode("latin-1")] = off
    return out


def cmap(data):
    """The code points with a glyph, from the best Unicode subtable."""
    base = tables(data)["cmap"]
    num = struct.unpack(">H", data[base + 2:base + 4])[0]
    subs = {}
    for i in range(num):
        pid, eid, off = struct.unpack(">HHI", data[base + 4 + 8 * i:base + 12 + 8 * i])
        subs[(pid, eid)] = base + off
    for key in ((3, 10), (0, 4), (0, 6), (3, 1), (0, 3)):
        if key in subs:
            return read_subtable(data, subs[key])
    raise ValueError("no Unicode cmap")


def read_subtable(data, at):
    fmt = struct.unpack(">H", data[at:at + 2])[0]
    out = set()
    if fmt == 4:
        segx2 = struct.unpack(">H", data[at + 6:at + 8])[0]
        n = segx2 // 2
        ends = struct.unpack(">%dH" % n, data[at + 14:at + 14 + segx2])
        starts = struct.unpack(">%dH" % n, data[at + 16 + segx2:at + 16 + 2 * segx2])
        deltas = struct.unpack(">%dh" % n, data[at + 16 + 2 * segx2:at + 16 + 3 * segx2])
        ro_at = at + 16 + 3 * segx2
        ros = struct.unpack(">%dH" % n, data[ro_at:ro_at + segx2])
        for i in range(n):
            for c in range(starts[i], ends[i] + 1):
                if c == 0xFFFF:
                    continue
                if ros[i] == 0:
                    g = (c + deltas[i]) & 0xFFFF
                else:
                    p = ro_at + 2 * i + ros[i] + 2 * (c - starts[i])
                    g = struct.unpack(">H", data[p:p + 2])[0]
                    if g:
                        g = (g + deltas[i]) & 0xFFFF
                if g:
                    out.add(c)
    elif fmt == 12:
        n = struct.unpack(">I", data[at + 12:at + 16])[0]
        for i in range(n):
            s, e, g = struct.unpack(">III", data[at + 16 + 12 * i:at + 28 + 12 * i])
            out.update(c for c in range(s, e + 1) if g + c - s)
    else:
        raise ValueError("cmap format %d" % fmt)
    return out


def ranges(cps):
    """Sorted code points as [first, last] runs."""
    out = []
    for c in sorted(cps):
        if out and out[-1][1] == c - 1:
            out[-1][1] = c
        else:
            out.append([c, c])
    return out


def lang_fonts(z):
    """language code -> the file of its regular face."""
    out = {}
    for name in z.namelist():
        m = re.match(r"locale/([A-Za-z_]+)\.lang\.lua$", name)
        if m:
            src = z.read(name).decode("utf-8")
            fm = re.search(r"fontMap\s*=\s*\{(.*?)\}", src, re.S)
            out[m.group(1)] = re.search(r'regular\s*=\s*"([^"]+)"', fm.group(1)).group(1)
    return out


def family(path):
    """Lato2OFL/Lato-Regular.ttf -> lato, Noto/NotoSansCJKkr-Bold.otf ->
    noto_cjk_kr"""
    base = os.path.basename(path)
    m = re.match(r"NotoSansCJK([a-z]+)-", base)
    if m:
        return "noto_cjk_" + m.group(1)
    if base.startswith("Lato-"):
        return "lato"
    raise ValueError(path)


def build(zip_path):
    """The table's Lua source."""
    with zipfile.ZipFile(zip_path) as z:
        langs = {k: family(v) for k, v in lang_fonts(z).items()}
        common = {}
        for name in sorted(z.namelist()):
            base = os.path.basename(name)
            if re.match(r"(Lato|NotoSansCJK[a-z]+)-(Regular|Medium|Bold)\.", base):
                fam = family(name)
                if fam in langs.values():
                    cps = cmap(z.read(name))
                    common[fam] = common[fam] & cps if fam in common else cps
    # families with the same code points share one list (the four Noto Sans
    # CJK fonts do)
    lists, list_of = {}, {}
    for fam in sorted(common):
        runs = ranges(common[fam])
        list_of[fam] = next((k for k, v in lists.items() if v == runs), fam)
        lists[list_of[fam]] = runs
    out = ["-- Generated by tools/font_charsets.py from the game's fonts (locale.zip);",
           "-- do not edit. langs: a language's list; charsets: the code points its font",
           "-- has, as first, last, first, last, ...",
           "return {", "\tlangs = {"]
    for lang in sorted(langs):
        out.append('\t\t%s = "%s",' % (lang, list_of[langs[lang]]))
    out += ["\t},", "\tcharsets = {"]
    for fam in sorted(lists):
        out.append("\t\t%s = {" % fam)
        flat = [str(n) for run in lists[fam] for n in run]
        for i in range(0, len(flat), 24):
            out.append("\t\t\t" + ", ".join(flat[i:i + 24]) + ",")
        out.append("\t\t},")
    out += ["\t},", "}", ""]
    return "\n".join(out)


def main(argv):
    check = "--check" in argv
    args = [a for a in argv[1:] if a != "--check"]
    src = build(args[0] if args else LOCALE_ZIP)
    if check:
        with open(OUT, encoding="utf-8") as f:
            same = f.read() == src
        print("font_charsets.lua is " + ("up to date" if same else "out of date: run tools/font_charsets.py"))
        return 0 if same else 1
    with open(OUT, "w", encoding="utf-8") as f:
        f.write(src)
    print("wrote %s (%d bytes)" % (OUT, len(src)))
    return 0


if __name__ == "__main__":
    sys.exit(main(sys.argv))
