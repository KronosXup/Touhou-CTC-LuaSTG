"""Compile independent Simplified Chinese resources against an original 2.01 archive."""

import argparse
import hashlib
import json
import re
import shutil
import struct
import sys
from pathlib import Path
from zipfile import ZipFile

sys.path.insert(0, str(Path(__file__).resolve().parent))

from game_data import common_data, literals, write_lua
from inputs import JAPANESE, RUNTIME_MODULES, verified
from prepare import fontdb, script

ROOT = Path(__file__).resolve().parents[1]
SOURCE = ROOT / "locales/zh-Hans"
TABLES = ("MENU", "ED", "SPELL", "KOUMA", "EIYA", "KAEI", "LOTUS", "EXPH")
STAGES = (*[f"{n}{r}" for n in "123" for r in "abcd"], "4", "6", "ex", "ex__")
CONTROLS = re.compile(r"\\c\[[^\]]+\]|\\n")
FAMILY = "CTC Hans UKai"
TITLE_FACE = "CTC Li Study"
FORMAT = "ctc-zh-4"
PREVIOUS = "ctc-zh-3"
TEXT = ("labels", "dialogue", "spells", "stages", "ships", "sources")
PAGES = 9
INLINE_TOP = 800
COLUMNS = 51
HEIGHT = 21
WIDTH = 20
FORMS = {"normal": (20, 21), "dialogue": (18, 19), "caption": (16, 16)}
# A music-note icon from the Japanese sheet, shared by every language.
NOTE = "♪"


def load(path):
    def unique(pairs):
        result = dict(pairs)
        if len(result) != len(pairs):
            raise ValueError(f"{path.name}: duplicate key")
        return result

    return json.loads(path.read_text(encoding="utf-8"), object_pairs_hook=unique)


def original_lines(archive):
    for name in sorted(archive.namelist()):
        if not name.startswith(("th_dnh/script/thC/", "th_dnh/player/THC_MARISA/")):
            continue
        rel = name.removeprefix("th_dnh/")
        if not rel.endswith(".dnh") or rel.lower() in (
            "script/thc/test_01.dnh",
            "player/thc_marisa/include/player.dnh",
        ):
            continue
        keys = literals(script(archive, rel))
        if keys:
            yield rel.lower(), keys


def map_dialogue(archive, translations):
    result = {}
    count = 0
    for path, keys in original_lines(archive):
        values = translations.get(path, [])
        if len(values) != len(keys):
            raise ValueError(f"{path}: expected {len(keys)} lines, got {len(values)}")
        lines = {}
        for i, (jp, zh) in enumerate(zip(keys, values), 1):
            if (
                not zh.strip()
                or "\ufffd" in zh
                or CONTROLS.findall(jp) != CONTROLS.findall(zh)
            ):
                raise ValueError(f"{path}:{i}: missing text or changed controls")
            if lines.setdefault(jp, zh) != zh:
                raise ValueError(f"{path}:{i}: conflicting repeated line")
            count += 1
        result[path] = lines
    if result.keys() != translations.keys() or count != 516:
        raise ValueError("Unexpected CTC dialogue inventory")
    return result


def translations(source):
    labels = load(source / "labels.json")
    spells = load(source / "spells.json")
    if set(spells) != {f"{n:03d}" for n in range(1, 389)}:
        raise ValueError("Expected 388 spell cards")
    if labels.keys() != set(TABLES) - {"SPELL"}:
        raise ValueError("Incomplete text tables")
    for i, card in spells.items():
        number = int(i)
        labels["MENU"][str(762 + number)] = card["name"]
        labels["MENU"][str(1188 + number)] = card["comment"]
    for table, rows in labels.items():
        for index, value in rows.items():
            if not value.strip() or "\ufffd" in value:
                raise ValueError(f"{table}[{index}]: untranslated")
    return labels, load(source / "dialogue.json")


def check_sources(source, labels, scripts):
    references = load(source / "sources.json")["rows"]
    expected = {f"{p}/{i}" for p, values in scripts.items() for i in range(len(values))}
    expected.update(f"spell/{i:03d}" for i in range(1, 389))
    expected.update(f"stage/{stage}" for stage in STAGES)
    expected.update(f"ship/{i}" for i in range(1, 5))
    for table, rows in labels.items():
        for index in rows:
            if table == "MENU" and (
                int(index) < 501
                or 539 <= int(index) < 707
                or int(index) in (739, 753)
                or 763 <= int(index) < 1151
                or int(index) >= 1189
            ):
                continue
            if table == "ED" and int(index) < 565:
                continue
            expected.add(f"{table}/{index}")
    if set(references) != expected or not all(references.values()):
        raise ValueError("Missing or unused THBWiki references")


def charset(source, src):
    labels, scripts = translations(source)
    chars = {c for lines in scripts.values() for s in lines for c in s}
    for rows in labels.values():
        for value in rows.values():
            chars.update(value)
    ships = load(source / "ships.json")
    if len(ships) != 4 or any(len(row) != 4 for row in ships):
        raise ValueError("Missing player text")
    for row in ships:
        for value in row:
            chars.update(value)
    for name in RUNTIME_MODULES:
        # Preserve the order of the ctc-zh-4 slots. The comparison bound
        # and the kana used only by the Japanese menu need no Chinese cell.
        ui = (src / f"{name}.lua").read_text(encoding="utf-8")
        chars.update(set(ui) - {"\u9fff", "ペ"})
    # The title, name and dialogue can quote one another.
    inventory = "".join(sorted(c for c in chars if not c.isascii()))
    return dict.fromkeys(FORMS, inventory)


def slots(sets):
    if (
        sets.keys() != FORMS.keys()
        or len(set(sets.values())) != 1
        or not sets["normal"]
        or len(set(sets["normal"])) != len(sets["normal"])
    ):
        raise ValueError("Incomplete font size")
    count = sum(len(value) for value in sets.values())
    per_sheet = (count + PAGES - 1) // PAGES
    if per_sheet > COLUMNS * (INLINE_TOP // HEIGHT):
        raise ValueError("CTC atlas overflow")
    n = 0
    for style, (w, h) in FORMS.items():
        for c in sets[style]:
            sheet, slot = divmod(n, per_sheet)
            y, x = divmod(slot, COLUMNS)
            yield (
                style,
                c,
                [
                    sheet,
                    x * WIDTH,
                    y * HEIGHT,
                    w,
                    h,
                    4 if "ぁ" <= c <= "ヺ" else 3 if c == NOTE else 2,
                    1,
                ],
            )
            n += 1


def cells(sets):
    result = {style: {} for style in FORMS}
    for style, char, cell in slots(sets):
        result[style][char] = cell
    return result


def stage_music(font, glyphs, title):
    # The last word of “Fate of Sixty Years” crosses the playfield edge
    # at 24 pt. Use the original 16 pt Latin atlas only in stage tables.
    cells = []
    for c in title:
        if c.isascii():
            cells.append(font[16][c])
        else:
            cell = list(glyphs[c])
            cell[5] += 1
            cells.append(cell)
    return list(zip(*cells))


def latin_cells(font):
    # Two sizes of the original Latin atlas for prose only. UI counters and
    # unlocalized labels continue to reference the original texture.
    result = {
        " ": [
            [PAGES - 1, 0, INLINE_TOP, 9, 27, 2, 1],
            [PAGES - 1, 0, INLINE_TOP + 100, 8, 24, 2, 1],
        ]
    }
    for code in range(33, 127):
        c = chr(code)
        _, _, _, w, h, _, _ = font[24][c]
        row, col = divmod(code - 32, 32)
        result[c] = [
            [
                PAGES - 1,
                col * 26,
                INLINE_TOP + offset + row * 29,
                1 + round((w - 5) * scale),
                round(h * scale),
                2,
                1,
            ]
            for scale, offset in ((0.84, 0), (0.84 * 0.91, 100))
        ]
    return result


def track_cells(font):
    """24 pt Latin for bilingual titles. Retain the original advances."""
    result = {}
    for code in range(33, 127):
        char = chr(code)
        _, _, _, w, h, k, base = font[24][char]
        if w > 32 or h > 32:
            raise ValueError("Oversize Latin title cell")
        row, col = divmod(code - 32, 32)
        result[char] = [
            PAGES - 2,
            col * 32,
            INLINE_TOP + row * 32,
            w,
            h,
            k,
            base - int(char.isalpha()),
        ]
    return result


def bilingual_title(value, line, letters):
    if not (re.search(r"[一-鿿]", value) and re.search(r"[A-Za-z]", value)):
        return line
    result = list(line)
    for i, c in enumerate(value):
        if c not in letters:
            continue
        # src/text.lua adds four pixels when switching to the Latin sheet.
        # The mixed title now stays on Chinese sheets for both scripts.
        if i and line[i - 1][0] != -1:
            result[i - 1] = list(line[i - 1])
            result[i - 1][5] -= 4
        result[i] = letters[c]
    return result


def prose(value, line, letters, gap):
    for j, char in enumerate(value):
        if char not in letters or char.isspace():
            continue
        cell = letters[char][0].copy()
        cell[5] = 4 + gap
        if j > 0 and not value[j - 1].isascii():
            line[j - 1] = list(line[j - 1])
            line[j - 1][5] -= 1
        if j + 1 < len(line) and not value[j + 1].isascii():
            cell[5] -= 1
        line[j] = cell


def table_rows(archive, font, labels, glyphs):
    shared = {}
    letters = latin_cells(font)
    tracks = track_cells(font)
    for name in TABLES:
        data = archive.read(f"th_dnh/script/thC/DATA/TTH_{name}.DAT")
        rows = common_data(data)["TEX_TEXT_CACHE"]
        local = labels.get(name, {})
        used = set()
        for index, original in enumerate(rows):
            key = tuple(map(tuple, original))
            if str(index) in local:
                value = local[str(index)]
                used.add(str(index))
            elif key in shared:
                rows[index] = shared[key]
                continue
            elif not any(page >= 0 for page in original[0]):
                continue
            else:
                raise ValueError(f"Unmapped Japanese text: {name}[{index}]")
            # danmaq's generator uses the 16-point Latin sheet for spell names.
            pt = 16 if name == "MENU" and 763 <= index < 1151 else 24
            for page, height in zip(original[0], original[4]):
                if page == -1:
                    pt = {20: 12, 24: 16, 32: 24, 40: 32, 58: 48}[height]
                    break
            line = [
                font[pt][char] if char.isascii() else glyphs[char] for char in value
            ]
            if name == "MENU" and (641 <= index < 679 or 1151 <= index < 1577):
                prose(value, line, letters, -2 if index < 1189 else -1)
            rows[index] = list(zip(*line))
            if name == "MENU":
                shared[key] = (
                    stage_music(font, glyphs, value) if index == 519 else rows[index]
                )
                if 501 <= index < 539 and pt == 24:
                    rows[index] = list(zip(*bilingual_title(value, line, tracks)))
        if used != local.keys():
            raise ValueError(f"{name}: unused lines {set(local) - used}")
        yield name, rows


def digest(path):
    return hashlib.sha256(path.read_bytes()).hexdigest()


def copy_font_sources(folder):
    # Keep the font modifications with their license.
    for path in (
        ROOT / "tools/qinggu.py",
        ROOT / "tools/ukai.py",
        ROOT / "licenses/ARPHICPL.zh-CN.txt",
        SOURCE / "headings.json",
        ROOT / "licenses/MAKEMEAHANZI-COPYING.txt",
        ROOT / "licenses/ARPHICPL.TXT",
    ):
        shutil.copyfile(path, folder / path.name)


def offsets(moves, length, limit=1):
    result = {}
    for i, dx, dy in moves:
        if (
            not all(type(v) is int for v in (i, dx, dy))
            or i in result
            or not 1 <= i <= length
            or max(abs(dx), abs(dy)) > limit
        ):
            raise ValueError("Invalid glyph offset")
        result[i] = [dx, dy]
    return result


def live_spacing(data, menu):
    result = {}
    for style in ("dialogue", "name", "caption"):
        result[style] = {
            text: offsets(moves, len(text)) for text, moves in data[style].items()
        }
    sizes = {}
    for key, variants in data["practice"].items():
        index = int(key)
        if index < 0 or index >= len(menu):
            raise ValueError("Invalid practice label")
        sizes[index] = {
            int(k): offsets(moves, len(menu[index][0])) for k, moves in variants.items()
        }
    result["practice"] = sizes
    return result


def shift_cached(rows, changes):
    # Two compensating advances move a glyph without moving the next one.
    # Copy the row first, since other stages can share its original columns.
    for key, moves in changes.items():
        i = int(key)
        if not 0 <= i < len(rows):
            raise ValueError("Invalid text cache index")
        row = [list(column) for column in rows[i]]
        size = len(row[0])
        for j, (x, y) in offsets(moves, size, 3).items():
            if x:
                if j == 1 or j == size:
                    raise ValueError("Text width would change")
                row[5][j - 2] -= x
                row[5][j - 1] += x
            row[6][j - 1] += y
        rows[i] = row


def install(root, archive, resource):
    meta = load(resource / "index.json")
    if (
        meta.get("format") not in (FORMAT, PREVIOUS)
        or meta.get("base") != JAPANESE
        or meta.get("family") != FAMILY
        or meta.get("headings") != TITLE_FACE
    ):
        raise ValueError(
            "Incompatible zh-Hans directory. Regenerate with tools/zh_bitmap.py."
        )
    source = resource / "text"
    names = [f"gbk16_{i}.png" for i in range(1, PAGES + 1)]
    names += [f"stage_{k}.png" for k in STAGES]
    paths = [
        *(source / f"{k}.json" for k in TEXT),
        *(resource / "art" / f for f in names),
    ]
    if meta["format"] == FORMAT:
        paths.append(resource / "spacing.json")
    if meta["files"].keys() != {p.relative_to(resource).as_posix() for p in paths}:
        raise ValueError("Incomplete resource manifest")
    for path in paths:
        if (
            path.is_symlink()
            or digest(path) != meta["files"][path.relative_to(resource).as_posix()]
        ):
            raise ValueError(f"Invalid resource: {path.name}")
    if load(source / "stages.json").keys() != set(STAGES):
        raise ValueError("Incomplete stage titles")
    labels, scripts = translations(source)
    lines = map_dialogue(archive, scripts)
    check_sources(source, labels, scripts)
    sets = charset(source, root / "src")
    if sets != meta["characters"]:
        raise ValueError(
            "The language pack does not match the UI. Rebuild the bitmaps."
        )
    forms = cells(sets)
    font = fontdb(script(archive, "lib/THCCL/Font.dnh"))
    spacing = load(resource / "spacing.json") if meta["format"] == FORMAT else None
    out = root / "src/zh"
    images = root / "art/zh"
    if out.exists() or images.exists():
        raise ValueError("Chinese resources already installed")
    out.mkdir()
    images.mkdir()
    for name, rows in table_rows(archive, font, labels, forms["normal"]):
        if name == "MENU":
            live = live_spacing(spacing, rows) if spacing is not None else {}
            write_lua(out / "spacing.lua", live, multiline=True)
        if spacing is not None and name in ("MENU", "SPELL"):
            shift_cached(rows, spacing[name])
        write_lua(
            out / f"tth_{name.lower()}.lua", {"TEX_TEXT_CACHE": rows}, multiline=True
        )
    media = {}
    for name in names:
        asset = resource / "art" / name
        with asset.open("rb") as stream:
            head = stream.read(24)
        size = 512 if name.startswith("stage_") else 1024
        if head[:8] != b"\x89PNG\r\n\x1a\n" or struct.unpack_from(">II", head, 16) != (
            size,
            size,
        ):
            raise ValueError(f"Invalid bitmap: {name}")
        shutil.copyfile(asset, images / name)
        media[f"art/zh/{name}"] = [size, size]
    write_lua(out / "inline.lua", latin_cells(font), multiline=True)
    write_lua(out / "ships.lua", load(source / "ships.json"), multiline=True)
    static = forms.pop("normal")
    static["_forms"] = forms
    for name, value in (("media", media), ("lines", lines), ("font", static)):
        write_lua(out / f"{name}.lua", value, multiline=True)
    print(
        "Simplified Chinese:",
        len(lines),
        "scripts,",
        len(static) - 1,
        "glyphs,",
        len(media),
        "textures",
    )


def main():
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument("original", type=Path)
    parser.add_argument("resources", type=Path)
    parser.add_argument("--output", type=Path, required=True)
    args = parser.parse_args()
    with ZipFile(verified(args.original, JAPANESE)) as archive:
        install(args.output, archive, args.resources)


if __name__ == "__main__":
    main()
