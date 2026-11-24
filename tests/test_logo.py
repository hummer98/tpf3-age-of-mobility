"""The AoM lettering (content/features/aom_window/aom_logo@2x.tga) is a
file the game can read and goes into the package:
python3 -m unittest discover -s tests"""
import os
import struct
import sys
import unittest

ROOT = os.path.dirname(os.path.dirname(os.path.abspath(__file__)))
sys.path.insert(0, os.path.join(ROOT, "tools"))
import package  # noqa: E402

LOGO = "content/features/aom_window/aom_logo@2x.tga"
# the path the Lua names it by ("<modId>::/x" is content/x)
LOGO_PATH = "hummer_age_of_mobility::/features/aom_window/aom_logo@2x.tga"


class LogoTest(unittest.TestCase):
    def read(self):
        with open(os.path.join(ROOT, LOGO), "rb") as f:
            return f.read()

    def test_named_by_the_lua(self):
        with open(os.path.join(ROOT, "content/features/aom_window/logo.lua"),
                  encoding="utf-8") as f:
            self.assertIn('"%s"' % LOGO_PATH, f.read())

    def test_raw_rgba_96x48_bottom_up(self):
        d = self.read()
        idlen, cmap, kind = d[0], d[1], d[2]
        w, h, bpp, desc = struct.unpack("<HHBB", d[12:18])
        self.assertEqual((idlen, cmap, kind), (0, 0, 2))
        self.assertEqual((w, h, bpp), (96, 48, 32))
        self.assertEqual(desc & 0x0F, 8, "8 alpha bits")
        self.assertEqual(desc & 0x20, 0, "bottom-left origin")
        self.assertGreaterEqual(len(d), 18 + w * h * 4)

    def test_white_with_alpha(self):
        d = self.read()[18:18 + 96 * 48 * 4]
        shown = [d[i:i + 4] for i in range(0, len(d), 4) if d[i + 3] > 0]
        self.assertGreater(len(shown), 500)
        self.assertTrue(all(p[:3] == b"\xff\xff\xff" for p in shown))

    def test_packed(self):
        names = [arc for _, arc in package.files_to_pack(ROOT)]
        self.assertIn(LOGO, names)
        self.assertIn("content/features/aom_window/logo.css.lua", names)


if __name__ == "__main__":
    unittest.main()
