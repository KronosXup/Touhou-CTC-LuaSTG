"""Check the title sources, glyph grid and English overlap without game assets."""

import hashlib
import io
import sys
import tarfile
import tempfile
import unittest
from importlib.util import find_spec
from pathlib import Path
from unittest.mock import patch

ROOT = Path(__file__).resolve().parents[1]
sys.path.insert(0, str(ROOT / "tools"))

from zh_hans import (
    SOURCE,
    bilingual_title,
    copy_font_sources,
    install,
    load,
    track_cells,
)

ENABLED = all(find_spec(x) is not None for x in ("PIL", "fontTools", "shapely"))
if ENABLED:
    from PIL import Image, ImageChops, ImageDraw
    from ukai import FONT_ENTRY, align, download_font
    from zh_bitmap import heading, latin_letter
    from zh_headings import Headings


class StrokeData(unittest.TestCase):
    def test_complete_headings(self):
        data = load(SOURCE / "headings.json")
        lines = data["medians"]
        self.assertEqual(len(lines), 70)
        self.assertEqual(len(set(data["added"])), 38)
        self.assertTrue(set(data["added"]) <= lines.keys())
        self.assertEqual(set("幻想游戏") & set(data["added"]), set("幻戏"))
        for char, strokes in lines.items():
            self.assertEqual(len(char), 1)
            self.assertTrue(strokes)
            for line in strokes:
                self.assertGreaterEqual(len(line), 2)
                for point in line:
                    self.assertEqual(len(point), 2)
                    self.assertTrue(all(isinstance(v, int) for v in point))
        self.assertIn("Arphic Public License", data["notice"])

    def test_track_advances(self):
        latin = {24: {chr(c): [-1, 0, 0, 21, 32, 9, 3] for c in range(33, 127)}}
        titles = track_cells(latin)
        orig = [0, 1, 2, 20, 21, 2, 1]
        shapes = [orig, latin[24]["A"], latin[24]["7"]]
        changed = bilingual_title("曲A7", shapes, titles)
        self.assertEqual(changed[0][5], orig[5] - 4)
        self.assertEqual(changed[1][5:], [9, 2])
        self.assertEqual(changed[2][5:], [9, 3])
        self.assertEqual(orig[5], 2)
        self.assertEqual(latin[24]["A"][0], -1)
        for s in ("G Free", "第2关", "曲名"):
            self.assertIs(bilingual_title(s, shapes, titles), shapes)

    def test_stale_resources(self):
        with tempfile.TemporaryDirectory() as folder:
            path = Path(folder)
            (path / "index.json").write_text('{"format":"ctc-zh-2"}', encoding="utf8")
            with self.assertRaisesRegex(ValueError, "Regenerate"):
                install(path, None, path)
            self.assertFalse((path / "art").exists())

    def test_editable_heading_sources(self):
        with tempfile.TemporaryDirectory() as folder:
            path = Path(folder)
            copy_font_sources(path)
            self.assertEqual(
                {x.name for x in path.iterdir()},
                {
                    "ARPHICPL.TXT",
                    "ARPHICPL.zh-CN.txt",
                    "ukai.py",
                    "MAKEMEAHANZI-COPYING.txt",
                    "qinggu.py",
                    "headings.json",
                },
            )
            self.assertEqual(
                (path / "headings.json").read_bytes(),
                (SOURCE / "headings.json").read_bytes(),
            )


@unittest.skipUnless(ENABLED, "Install Pillow, fontTools and Shapely for bitmap tests")
class BitmapTests(unittest.TestCase):
    def test_no_fallback(self):
        with self.assertRaisesRegex(ValueError, "Missing heading"):
            Headings({"1a": "漆※"})
        with self.assertRaises(ValueError):
            Headings({"1a": "漆"}).title("漆" * 9)

    def test_every_title_cell_has_ink(self):
        chars = "".join(load(SOURCE / "headings.json")["medians"]) + "、"
        face = Headings({"all": chars})
        for start in range(0, len(chars), 8):
            row = chars[start : start + 8]
            image, _ = face.title(row)
            for i, char in enumerate(row):
                x = 7 + 34 * i
                cell = image.crop((x, 0, x + 34, 49))
                dark = ImageChops.multiply(
                    ImageChops.invert(cell.getchannel(0)), cell.getchannel(3)
                )
                box = dark.point(lambda a: 255 if a > 100 else 0).getbbox()
                self.assertIsNotNone(box, char)
                self.assertGreaterEqual(box[1], 6, char)
                self.assertLessEqual(box[3], 42, char)

    def test_ph_keeps_flourish_and_ascenders(self):
        base = Image.new("RGBA", (512, 512), (190, 20, 20, 232))
        draw = ImageDraw.Draw(base)
        draw.point((35, 129), (140, 15, 15, 240))
        draw.rectangle((82, 147, 85, 150), (112, 111, 111, 255))
        original = io.BytesIO()
        base.save(original, format="PNG")
        tip = Image.new("L", (4, 7), 240)
        text = "幻想游戏"
        restored = heading(
            original.getvalue(), "ex__", text, Headings({"ex__": text}), tip
        )
        self.assertEqual(
            restored.crop((37, 129, 41, 136)).getchannel(3).tobytes(), tip.tobytes()
        )
        region = (82, 147, 86, 151)
        self.assertEqual(restored.crop(region).tobytes(), base.crop(region).tobytes())

    def test_crop_shares_origin_and_preserves_size(self):
        mask = Image.new("L", (140, 140))
        ImageDraw.Draw(mask).line((27, 21, 107, 99), fill=255, width=6)
        box, ink = align(mask, mask.getbbox(), (14, 12, 122, 126), (18, 19))
        self.assertEqual((box[2] - box[0], box[3] - box[1]), (108, 114))
        self.assertEqual(ink.size, (18, 19))
        self.assertIsNotNone(ink.getbbox())
        with self.assertRaisesRegex(ValueError, "crop"):
            align(mask, mask.getbbox(), (40, 40, 50, 50), (18, 19))

    def test_latin_rim(self):
        tile = Image.new("RGBA", (20, 24), (255, 255, 255, 0))
        draw = ImageDraw.Draw(tile)
        draw.rectangle((2, 4, 15, 18), fill=(0, 0, 0, 240))
        draw.rectangle((5, 7, 12, 15), fill="white")
        for style in ("title", "prose", "dialogue"):
            result = latin_letter(tile, style)
            self.assertEqual(result.size, tile.size)
            self.assertEqual(result.getpixel((8, 9)), (255, 255, 255, 255))
            self.assertLess(result.getpixel((2, 5))[3], tile.getpixel((2, 5))[3])

    def test_download_requires_both_digests(self):
        original = b"source"
        buf = io.BytesIO()
        with tarfile.open(fileobj=buf, mode="w:bz2") as f:
            member = tarfile.TarInfo(FONT_ENTRY)
            member.size = len(original)
            f.addfile(member, io.BytesIO(original))
        data = buf.getvalue()
        with (
            tempfile.TemporaryDirectory() as root,
            patch("ukai.ARCHIVE_SIZE", len(data)),
            patch("ukai.ARCHIVE_SHA256", hashlib.sha256(data).hexdigest()),
            patch("ukai.FONT_SHA256", hashlib.sha256(original).hexdigest()),
        ):
            dest = Path(root) / "ukai.ttc"
            for bad in (b"", data + b"x", b"x" + data[1:]):
                with (
                    patch("ukai.urlopen", return_value=io.BytesIO(bad)),
                    self.assertRaises(ValueError),
                ):
                    download_font(dest)
                self.assertFalse(dest.exists())
            with (
                patch("ukai.FONT_SHA256", "bad"),
                patch("ukai.urlopen", return_value=io.BytesIO(data)),
                self.assertRaises(ValueError),
            ):
                download_font(dest)
            self.assertFalse(dest.exists())
            with patch("ukai.urlopen", return_value=io.BytesIO(data)):
                self.assertEqual(download_font(dest), dest.resolve())
            self.assertEqual(dest.read_bytes(), original)


if __name__ == "__main__":
    unittest.main()
