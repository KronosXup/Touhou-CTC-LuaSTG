"""Resource and manifest checks using synthetic data."""

import struct
import sys
import tempfile
import unittest
from pathlib import Path

ROOT = Path(__file__).resolve().parents[1]
sys.path.insert(0, str(ROOT / "tools"))
from build import windows_launchers
from game_data import common_data, glyph_position, write_lua
from inputs import RUNTIME_MODULES
from localize import glyphs
from prepare import copy_runtime


class DataTest(unittest.TestCase):
    def test_windows_launchers(self):
        for translated in (False, True):
            with self.subTest(translated=translated), tempfile.TemporaryDirectory() as tmp:
                target = Path(tmp)
                windows_launchers(target, translated)
                names = {"Play.cmd", "Software.cmd"}
                if translated:
                    names.add("Japanese.cmd")
                self.assertEqual({p.name for p in target.iterdir()}, names)
                for name in names:
                    data = (target / name).read_bytes()
                    self.assertTrue(data.isascii() and data.endswith(b"\r\n"))
                    self.assertFalse(b"\n" in data.replace(b"\r\n", b""))
                    self.assertNotIn(b"\r\r", data)

    def test_typed_arrays(self):
        header = b"COMMON_DATA\0" + struct.pack("<II", 1, 3) + b"KEY"
        values = struct.pack("<IIIdIB", 3, 2, 0, 1.5, 1, 0)
        self.assertEqual(common_data(header + values), {"KEY": [1.5, False]})
        for bad in (
            b"",
            header,
            header + values[:-1],
            header + values + b"\0",
            header + struct.pack("<I", 9),
        ):
            with self.subTest(size=len(bad)), self.assertRaises((ValueError, struct.error)):
                common_data(bad)
        with self.assertRaises(ValueError):
            common_data(header + values, max_depth=1)

    def test_lua_tables(self):
        with tempfile.TemporaryDirectory() as tmp:
            path = Path(tmp) / "table.lua"
            for multiline in (True, False):
                nl = "\n" if multiline else ""
                write_lua(path, {"字": [True, False, 1.0, -2.5, '\n"']}, multiline=multiline)
                expected = "return {" + nl + '["字"]={true,false,1,-2.5,"\\n\\""}' + nl + "}\n"
                self.assertEqual(path.read_bytes(), expected.encode("utf-8"))

    def test_font_page_boundaries(self):
        page_size = 51 * 48
        gaps = [(10, 3), (15, 2)]
        self.assertEqual(glyph_position(10, gaps), (0, 200, 0))
        self.assertEqual(glyph_position(page_size + 4, gaps), (0, 1000, 987))
        self.assertEqual(glyph_position(page_size + 5, gaps), (1, 0, 0))

    def test_runtime_and_font_inputs(self):
        modules = {p.stem for p in (ROOT / "src").glob("*.lua")}
        self.assertCountEqual(modules, RUNTIME_MODULES)
        with tempfile.TemporaryDirectory() as tmp:
            output = Path(tmp)
            src = output / "src"
            src.mkdir()
            copy_runtime(output)
            self.assertEqual({p.stem for p in src.glob("*.lua")}, modules)
            self.assertTrue((src / "miss.glsl").is_file() and (output / "launch").is_file())
            for name in modules:
                (src / f"{name}.lua").write_text("", encoding="utf-8")
            (src / "keys.lua").write_text("操作", encoding="utf-8")
            (src / "media.lua").write_text("无关", encoding="utf-8")
            self.assertEqual(set(glyphs(src, {"dialog": {"a": "确认"}}, str)), set("操作确认"))


if __name__ == "__main__":
    unittest.main()
