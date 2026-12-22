"""Regression checks that need no game files or external font."""

import ast
import json
import sys
import tempfile
import unittest
from pathlib import Path

ROOT = Path(__file__).resolve().parents[1]
sys.path[:0] = [str(ROOT), str(ROOT / "tools"), str(ROOT / "tools/ctcfont")]
from ctcfont import manifest
from release import inventory

from patches import f9


class BuildGuards(unittest.TestCase):
    def test_compiler_patches_select_only_the_matching_unit(self):
        with tempfile.TemporaryDirectory() as tmp:
            root = Path(tmp)
            actor = root / "u0001.lua"
            spell = root / "u0002.lua"
            for file, kind in ((actor, "script_player_main"), (spell, "script_spell")):
                file.write_bytes(f"-- player.dnh {kind}\nold\n".encode())
            f9.amend(root, "player.dnh", [("old", "new")], kind="script_player_main")
            self.assertTrue(actor.read_bytes().endswith(b"new\n"))
            self.assertTrue(spell.read_bytes().endswith(b"old\n"))
            with self.assertRaises(ValueError):
                f9.amend(root, "player.dnh", [("old", "new")], kind="script_player_main")

    def test_rejected_install_cannot_modify_a_profile(self):
        with tempfile.TemporaryDirectory() as tmp:
            game = Path(tmp)
            for folder in ("save", "tests", ".git"):
                target = game / folder
                target.mkdir()
                file = target / "record"
                file.write_bytes(b"preserve")
                with self.assertRaisesRegex(ValueError, "fresh build"):
                    inventory(game, "linux")
                self.assertEqual(file.read_bytes(), b"preserve")
                file.unlink()
                target.rmdir()

    def test_font_versions_stay_below_the_game_root(self):
        self.assertEqual(manifest.source_path("1.012"), "font/CTCLi-1.012-source.zip")
        for name in ("", "../2.0", "1.0/2", "C:\\temp", "0.1\n"):
            with self.subTest(name=name), self.assertRaises(ValueError):
                manifest.source_path(name)

    def test_spell_spacing_keeps_line_width(self):
        data = json.loads((ROOT / "locales/zh-Hans/title-fit.json").read_text(encoding="utf-8"))
        for number, sizes in data.items():
            self.assertIn(int(number), range(1, 389))
            self.assertEqual(sum(dx for _, dx in sizes["spell"]), 0)
            for size, moves in sizes.items():
                if size == "spell":
                    continue
                self.assertGreater(int(size), 0)
                for position, dx, dy in moves:
                    self.assertGreater(position, 0)
                    self.assertLessEqual(max(abs(dx), abs(dy)), 1)

    def test_python_minimum(self):
        for path in (ROOT / "tools").rglob("*.py"):
            with self.subTest(name=path.name):
                ast.parse(path.read_text(encoding="utf-8"), feature_version=(3, 11))


if __name__ == "__main__":
    unittest.main()
