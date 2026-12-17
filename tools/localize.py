"""Import presentation data from the optional Chinese archive."""

import argparse
import struct
import sys
import tempfile
from pathlib import Path
from zipfile import ZipFile

sys.path.insert(0, str(Path(__file__).resolve().parent))
from game_data import common_data, font_gaps, glyph_position, literals, write_lua
from inputs import CHINESE, JAPANESE, RUNTIME_MODULES, verified


def raw(translation, name):
    return translation.read("thc-cn/" + name)


def text(translation, name):
    return raw(translation, name).decode("gb18030").replace("\r", "")


def dialogue(original, translation):
    # Match literals within their script. Short replies can differ by speaker.
    lines = {}
    count = 0
    available = set(translation.namelist())
    for path in sorted(original.namelist()):
        if not path.startswith(("th_dnh/script/thC/", "th_dnh/player/THC_MARISA/")):
            continue
        rel = path.removeprefix("th_dnh/")
        if not rel.endswith(".dnh") or "thc-cn/" + rel not in available:
            continue
        ja = literals(original.read(path).decode("cp932", "replace"))
        zh = literals(text(translation, rel))
        assert len(ja) == len(zh), rel
        for source, target in zip(ja, zh):
            if source == target:
                continue
            script = lines.setdefault(rel.lower(), {})
            assert script.get(source, target) == target, (rel, source)
            script[source] = target
            count += 1
    assert count == 505 and len(lines) == 43, (count, len(lines))
    return lines, count


def font_lookup(translation):
    gaps = font_gaps(text(translation, "lib/THCCL/Font.dnh"))

    def cell(char):
        code = int.from_bytes(char.encode("gbk"), "big")
        sheet, x, y = glyph_position(code, gaps)
        assert 0 <= sheet < 9, (char, sheet)
        return [sheet, x, y, 20, 21, 2, 1]

    return cell


def glyphs(src, lines, cell):
    chars = {ch for script in lines.values() for line in script.values() for ch in line}
    for module in RUNTIME_MODULES:
        chars.update((src / f"{module}.lua").read_text(encoding="utf-8"))
    return {ch: cell(ch) for ch in sorted(chars) if not ch.isascii()}


def cache(translation, name):
    data = raw(translation, f"script/thC/DATA/TTH_{name}.DAT")
    values = common_data(data, encoding="gb18030", max_depth=8)
    assert values.keys() == {"TEX_TEXT_CACHE"}
    table = values["TEX_TEXT_CACHE"]
    for row in table:
        assert len(row) == 7 and len(set(map(len, row))) == 1
        assert all(-1 <= sheet <= 8 for sheet in row[0])
    return table


def write_tables(translation, output, cell):
    # Spell 249 repeats a prefix in the translation.
    repeated = [cell(c) for c in "妖符「四法剑「"]
    old, new = cell("霧")[:3], cell("雾")
    for name in ("MENU", "ED", "SPELL", "EXPH", "KOUMA", "EIYA", "KAEI", "LOTUS"):
        table = cache(translation, name)
        if name == "MENU":
            for i, label in [(4, "自称普通的魔法使"), (5, "长按数秒跳过")]:
                table[i] = [list(axis) for axis in zip(*(cell(c) for c in label))]
        for row in table:
            if len(row[0]) >= len(repeated) and all(
                [axis[i] for axis in row] == glyph for i, glyph in enumerate(repeated)
            ):
                for axis in row:
                    del axis[:3]
            for i, sheet in enumerate(row[0]):
                if sheet >= 0 and [int(axis[i]) for axis in row[:3]] == old:
                    for axis, value in zip(row, new):
                        axis[i] = value
        # Use the practice titles for Dolls' War and Missing power.
        if name == "MENU":
            titles = table[763 : 763 + 388]
        elif name == "SPELL":
            for spell in (218, 219, 346):
                table[669 + spell - 1] = titles[spell - 1]
        elif name == "EXPH":
            table[604] = titles[345]
        write_lua(output / f"tth_{name.lower()}.lua", {"TEX_TEXT_CACHE": table}, multiline=True)


def copy_textures(original, translation, art):
    media = {}

    def add(source, name):
        data = raw(translation, source)
        assert data[:8] == b"\x89PNG\r\n\x1a\n" and len(data) < 4_000_000
        (art / name).write_bytes(data)
        media["art/zh/" + name] = struct.unpack_from(">II", data, 16)

    for i in range(1, 10):
        name = f"gbk16_{i}.png"
        add("lib/THCCL/IMAGE/FONT/" + name, name)
    for stage in ["1a", "1b", "1c", "1d", "2a", "2b", "2c", "2d", "3a", "3b", "3c", "3d", "4", "5", "6", "ex", "ex__"]:
        source = f"script/thC/IMAGE/STAGE/{stage}.png"
        if "thc-cn/" + source not in translation.namelist():
            continue
        if translation.getinfo("thc-cn/" + source).CRC != original.getinfo("th_dnh/" + source).CRC:
            add(source, f"stage_{stage}.png")
    return media


def import_language(root, original, translation):
    src, art = root / "src", root / "art"
    if not (src / "compiled/packages.lua").is_file():
        raise SystemExit("Build the Japanese scripts before importing text.")
    if (src / "zh").exists() or (art / "zh").exists():
        raise SystemExit("Refusing to replace an existing localization.")
    with tempfile.TemporaryDirectory(prefix=".ctc-zh-", dir=root) as tmp:
        output = Path(tmp) / "scripts"
        images = Path(tmp) / "images"
        output.mkdir()
        images.mkdir()
        lines, count = dialogue(original, translation)
        cell = font_lookup(translation)
        write_tables(translation, output, cell)
        chars = glyphs(src, lines, cell)
        media = copy_textures(original, translation, images)
        for name, table in (("lines", lines), ("font", chars), ("media", media)):
            write_lua(output / f"{name}.lua", table, multiline=True)
        art.mkdir(exist_ok=True)
        images.rename(art / "zh")
        output.rename(src / "zh")
    print(
        "Text lines",
        count,
        "files",
        len(lines),
        "dynamic glyphs",
        len(chars),
        "textures",
        len(media),
    )


def main():
    if not __debug__:
        raise SystemExit("This importer requires Python assertions (omit -O).")
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument("original", type=Path)
    parser.add_argument("translation", type=Path)
    parser.add_argument("--output", type=Path, required=True)
    args = parser.parse_args()
    jp = verified(args.original, JAPANESE)
    cn = verified(args.translation, CHINESE)
    with ZipFile(jp) as original, ZipFile(cn) as translation:
        import_language(args.output.resolve(), original, translation)


if __name__ == "__main__":
    main()
