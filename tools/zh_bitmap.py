"""Generate CTC Simplified Chinese bitmap pages and stage headings."""

import argparse
import io
import json
import shutil
import sys
import tempfile
from pathlib import Path
from zipfile import ZipFile

sys.path.insert(0, str(Path(__file__).resolve().parent))

from inputs import JAPANESE, verified
from PIL import Image, ImageChops, ImageDraw, ImageFilter
from ukai import JAPANESE_SIGNS, Lettering, download_font, glyph, strengthen_rim
from zh_hans import (
    FAMILY,
    FORMAT,
    PAGES,
    ROOT,
    STAGES,
    TEXT,
    TITLE_FACE,
    cells,
    charset,
    check_sources,
    copy_font_sources,
    digest,
    fontdb,
    latin_cells,
    load,
    map_dialogue,
    script,
    slots,
    track_cells,
    translations,
)
from zh_headings import SAMPLE, Headings
from zh_layout import prepare


def restore_initial(image, original, tip):
    # All stages use the same flourish. PH exposes its complete alpha ramp.
    # Recover its tint from the last fully visible curve on this stage.
    edge = original.getpixel((35, 129))
    base = original.getpixel((35, 106))

    def coverage(a):
        return 255 * (a - base[3]) / (a * (255 - base[3]))

    rgb = [round(b + (p - b) / coverage(edge[3])) for p, b in zip(edge[:3], base[:3])]
    for j in range(tip.height):
        for i in range(tip.width):
            alpha = tip.getpixel((i, j))
            if alpha <= base[3]:
                continue
            pos = 37 + i, 129 + j
            bg = original.getpixel((37 + i, 106))
            ink = tuple(
                round(b + (c - b) * coverage(alpha)) for b, c in zip(bg, rgb)
            ) + (alpha,)
            old = original.getpixel(pos)
            if old[3] == alpha and max(abs(a - b) for a, b in zip(old, ink)) <= 2:
                ink = old
            image.putpixel(pos, ink)


def restore_ph(image, original):
    # The h, A and P ascenders cross the lower rows of the Japanese glow.
    # Preserve their ink and reconstruct just the white rim at the overlap.
    bounds = (37, 140, 201, 162)
    part = original.crop(bounds)
    strokes = Image.new("L", part.size)
    for l, t, r in (
        (46, 150, 60),
        (74, 147, 96),
        (118, 154, 143),
        (154, 147, 171),
        (171, 149, 178),
        (191, 154, 201),
    ):
        for x in range(l, r):
            for y in range(t, 162):
                xy = x - 37, y - 140
                red, green, _, a = part.getpixel(xy)
                if a > 100 and (red < 176 or (red < 241 and red - green < 30)):
                    strokes.putpixel(xy, 255)
    halo = strokes.filter(ImageFilter.GaussianBlur(1.5)).point(
        lambda a: 255 if a > 13 else 0
    )
    halo = halo.filter(ImageFilter.GaussianBlur(1.04)).point(
        lambda a: min(255, int(a * 1.19))
    )
    white = Image.new("RGBA", part.size, "white")
    white.putalpha(halo)
    patch = image.crop(bounds)
    patch.alpha_composite(white)
    ink = strokes.filter(ImageFilter.MaxFilter(3))
    patch.paste(part, (0, 0), ink)
    # The t sits below a clean gap, including its upper-left halo.
    patch.paste(part.crop((6, 10, 17, 14)), (6, 10))
    # The lower rows are independent of the title.
    patch.paste(part.crop((0, 14, part.width, part.height)), (0, 14))
    image.paste(patch, bounds)
    return bounds, ink


def heading(base, stage, text, headings, tip):
    original = Image.open(io.BytesIO(base)).convert("RGBA")
    if original.size != (512, 512) or stage not in STAGES:
        raise ValueError(stage)
    image = original.copy()
    overlay, where = headings.title(text, stage == "ex__")
    right = 201 if stage == "ex__" else 316
    band = (37, 109, right, 154)
    strip = original.crop((37, 106, right, 107))
    image.paste(strip.resize((right - 37, 45), Image.Resampling.NEAREST), band)
    if stage == "ex__":
        subtitle, english = restore_ph(image, original)
    restore_initial(image, original, tip)
    # Leave the loop clear, tapering just the outer edge of the halo.
    guard = Image.new("L", overlay.size)
    x, y = where
    ImageDraw.Draw(guard).rectangle((0, 129 - y, 40 - x, 135 - y), fill=255)
    soft = guard.filter(ImageFilter.GaussianBlur(1.25))
    guard = ImageChops.lighter(guard, soft.point(lambda v: min(255, v * 2)))
    overlay.putalpha(
        ImageChops.multiply(overlay.getchannel("A"), ImageChops.invert(guard))
    )
    image.alpha_composite(overlay, where)
    if stage == "ex__":
        image.paste(original.crop(subtitle), subtitle, english)
    return image


def flourish(archive):
    data = archive.read("th_dnh/script/thC/IMAGE/STAGE/ex__.png")
    return (
        Image.open(io.BytesIO(data))
        .convert("RGBA")
        .getchannel("A")
        .crop((37, 129, 41, 136))
    )


def original_signs(archive, tables):
    # The ten Japanese-only code points and the note are present on the
    # original sheets. Never substitute a system font for a missing glyph.
    sheets = {}
    signs = {}
    for c in JAPANESE_SIGNS:
        n, x, y, w, h, _, _ = tables[c]
        if n not in sheets:
            path = f"th_dnh/lib/THCCL/IMAGE/FONT/Sjis16_{n + 1}.png"
            sheets[n] = Image.open(io.BytesIO(archive.read(path))).convert("RGBA")
        signs[c] = sheets[n].crop((x, y, x + w, y + h))
    return signs


def latin_letter(tile, style):
    title = style == "title"
    alpha = tile.getchannel("A")
    ink = ImageChops.multiply(tile.getchannel("R"), alpha)
    ink = ink.point(lambda t: round(255 * (t / 255) ** 1.38))
    ink = ink.filter(
        ImageFilter.UnsharpMask(radius=0.7, percent=43 if title else 51, threshold=4)
    )
    halo = Image.blend(
        ink.filter(ImageFilter.MaxFilter(3)), alpha, 0.22 if title else 0.15
    )
    shape = Image.new("RGBA", tile.size, (8, 8, 10))
    shape.putalpha(halo.point(lambda t: round(t * 0.965)))
    fill = Image.new("RGBA", tile.size, "white")
    fill.putalpha(ink)
    shape.alpha_composite(fill)
    amount = {"title": 0.45, "prose": 0.58, "dialogue": 0.60}[style]
    return strengthen_rim(shape, tile, amount)


def generate(original, font, destination, source):
    jp = verified(original, JAPANESE)
    if destination.exists() or destination.is_symlink():
        raise ValueError(f"Choose a new directory: {destination}")
    face = Lettering(font)
    sets = charset(source, ROOT / "src")
    titles = load(source / "stages.json")
    if titles.keys() != set(STAGES):
        raise ValueError("Expected 16 stage titles. Stage 5 uses the Japanese image.")
    face.check(set(sets["normal"]) - JAPANESE_SIGNS)
    headings = Headings(titles)
    destination.parent.mkdir(parents=True, exist_ok=True)
    with (
        tempfile.TemporaryDirectory(dir=destination.parent, prefix=".bitmaps-") as tmp,
        ZipFile(jp) as archive,
    ):
        output = Path(tmp) / "pack"
        art = output / "art"
        text = output / "text"
        art.mkdir(parents=True)
        text.mkdir()
        for name in TEXT:
            shutil.copyfile(source / (name + ".json"), text / (name + ".json"))
        labels, scripts = translations(text)
        check_sources(text, labels, scripts)
        map_dialogue(archive, scripts)
        pages = [
            Image.new("RGBA", (1024, 1024), (255, 255, 255, 0)) for _ in range(PAGES)
        ]
        fontdb_jp = fontdb(script(archive, "lib/THCCL/Font.dnh"))
        signs = original_signs(archive, fontdb_jp)
        for style, char, (page, x, y, w, h, _, _) in slots(sets):
            cell = (
                signs[char].resize((w, h), SAMPLE)
                if char in signs
                else glyph(face, char, style, w, h)
            )
            if not char.isspace() and not cell.getbbox():
                raise ValueError(f"Missing {style} cell {char!r}")
            pages[page].paste(cell, (x, y))
        latin = Image.open(
            io.BytesIO(archive.read("th_dnh/lib/THCCL/IMAGE/FONT/Font.png"))
        ).convert("RGBA")
        track = track_cells(fontdb_jp)
        for char, variants in latin_cells(fontdb_jp).items():
            if char.isspace():
                continue
            _, l, t, w, h, _, _ = fontdb_jp[24][char]
            tile = latin.crop((l, t, l + w - 5, t + h))
            page, x, y, *_ = track[char]
            pages[page].paste(
                latin_letter(tile, "title") if char.isalpha() else tile, (x, y)
            )
            for style, (page, x, y, width, height, _, _) in zip(
                ("prose", "dialogue"), variants, strict=True
            ):
                inline = tile.resize((width - 1, height), SAMPLE)
                if char.isalpha():
                    inline = latin_letter(inline, style)
                pages[page].paste(inline, (x + 1, y))
        for i, page in enumerate(pages, 1):
            page.save(art / f"gbk16_{i}.png")
        tip = flourish(archive)
        for stage in STAGES:
            base = archive.read(f"th_dnh/script/thC/IMAGE/STAGE/{stage}.png")
            heading(base, stage, titles[stage], headings, tip).save(
                art / f"stage_{stage}.png"
            )
        sources = load(text / "sources.json")["rows"]
        spacing = prepare(
            archive, fontdb_jp, cells(sets), pages, labels, scripts, sources
        )
        (output / "spacing.json").write_text(
            json.dumps(spacing, ensure_ascii=False, separators=(",", ":")) + "\n",
            encoding="utf8",
            newline="\n",
        )
        record = {
            "format": FORMAT,
            "base": JAPANESE,
            "family": FAMILY,
            "headings": TITLE_FACE,
            "characters": sets,
            "files": {
                p.relative_to(output).as_posix(): digest(p)
                for p in sorted(output.rglob("*"))
                if p.is_file()
            },
        }
        (output / "index.json").write_text(
            json.dumps(record, ensure_ascii=False, indent=2) + "\n",
            encoding="utf8",
            newline="\n",
        )
        shutil.copyfile(ROOT / "THIRD_PARTY.md", output / "THIRD_PARTY.md")
        licenses = output / "licenses"
        licenses.mkdir()
        copy_font_sources(licenses)
        output.rename(destination)
    print(FAMILY, {k: len(v) for k, v in sets.items()}, len(titles), "titles")


if __name__ == "__main__":
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument("original", type=Path)
    parser.add_argument("--text", type=Path, required=True)
    source = parser.add_mutually_exclusive_group(required=True)
    source.add_argument(
        "--font", type=Path, help="Local AR PL UKai 0.2.20080216 ukai.ttc"
    )
    source.add_argument(
        "--fetch",
        action="store_true",
        help="Download and verify AR PL UKai 0.2.20080216",
    )
    parser.add_argument("--output", required=True, type=Path)
    args = parser.parse_args()
    if args.output.exists() or args.output.is_symlink():
        parser.error(f"Choose a new directory: {args.output}")
    if args.fetch:
        with tempfile.TemporaryDirectory(prefix="ctc-ink-") as folder:
            font = download_font(Path(folder) / "ukai.ttc")
            generate(args.original, font, args.output, args.text)
    else:
        generate(args.original, args.font, args.output, args.text)
