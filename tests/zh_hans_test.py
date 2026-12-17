"""Source mapping and bitmap layout tests without game data."""

import hashlib
import io
import subprocess
import sys
import tempfile
import unittest
from pathlib import Path
from unittest.mock import patch

ROOT = Path(__file__).resolve().parents[1]
sys.path.insert(0, str(ROOT / "tools"))

import thbwiki
from zh_hans import (
    FORMS,
    HEIGHT,
    INLINE_TOP,
    PAGES,
    SOURCE,
    STAGES,
    cells,
    latin_cells,
    load,
    map_dialogue,
    prose,
)


class LocalizedText(unittest.TestCase):
    def test_isolated_tools(self):
        with tempfile.TemporaryDirectory() as tmp:
            for name in ("zh_hans", "thbwiki"):
                with self.subTest(name=name):
                    subprocess.run(
                        [
                            sys.executable,
                            "-I",
                            "-B",
                            str(ROOT / "tools" / (name + ".py")),
                            "--help",
                        ],
                        cwd=tmp,
                        check=True,
                        stdout=subprocess.DEVNULL,
                    )

    def test_dialogue_sizes_share_every_glyph(self):
        letters = "六雾雨红美铃"
        sets = dict.fromkeys(FORMS, letters)
        db = cells(sets)
        for k, (w, h) in FORMS.items():
            self.assertEqual(list(db[k]), list(letters))
            for entry in db[k].values():
                p, x, y, width, height = entry[:5]
                self.assertEqual((width, height), (w, h))
                self.assertLess(p, PAGES)
                self.assertLessEqual(x + w, 1024)
                self.assertLessEqual(y + h, INLINE_TOP)
        for bad in (dict(sets, dialogue="红美铃"), dict(sets, caption="六雾雨"), {}):
            with self.assertRaises(ValueError):
                cells(bad)
        with self.assertRaises(ValueError):
            cells(dict.fromkeys(FORMS, "".join(map(chr, range(10000)))))

    def test_keep_controls_and_speaker_context(self):
        source = [("a", [r"文\n話"] * 515), ("b", [r"文\n話"])]
        lines = {"a": [r"甲\n乙"] * 515, "b": [r"丙\n丁"]}
        with patch("zh_hans.original_lines", return_value=source):
            mapped = map_dialogue(None, lines)
            self.assertNotEqual(mapped["a"], mapped["b"])
            with self.assertRaisesRegex(ValueError, "controls"):
                map_dialogue(None, dict(lines, b=[r"丙\c[RED]\n丁"]))
            with self.assertRaisesRegex(ValueError, "controls"):
                map_dialogue(None, dict(lines, b=["丙丁"]))
            lines["a"][1] = r"别\n字"
            with self.assertRaisesRegex(ValueError, "conflicting"):
                map_dialogue(None, lines)

    def test_latin_and_numbers_do_not_change_counter_cells(self):
        atlas = {24: {chr(code): [-1, 0, 0, 19, 32, 9, 3] for code in range(33, 127)}}
        letters = latin_cells(atlas)
        for pair in letters.values():
            for p, x, y, w, h, _, _ in pair:
                self.assertLess(p, PAGES)
                self.assertLessEqual(x + w, 1024)
                self.assertGreaterEqual(y, INLINE_TOP)
                self.assertLessEqual(y + h, 1024)
        text = "甲400年\nBGM"
        han = [1, 20, HEIGHT, 20, 21, 2, 1]
        newline = [-1, -2, -2, 0, 32, 0, 0]
        line = [newline if c == "\n" else atlas[24].get(c, han) for c in text]
        prose(text, line, letters, -2)
        self.assertIs(line[5], newline)
        self.assertEqual(han[5], 2)
        self.assertEqual(atlas[24]["4"][5], 9)
        self.assertEqual(line[1][:5], letters["4"][0][:5])
        self.assertTrue(all(line[i][0] != -1 for i in (1, 2, 3, 6, 7, 8)))

    def test_pinned_tables(self):
        sources = load(SOURCE / "snapshot.json")
        self.assertEqual(len(sources), 36)
        self.assertEqual(set(thbwiki.SCRIPTS), set(STAGES) | {"5"})
        self.assertEqual(len(thbwiki.BOSSES), 16)
        self.assertEqual(
            len({key for value in thbwiki.SCRIPTS.values() for key in value.split()}),
            39,
        )
        self.assertEqual(len(thbwiki.ENTRIES) + len(thbwiki.BOSSES), 27)
        self.assertEqual(len(load(SOURCE / "epithets.json")), 9)
        for value in sources.values():
            self.assertRegex(value, "^[0-9a-f]{64}$")
        for marks in load(SOURCE / "breaks.json").values():
            self.assertEqual(marks, sorted(set(marks)))
            self.assertLessEqual(len(marks), 3)

    def test_pinned_download_and_crlf(self):
        page = "测试\n".encode()
        checksum = hashlib.sha256(page).hexdigest()
        name = "设定与剧情-共有"
        names = {name: checksum}
        with patch("thbwiki.load", return_value=names):
            with patch("thbwiki.urlopen", return_value=io.BytesIO(page)) as get:
                result = thbwiki.read_pages(None)
                url = get.call_args.args[0]
                self.assertTrue(
                    url.startswith(
                        "https://raw.githubusercontent.com/Delsin-Yu/THBWiki-Markdown/"
                    )
                )
                self.assertIn(thbwiki.REVISION + "/sources/", url)
                self.assertTrue(url.isascii())
                self.assertEqual(result, {name: page.decode()})
            with (
                tempfile.TemporaryDirectory() as root,
                patch("thbwiki.urlopen") as offline,
            ):
                src = Path(root) / "sources"
                src.mkdir()
                path = src / thbwiki.filename(name)
                path.write_bytes(page.replace(b"\n", b"\r\n"))
                self.assertEqual(thbwiki.read_pages(Path(root)), result)
                path.write_bytes(page + b"extra")
                with self.assertRaisesRegex(ValueError, "Expected THBWiki"):
                    thbwiki.read_pages(src)
                offline.assert_not_called()

    def test_source_failures_never_create_output(self):
        with tempfile.TemporaryDirectory() as folder:
            base = Path(folder)
            output = base / "result"
            archive = base / "game.zip"
            archive.write_bytes(b"invalid")
            with patch("thbwiki.urlopen") as download:
                with self.assertRaisesRegex(ValueError, "Unexpected input"):
                    thbwiki.generate(archive, None, output)
                download.assert_not_called()
                self.assertFalse(output.exists())
            with (
                patch("thbwiki.verified", return_value=archive),
                patch("thbwiki.load", return_value={"@橙": "0" * 64}),
            ):
                with (
                    patch("thbwiki.urlopen", return_value=io.BytesIO(b"changed")),
                    self.assertRaisesRegex(ValueError, "Expected THBWiki"),
                ):
                    thbwiki.generate(archive, None, output)
                with (
                    patch("thbwiki.urlopen", side_effect=OSError("offline")),
                    self.assertRaisesRegex(OSError, "local snapshot"),
                ):
                    thbwiki.generate(archive, None, output)
            self.assertFalse(output.exists())

    def test_source_markup_and_layout(self):
        page = (
            '<tr class="tt-content" id="Scene-1"><td>名</td>'
            "<td>文<br>字</td><td>甲&amp;乙<br>丙[^cite_note-1]</td></tr>"
        )
        self.assertEqual(
            list(thbwiki.rows(page)),
            [("Scene-1", "tt-content", ["名", "文\n字", "甲&乙\n丙"])],
        )
        self.assertEqual(thbwiki.fit("「甲乙\n丙」", [2]), "「甲\n　乙丙」")
        with self.assertRaises(ValueError):
            thbwiki.fit("甲，乙", [1])
        with tempfile.TemporaryDirectory() as folder:
            p = Path(folder) / "a.json"
            p.write_text('{"01":"a","01":"b"}', encoding="utf8")
            with self.assertRaisesRegex(ValueError, "duplicate"):
                load(p)


if __name__ == "__main__":
    unittest.main()
