"""Exercise the SCC importer with tiny original scripts and synthetic tables."""

import io
import sys
import tempfile
import unittest
from pathlib import Path
from zipfile import ZipFile

ROOT = Path(__file__).resolve().parents[1]
sys.path.insert(0, str(ROOT / "tools"))

import scc
from compiler import Transpiler

DEMO = r"""
#Title[Sample]
#Text[試験]
script_enemy_main {
    #include_function ".\INCLUDE\Boss.dnh"
    let m_aszImageFileList = [];
    let m_aszSeFileList = [];
    function onInitializeTHC(arg, level) {
        InitializeBoss();
        SetPosition(224, 96);
        SetLife(100);
        SetTimer(5);
    }
    task MainTaskTHC(arg, level) {
        SetCommonData("demo", level);
        let readBack = GetCommonData("demo");
        if (readBack != level) { RaiseError("Input data"); }
        DeleteCommonData("demo");
        if (GetCommonData("demo") != "NoData") { RaiseError("Delete"); }
        MagicCircle(false);
        SetScore(10000);
        PushCLCutInQueueEnemy(IMAGE_CL_BLACK, 5);
        __Wait(85);
        SetLife(0);
    }
    function onFinalizeTHC() { FinalizeBoss(); }
    function onDrawLoopTHC() {}
    function onBackGroundTHC() {}
}
"""


def fixture(path, version, invalid=""):
    v, prefix, codec, level, count = version
    with ZipFile(path, "w") as z:

        def add(filename, text):
            z.writestr(prefix + "script/thC/" + filename, text.encode(codec))

        add("SCC.dnh", f"#Text[Sample R{v}]")
        add("SCC/SCC_text.dnh", '[ // 389\n "Sample"\n]')
        roles = ['sCurrentDir ~ "main.dnh"']
        rows = ["[0,0,0,0,0]"] * 389
        for i in range(1, count + 1):
            name = f"SCC_Demo{i}.dnh"
            roles.append(f'sCurrentDir ~ "{name}"')
            role = 26 if i == 29 else i - 1 if i <= 20 else i
            rows.append(f"[{role},{level},{i},{i},4]")
            text = DEMO
            if i == count and v == "2.01":
                text += '\n#include_script ".\\SCC_Group.dnh"\n'
                if invalid != "missing":
                    add(
                        "SCC_Group.dnh",
                        'script_shot Sample {\n#include_function ".\\SCC_Lib.dnh"\n}',
                    )
                add("SCC_Lib.dnh", "let marker=42;")
            if i == 1 and invalid == "syntax":
                text += "let = ;"
            if not (i == 1 and invalid == "actor"):
                add(name, text)
        if invalid == "path":
            roles[1] = 'sCurrentDir ~ "../SCC_Demo1.dnh"'
        if invalid == "duplicate":
            rows[-1] = rows[-2]
        add("SCC/SCC_spell.dnh", f"let asBoss=[{','.join(roles)}];let aanSpell=[{','.join(rows)}];")
        add("INCLUDE/Boss.dnh", "let = ;")
        add("SCC_ignored.dat", "x")


class ImportTest(unittest.TestCase):
    def setUp(self):
        root = tempfile.TemporaryDirectory()
        self.addCleanup(root.cleanup)
        self.base = Transpiler({"script/thC/INCLUDE/Boss.dnh": ({}, [])})
        self.dest = Path(root.name) / "scc"

    def run_import(self, spec, invalid=""):
        stream = io.BytesIO()
        fixture(stream, spec, invalid)
        with ZipFile(stream) as z:
            scc.compile_extra(z, spec, self.base, self.dest)

    def test_both_catalogues(self):
        for spec in scc.PACKAGES.values():
            with self.subTest(version=spec[0]):
                self.dest = self.dest.parent / spec[0]
                self.run_import(spec)
                entries = (self.dest / "index.lua").read_text(encoding="utf-8")
                self.assertEqual(entries.count('["number"]'), spec[4])
                self.assertEqual("417" in entries, spec[4] == 29)
                units = (self.dest / "packages.lua").read_text(encoding="utf-8")
                self.assertIn('["script/thc/scc_demo1.dnh"]', units)
                self.assertIn('"scc.u0001"', units)
                self.assertNotIn("include/boss", units)
                if spec[4] == 29:
                    self.assertNotIn("scc_group.dnh", units)
                    self.assertIn('["Sample"]', units)
                    self.assertIn("scc_lib.dnh", units)

    def test_reject_bad_input(self):
        for cause in ("missing", "actor", "path", "duplicate", "syntax"):
            with self.subTest(cause=cause):
                with self.assertRaises((scc.Error, ValueError)):
                    self.run_import(scc.PACKAGES[scc.SCC_201], cause)
                self.assertFalse(self.dest.exists())

    def test_unknown_zip(self):
        fake = self.dest.with_suffix(".zip")
        fixture(fake, scc.PACKAGES[scc.SCC_201])
        with self.assertRaisesRegex(ValueError, "Unsupported SCC ZIP"):
            scc.build(fake, self.base, self.dest)
        self.assertFalse(self.dest.exists())


if __name__ == "__main__":
    unittest.main()
