"""Check both optional Last Word catalogues without a translation download."""

import hashlib
import json
import sys
import tempfile
import unittest
from pathlib import Path
from unittest.mock import patch

ROOT = Path(__file__).resolve().parents[1]
sys.path.insert(0, str(ROOT / "tools"))

import scc_zh as zh
from game_data import write_lua


def sample():
    entries = []
    for i in zh.SLOTS:
        entries.append(f"<tr><td>符卡编号</td><td>{i}</td></tr>")
        entries.append(f"<tr><td>符卡译名</td><td>卡{i}</td></tr>")
        if i <= 394:
            comment = "共29张<br>试" if i == 389 else "非符"
            entries.append(f"<tr><td>说明译文</td><td>{comment}</td></tr>")
    return "\n".join(entries)


class SCCText(unittest.TestCase):
    def test_comment_and_limit(self):
        data = zh.extract(sample())
        for version, size in (("1.00", 28), ("2.01", 29)):
            cards = zh.localize(data, version)
            self.assertEqual(list(cards), list(range(389, 389 + size)))
            self.assertEqual(cards[388 + size]["title"], f"卡{388 + size}")
            self.assertEqual({v["description"] for v in cards.values()}, {f"共{size}张\n试"})
        self.assertEqual(data["description"], "共29张\n试")

    def test_bad_source(self):
        source = sample()
        for value in (
            source.replace(">390<", ">389<"),
            source.replace("卡391", ""),
            source.replace("共29张", "非符"),
        ):
            with self.assertRaises(ValueError):
                zh.extract(value)
        with self.assertRaises(ValueError):
            zh.localize(zh.extract(source), "2.00")

    def test_generated_table(self):
        raw = sample().encode()
        serialized = (
            json.dumps(zh.extract(sample()), ensure_ascii=False, indent=2) + "\n"
        ).encode()
        digests = {
            "sha256": hashlib.sha256(raw).hexdigest(),
            "translation_sha256": hashlib.sha256(serialized).hexdigest(),
        }
        with tempfile.TemporaryDirectory() as tmp, patch.dict(zh.PAGE, digests):
            root = Path(tmp)
            table = root / "text/scc.json"
            (root / zh.filename(zh.PAGE["page"])).write_bytes(raw)
            zh.generate(root, table)
            self.assertEqual(table.read_bytes(), serialized)
            with self.assertRaises(FileExistsError):
                zh.generate(root, table)
            out = root / "src/zh"
            out.mkdir(parents=True)
            index = root / "src/compiled/scc/index.lua"
            index.parent.mkdir(parents=True)
            write_lua(
                index,
                {"version": "1.00", "cards": [{"number": i} for i in range(389, 417)]},
            )
            write_lua(out / "font.lua", {k: [] for k in "卡共张试"})
            zh.install(root, table)
            result = (out / "scc.lua").read_text(encoding="utf8")
            self.assertIn("[416]", result)
            self.assertNotIn("[417]", result)
            self.assertIn(r"共28张\n试", result)
            write_lua(out / "font.lua", {"卡": []})
            with self.assertRaisesRegex(ValueError, "glyphs"):
                zh.install(root, table)
            table.write_bytes(serialized + b" ")
            with self.assertRaisesRegex(ValueError, "THBWiki"):
                zh.install(root, table)


if __name__ == "__main__":
    unittest.main()
