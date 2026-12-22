"""Font-pack 1 uses the existing slots and metrics in src/zh/font.lua."""

import io
import json
import re
from pathlib import Path
from zipfile import ZipFile

import manifest
import raster_core as ukai
from fontTools.pens.recordingPen import DecomposingRecordingPen
from fontTools.ttLib import TTFont
from manifest import require
from PIL import Image
from raster import Face, retain_fringe
from rim_guard import rim_coverage
from stage import STAGES, Headings, render

HERE = Path(__file__).resolve().parent
USAGE = json.loads((HERE / "usage.json").read_text(encoding="utf8"))
SECTIONS = {
    "ui": "菜单和机体",
    "names": "姓名和称号",
    "cards": "符卡名",
    "stages": "关卡标题和过场",
    "stage_music": "关内曲名",
    "dialogue": "对白",
    "ending": "结局",
    "music_room": "音乐室",
    "card_notes": "符卡说明",
}
STYLES = ("normal", "dialogue", "caption")
PUNCTUATION = set("·、「」＆（），～")
SLOTS = re.compile(r'^\["(.)"\]=\{([0-9,-]+)\},?$', re.MULTILINE)


def han(char):
    return "一" <= char <= "鿿"


class Typeface:
    def __init__(self, raw):
        self.raw = raw
        self.tt = TTFont(io.BytesIO(raw), recalcTimestamp=False)
        require("glyf" in self.tt and "fvar" not in self.tt, "请使用静态 TrueType 字库")
        self.codes = {
            chr(i): name
            for i, name in self.tt.getBestCmap().items()
            if name != ".notdef" and self.tt["glyf"][name].numberOfContours
        }
        self.shapes = self.tt.getGlyphSet()
        self.face = Face(raw)
        name = self.tt["name"].getDebugName(5) or ""
        ver = re.search(r"\d+(?:\.\d+)+", name)
        self.version = ver[0] if ver else ""

    def width(self, c):
        return self.tt["hmtx"][self.codes[c]][0]

    def shape(self, c):
        if c not in self.codes:
            return None
        name = self.codes[c]
        pen = DecomposingRecordingPen(self.shapes)
        self.shapes[name].draw(pen)
        return self.tt["hmtx"][name], pen.value


def slots(game):
    table = (game / "src/zh/font.lua").read_text(encoding="utf8")
    groups = {}
    for ch, value in SLOTS.findall(table):
        row = list(map(int, value.split(",")))
        require(len(row) == 7, "字格格式不符 " + ch)
        page, x, y, w, h = row[:5]
        require(
            0 <= page < 9 and 0 <= x < x + w <= 1024 and 0 <= y < y + h <= 1024, "字格越界 " + ch
        )
        groups.setdefault(ch, []).append((page, x, y, w, h))
    require(len(groups) == 2026, "字格总数与本版不符")
    for ch, entries in groups.items():
        require(
            len(entries) == 3 and [r[3:] for r in entries] == [(20, 21), (18, 19), (16, 16)],
            "字格不全 " + ch,
        )
    return groups


def coverage(font, reserve, flags, verbose=False):
    required = set()
    for key, name in SECTIONS.items():
        chars = set(USAGE[key])
        own = chars.intersection(font.codes)
        rest = (chars - own).intersection(reserve.codes)
        missing = chars - own - rest
        if flags[key]:
            required.update(chars)
        if verbose:
            state = "启用" if flags[key] else "中楷"
            print(f"{name}  {state}  自有 {len(own)}  原库 {len(rest)}  缺 {len(missing)}")
            if missing and verbose == "full":
                print("".join(sorted(missing)))
    return required


def compare(new, old, chars):
    require(new.tt["head"].unitsPerEm == old.tt["head"].unitsPerEm == 1024, "字库坐标系须为 1024")
    bad = {c for c in chars if c in new.codes and han(c) and new.width(c) != 1024}
    require(not bad, "汉字进宽有变 " + "".join(sorted(bad)))
    return {c for c in chars if new.shape(c) != old.shape(c)}


class Pack:
    def __init__(self, game, source=None):
        self.game = game
        if source is None:
            self.info = manifest.verify(game)
            self.archive = game / self.info["source"]
        else:
            self.info = {"sections": manifest.SECTIONS}
            self.archive = source
        self.slots = slots(game)
        with ZipFile(self.archive) as z:
            self.titles = json.loads(z.read("bitmap/stages.json"))
            require(set(self.titles) == STAGES, "关卡题名不全")
            self.number_font = (
                z.read("masters/wang-digits.ttf")
                if "masters/wang-digits.ttf" in z.namelist()
                else None
            )
            self.old = Typeface(z.read("CTCLi-Merged.ttf"))
            self.base = (
                Typeface(z.read("masters/lian-1.ttf"))
                if "masters/lian-1.ttf" in z.namelist()
                else self.old
            )
            self.older = Typeface(z.read("masters/1.012.ttf"))
            self.reserve = Typeface(z.read("masters/reserve.ttf"))
            self.classic = Typeface(z.read("masters/classic.ttf"))
            self.extension = Typeface(z.read("masters/extension.ttf"))
            self.selection = set(json.loads(z.read("masters/selection.json")))
        self.required = coverage(self.base, self.reserve, self.info["sections"])
        self.stage_chars = set("".join(self.titles.values()))
        self.usable = {c for c in self.slots if han(c)} | self.stage_chars
        require(self.required <= self.usable, "缺少字格映射")
        require(self.info["sections"] == manifest.SECTIONS, "需匹配的文字分区版本")

    def changed(self, new):
        missing = self.required.union(self.stage_chars) - new.codes.keys()
        require(not missing, "缺少已启用字符 " + "".join(sorted(missing)))
        missing = {c for c in self.usable if c in self.old.codes and c not in new.codes}
        require(not missing, "丢失当前字形 " + "".join(sorted(missing)))
        require(new.shape("镰") != self.older.shape("镰"), "检测到微收前的镰，请合入 lian-1 字稿")
        return compare(new, self.old, self.usable)

    def atlas(self, new, selected, complete):
        changed = compare(new, self.base, self.usable)
        art = self.game / "art/zh"
        pages = {}
        work = set(self.slots) if complete else selected.intersection(self.slots)
        for ch in sorted(work):
            if not han(ch) and ch not in PUNCTUATION:
                continue
            if ch in changed or ch in self.selection:
                face = new
            elif ch in self.classic.codes:
                face = self.classic
            elif ch in self.extension.codes:
                face = self.extension
            else:
                face = self.reserve
            if han(ch) and ch not in face.codes:
                continue
            for style, (p, x, y, w, h) in zip(STYLES, self.slots[ch], strict=True):
                path = "gbk16_" + str(p + 1) + ".png"
                if path not in pages:
                    with Image.open((art if complete else art / "special") / path) as image:
                        require(image.size == (1024, 1024), "字页面积异常")
                        pages[path] = image.convert("RGBA")
                page = pages[path]
                if not han(ch):
                    if style == "dialogue":
                        continue
                    cell = rim_coverage(page.crop((x, y, x + w, y + h)))
                elif face == self.reserve:
                    cell = ukai.glyph(face.face, ch, style, w, h)
                else:
                    cell = face.face.cell(ch, style, w, h)
                    if ch == "镰":
                        ref = self.older.face.cell(ch, style, w, h)
                        cell = retain_fringe(ref, cell)
                require(cell.size == (w, h) and cell.getbbox(), "字格为空 " + ch)
                page.paste(cell, (x, y))
        for name, image in pages.items():
            yield "special/" + name, image

    def plates(self, new, selected):
        wanted = self.stage_chars.intersection(selected)
        if not wanted:
            return
        overrides = compare(new, self.base, self.stage_chars)
        with ZipFile(self.game / "ctc-full.pack") as game:
            for face in [self.base, self.classic]:
                other = Headings(new.raw, new.codes)
                title = Headings(face.raw, face.codes)
                title.overrides = overrides
                title.replacement = other
                for filename, image in render(game, title, wanted, self.titles):
                    key = filename[len("stage_") : -len(".png")]
                    if bool(set(self.titles[key]) & self.selection) == (face is self.base):
                        yield filename, image

    def draw(self, font, changed, full=False):
        if full and self.number_font is not None:
            from numberpage import digits

            image, table = digits(self.number_font)
            require(table == (self.game / "src/zh/numerals.lua").read_bytes(), "数字字格有差异")
            yield "numerals.png", image
        yield from self.atlas(font, changed, full)
        yield from self.plates(font, self.stage_chars if full else changed)
