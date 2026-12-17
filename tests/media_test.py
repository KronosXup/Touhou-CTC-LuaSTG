"""Check the built-in media list without a game installation."""

import re
import struct
import sys
import unittest
import zlib
from pathlib import Path

ROOT = Path(__file__).resolve().parents[1]
sys.path.insert(0, str(ROOT / "tools"))

from inputs import RUNTIME_MODULES
from prepare import BUILTIN_MEDIA, builtins


def archive(names):
    keys = [(key + "\0").encode("cp932") for key in names]
    offset = 14 + sum(12 + len(key) for key in keys)
    index = bytearray(10) + struct.pack("<I", len(keys))
    payload = bytearray()
    for key in keys:
        raw = key.lower()
        data = b"COMPRESS_ZIP\0" + struct.pack("<I", len(raw)) + zlib.compress(raw)
        if key == b"unused.png\0":
            data = b"unreadable"
        index.extend(struct.pack("<I", len(key)) + key)
        index.extend(struct.pack("<II", offset + len(payload), len(data)))
        payload.extend(data)
    return bytes(index + payload)


class BuiltinMedia(unittest.TestCase):
    def test_only_runtime_references(self):
        used = set()
        for module in RUNTIME_MODULES:
            code = (ROOT / "src" / (module + ".lua")).read_text(encoding="utf8")
            used.update(re.findall(r"""['"]builtin/([^'"]+\.(?:png|wav))['"]""", code))
        self.assertEqual(used, BUILTIN_MEDIA)

    def test_skip_unused_before_decompressing(self):
        names = ["unused.png", "Unused.wav", "extra.txt"] + sorted(BUILTIN_MEDIA)
        names[-1] = names[-1].upper()
        data = builtins(archive(names))
        self.assertEqual(len(data), 10)
        self.assertEqual(list(data), ["builtin/" + k for k in sorted(BUILTIN_MEDIA)])
        self.assertEqual(data["builtin/shot.png"], b"shot.png\0")

    def test_missing_or_duplicate_entries(self):
        with self.assertRaisesRegex(ValueError, "Missing.*system.png"):
            builtins(archive(BUILTIN_MEDIA - {"system.png"}))
        with self.assertRaisesRegex(ValueError, "Invalid.*shot.png"):
            builtins(archive([*BUILTIN_MEDIA, "Shot.PNG"]))


if __name__ == "__main__":
    unittest.main()
