"""Compile the F9 display layer from the checked font source and Chinese text."""

import argparse
import json
import re
import shutil
import sys
from pathlib import Path
from zipfile import ZipFile

TOOLS = Path(__file__).resolve().parent
sys.path[:0] = [str(TOOLS), str(TOOLS / "ctcfont")]
import manifest
from game_data import write_lua
from glyphs import Pack
from inputs import JAPANESE, verified
from numberpage import digits
from prepare import fontdb, script
from zh_hans import (
    FORMAT,
    SOURCE,
    cells,
    live_spacing,
    load,
    shift_cached,
    table_rows,
    translations,
)
from zh_layout import prepare

SOURCE_SHA256 = "cd5704a3194a88b6b864f01e02cf0a8abdb752bd6f62858628857f1e05995d82"
VERSION = "1.012"
REVISION = "digits-1"


def ui_labels(text, labels, dialogue):
    entries = set(load(SOURCE / "live-menu.json"))
    for key, value in labels["MENU"].items():
        i = int(key)
        use_title = i in (3, 4, 5) or 501 <= i <= 538 or 641 <= i <= 678 or 707 <= i <= 762
        if use_title and re.search("[一-鿿]", value):
            entries.add(value)
    ships = {value for row in load(text / "ships.json") for value in row}
    for path, lines in dialogue.items():
        if path.startswith("player/"):
            ships.update(lines)
    ships.update(["雾雨 魔理沙", "霧雨 魔理沙", "高速", "低速", "集中火力型"])
    entries.update(ships)
    entries.update(f"「{value}」" for value in ships)
    return dict.fromkeys(sorted(entries), True)


def fit_titles(cache, practice, corrections):
    """Apply the optically checked exceptions without changing row widths."""
    for number, sizes in corrections.items():
        i = int(number)
        row = cache[669 + i]
        if sum(dx for _, dx in sizes["spell"]):
            raise ValueError(f"Advance mismatch for card {i}")
        row[5] = list(row[5])
        for column, dx in sizes["spell"]:
            row[5][column - 1] += dx
        for scale, moves in sizes.items():
            if scale == "spell":
                continue
            entries = practice.setdefault(762 + i, {}).setdefault(int(scale), {})
            for column, dx, dy in moves:
                if not (1 <= column <= len(row[0]) and abs(dx) <= 1 and abs(dy) <= 1):
                    raise ValueError(f"Invalid position for card {i}")
                if dx or dy:
                    entries[column] = [dx, dy]
                else:
                    entries.pop(column, None)


def tables(game, archive, resources, pages):
    meta = load(resources / "index.json")
    if meta["format"] != FORMAT:
        raise ValueError("Regenerate the base pages using tools/zh_bitmap.py first")
    text = resources / "text"
    labels, dialogue = translations(text)
    forms = cells(meta["characters"])
    font = fontdb(script(archive, "lib/THCCL/Font.dnh"))
    refs = load(text / "sources.json")["rows"]
    shifts = prepare(archive, font, forms, pages, labels, dialogue, refs)
    # JSON round trips the integer indices as strings in the base compiler.
    shifts = json.loads(json.dumps(shifts, ensure_ascii=False))
    fitted = {}
    first = {"MENU": 763, "SPELL": 669}
    for name, rows in table_rows(archive, font, labels, forms["normal"]):
        if name not in first:
            continue
        if name == "MENU":
            live = live_spacing(shifts, rows)
        shift_cached(rows, shifts[name])
        # The game uses one-based indices in the Lua arrays.
        begin = first[name]
        fitted[name] = {i + 1: [list(col) for col in rows[i]] for i in range(begin, begin + 388)}
    practice = {i: v for i, v in live["practice"].items() if 763 <= i <= 1150}
    fit_titles(fitted["SPELL"], practice, load(SOURCE / "title-fit.json"))
    out = game / "src/zh"
    write_lua(out / "only_ui.lua", ui_labels(text, labels, dialogue), multiline=True)
    write_lua(out / "only_cardspace.lua", {"practice": practice})
    write_lua(out / "only_spacing.lua", {k: live[k] for k in ("name", "caption")})
    for name, rows in fitted.items():
        write_lua(out / f"only_tth_{name.lower()}.lua", {"TEX_TEXT_CACHE": rows})


def install(game, original, resources, source):
    source = verified(source, SOURCE_SHA256)
    original = verified(original, JAPANESE)
    if (game / "font").exists():
        raise ValueError("The font component is already installed")
    pack = Pack(game, source)
    if pack.titles != load(resources / "text/stages.json"):
        raise ValueError("Unexpected stage titles for this font release")
    pack.changed(pack.old)
    _, table = digits(pack.number_font)
    (game / "src/zh/numerals.lua").write_bytes(table)
    art = game / "art/zh"
    (art / "special").mkdir()
    pages = {}
    for rel, image in pack.draw(pack.old, set(), full=True):
        image.save(art / rel)
        if rel.startswith("special/"):
            pages[rel] = image
    ordered = [pages[f"special/gbk16_{n}.png"] for n in range(1, 10)]
    with ZipFile(original) as archive:
        tables(game, archive, resources, ordered)
    (game / "font").mkdir()
    shutil.copyfile(source, game / manifest.source_path(VERSION))
    info = manifest.write(game, VERSION, REVISION, manifest.SECTIONS)
    print("CTC Lishu", VERSION, REVISION, len(info["files"]), "verified files")


def main():
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument("original", type=Path)
    parser.add_argument("resources", type=Path)
    parser.add_argument("source", type=Path)
    parser.add_argument("--output", type=Path, required=True)
    args = parser.parse_args()
    install(args.output, args.original, args.resources, args.source)


if __name__ == "__main__":
    main()
