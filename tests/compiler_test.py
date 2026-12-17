"""CLI and data-loader failure cases. No game archive is needed."""

from pathlib import Path
import subprocess
import sys
import tempfile
import unittest

ROOT = Path(__file__).resolve().parents[1]


class CompilerTest(unittest.TestCase):
    def setUp(self):
        tmp = tempfile.TemporaryDirectory()
        self.addCleanup(tmp.cleanup)
        self.t = Path(tmp.name)
        self.src = self.t / "src"
        self.lib = self.src / "lib"
        self.lib.mkdir(parents=True)
        self.out = self.t / "out"
        (self.lib / "ok.dnh").write_text("let ok = 1;", encoding="utf-8")

    def compile(self):
        return subprocess.run(
            [sys.executable, "-B", str(ROOT / "tools/compiler.py"), str(self.src), str(self.out)],
            cwd=self.t,
            capture_output=True,
            text=True,
            timeout=10,
        )

    def test_invalid_script_never_publishes_valid_prefix(self):
        (self.lib / "wrong.dnh").write_text("let broken = ;", encoding="utf-8")
        result = self.compile()
        self.assertNotEqual(result.returncode, 0)
        self.assertIn("lib/wrong.dnh:1", result.stderr)
        self.assertFalse(self.out.exists())
        self.out.mkdir()
        (self.out / "prior").write_bytes(b"keep")
        self.assertNotEqual(self.compile().returncode, 0)
        self.assertEqual([p.name for p in self.out.iterdir()], ["prior"])
        self.assertEqual((self.out / "prior").read_bytes(), b"keep")

    def test_malformed_tokens_are_reported_with_locations(self):
        # The lexer also returns unmatched punctuation as single tokens.
        # None of those tokens may be emitted as a name, number or string.
        cases = [
            "let = 1;",
            "let 123 = 1;",
            'let title = "unterminated',
            "let x = ..;",
            "function f(let 1) {}",
            "#include_function",
            "1 = 2;",
            "42;",
        ]
        for i, script in enumerate(cases):
            with self.subTest(script=script):
                self.out = self.t / f"out-{i}"
                (self.lib / "wrong.dnh").write_text("// test\n" + script, encoding="utf-8")
                result = self.compile()
                self.assertNotEqual(result.returncode, 0)
                self.assertIn("lib/wrong.dnh:2", result.stderr)
                self.assertNotIn("Traceback", result.stderr)
                self.assertFalse(self.out.exists())

    def test_late_generation_error_does_not_publish_units(self):
        # The enemy unit is generated before the sequence validates its initial life.
        (self.lib / "ok.dnh").write_text("script_enemy_main { SetLife(0); }", encoding="utf-8")
        (self.lib / "seq.dnh").write_text("#ScriptPath[lib/ok.dnh]", encoding="utf-8")
        self.out.mkdir()
        result = self.compile()
        self.assertNotEqual(result.returncode, 0)
        self.assertIn("starting life in lib/ok.dnh", result.stderr)
        self.assertEqual(list(self.out.iterdir()), [])
        self.assertEqual(list(self.t.glob(".compile-*")), [])

    def test_valid_input_and_stable_order(self):
        (self.lib / "Z.dnh").write_text("let marker = 2;", encoding="utf-8")
        self.out.mkdir()
        result = self.compile()
        self.assertEqual(result.returncode, 0, result.stderr)
        self.assertIn("lib/Z.dnh", (self.out / "u0001.lua").read_text(encoding="utf-8"))
        self.assertTrue((self.out / "u0002.lua").exists())
        self.assertTrue((self.out / "packages.lua").exists())

    def test_empty_input(self):
        (self.lib / "ok.dnh").unlink()
        self.assertNotEqual(self.compile().returncode, 0)
        self.assertFalse(self.out.exists())

    def test_unrecognized_archives_and_existing_builds(self):
        wrong = self.t / "input.zip"
        wrong.write_bytes(b"not the CTC archive")
        options = [
            sys.executable,
            "-B",
            str(ROOT / "tools/build.py"),
            str(wrong),
            "--output",
            str(self.out),
        ]
        result = subprocess.run(options, cwd=self.t, capture_output=True, text=True, timeout=10)
        self.assertNotEqual(result.returncode, 0)
        self.assertIn("SHA-256", result.stderr)
        self.assertFalse(self.out.exists())
        self.out.mkdir()
        (self.out / "save").mkdir()
        save = self.out / "save/records.dat"
        save.write_bytes(b"keep")
        result = subprocess.run(options, cwd=self.t, capture_output=True, text=True, timeout=10)
        self.assertNotEqual(result.returncode, 0)
        self.assertIn("Output already exists", result.stderr)
        self.assertEqual(save.read_bytes(), b"keep")


if __name__ == "__main__":
    unittest.main()
