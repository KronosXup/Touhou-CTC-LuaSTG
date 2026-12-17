"""Import CTC text from a local or explicitly requested THBWiki snapshot."""

import argparse
import hashlib
import html
import json
import re
import sys
import tempfile
import unicodedata
from concurrent.futures import ThreadPoolExecutor
from itertools import pairwise
from pathlib import Path
from urllib.parse import quote
from urllib.request import urlopen
from zipfile import ZipFile

sys.path.insert(0, str(Path(__file__).resolve().parent))

from inputs import JAPANESE, verified
from zh_hans import SOURCE, load, map_dialogue, original_lines

REVISION = "f616ab0e043a7dd4edc010d573641ac70a056b3b"
PREFIX = "東方夢終劇_～_Concealed_the_Conclusion-"
ROUTES = (
    ("星符", "a", "KOUMA", 788),
    ("光符", "b", "EIYA", 785),
    ("魔符", "c", "KAEI", 785),
    ("恋符", "d", "LOTUS", 782),
)
SCRIPTS = {
    "1a": "meirin0 meirin99",
    "2a": "sakuya0 remilia0 remilia99",
    "3a": "patchouli0 patchouli99",
    "1b": "kaguya0 kaguya99",
    "2b": "eirin0 eirin99",
    "3b": "tewia0 tewib0 tewib99",
    "1c": "medicine0 medicine99",
    "2c": "ayab0 ayab99",
    "3c": "eiki0 eiki99",
    "1d": "mimab0 mimab99",
    "2d": "yukab0 yukab99",
    "3d": "alice0 alice99",
    "4": "yukari0 yukari99",
    "5": "yuyuko0 yuyuko99",
    "6": "yuyukoyukari0 reimuw0 reimux0",
    "ex": "suikaa0 suikab0 suikab99",
    "ex__": "suikac0 reimu0 reimu99",
}
# Label IDs in TTH_MENU. A header contains the epithet, then the name.
BOSSES = {
    "1a": 708,
    "2a": 710,
    "3a": 712,
    "1b": 714,
    "2b": 716,
    "3b": 717,
    "1c": 719,
    "2c": 720,
    "3c": 722,
    "1d": 723,
    "2d": 724,
    "3d": 726,
    "4": 729,
    "5": 731,
    "6": 732,
    "ex": 733,
}
# Characters with no speech header are identified by their entry cue.
ENTRIES = {
    707: ("星符", "Stage_1-4", 0, 0),
    709: ("星符", "Stage_2-5", 0, 3),
    711: ("星符", "Stage_3-4", 0, 0),
    713: ("光符", "Stage_1-4", 0, 2),
    715: ("光符", "Stage_2-4", 0, 0),
    718: ("魔符", "Stage_1-4", 0, 0),
    721: ("魔符", "Stage_3-4", 0, 3),
    725: ("恋符", "Stage_3-4", 0, 0),
    727: ("共有", "Stage_4-4", 0, 0),
    728: ("共有", "Stage_4-4", 1, 2),
    730: ("共有", "Stage_5-4", 0, 2),
}


def clean(s):
    s = re.sub(r"\[\^cite_note-[^\]]+\]", "", s)
    s = re.sub(r"<br\s*/?>|</?p\b[^>]*>", "\n", s)
    s = html.unescape(re.sub(r"<[^>]*>", "", s)).replace("\xa0", " ")
    return "\n".join(x.strip(" \t\r") for x in s.splitlines() if x.strip())


def rows(text):
    for match in re.finditer(r"<tr\b([^>]*)>(.*?)</tr>", text, re.DOTALL):
        cells = [
            clean(x) for x in re.findall(r"<td\b[^>]*>(.*?)</td>", match[2], re.DOTALL)
        ]
        if cells:
            fields = dict(re.findall(r'(class|id)="([^"]*)"', match[1]))
            yield fields.get("id", ""), fields.get("class", ""), cells


def filename(name):
    return (name[1:] if name.startswith("@") else PREFIX + name) + ".md"


def checked_text(name, data, expected):
    # Git for Windows may have checked out the snapshot with CRLF.
    data = data.replace(b"\r\n", b"\n")
    if hashlib.sha256(data).hexdigest() != expected:
        raise ValueError(f"Expected THBWiki-Markdown {REVISION}: {name}")
    return data.decode("utf-8")


def fetch_page(item):
    name, expected = item
    path = filename(name)
    url = f"https://raw.githubusercontent.com/Delsin-Yu/THBWiki-Markdown/{REVISION}/sources/{quote(path, safe='')}"
    try:
        with urlopen(url, timeout=30) as response:
            data = response.read(2 * 1024 * 1024)
    except OSError as exc:
        raise OSError(
            f"Cannot fetch {path}: {exc}. Retry or use a local snapshot."
        ) from exc
    return name, checked_text(path, data, expected)


def read_pages(path):
    pages = load(SOURCE / "snapshot.json")
    if path is None:
        with ThreadPoolExecutor(max_workers=3) as workers:
            return dict(workers.map(fetch_page, pages.items()))
    folder = path / "sources" if (path / "sources").is_dir() else path
    return {
        name: checked_text(
            filename(name), (folder / filename(name)).read_bytes(), expected
        )
        for name, expected in pages.items()
    }


def normalized(s):
    value = unicodedata.normalize("NFKC", re.sub(r"\\c\[\w+\]", "", s))
    return "".join(c for c in value if c.isalnum())


def compact(s):
    return re.sub(r"[ 　]*～[ 　]*", "～", s)


def fit(value, limits):
    if limits is None:
        return value
    line = value.replace("\n", "").replace("　", "")
    indent = "　" if line.startswith("「") else ""
    indices = [0, *limits, len(line)]
    parts = [line[a:b] for a, b in pairwise(indices)]
    if not all(parts) or any(
        p.startswith(("，", "。", "！", "？", "、", "」")) for p in parts
    ):
        raise ValueError(f"Invalid break in {value!r}")
    return ("\n" + indent).join(parts)


class Importer:
    def __init__(self, archive, pages):
        self.pages = pages
        self.original = dict(original_lines(archive))
        self.dialogue = {p: [None] * len(v) for p, v in self.original.items()}
        self.labels = load(SOURCE / "supplement.json")
        self.stages = {}
        self.ships = []
        self.spells = {}
        self.refs = {}
        self.breaks = load(SOURCE / "breaks.json")

    def label(self, k, i, value, ref):
        table = self.labels.setdefault(k, {})
        key = str(i)
        if key in table:
            raise ValueError(f"Duplicate label {k} {key}")
        table[key] = value
        self.refs[f"{k}/{key}"] = ref

    def story(self, stage, page, section, items):
        rows_here = {
            key: (kind, v) for key, kind, v in items if key.startswith(section + "-")
        }
        first = section + "-1"
        if stage != "5":
            self.stages[stage] = rows_here[first][1][-1].splitlines()[0]
            self.refs["stage/" + stage] = [page, first]
        tag = section + "-2"
        overview = fit(rows_here[tag][1][-1], self.breaks.pop("stage/" + stage, None))
        if stage in ("ex", "ex__"):
            self.label("EXPH", 619 + (stage == "ex__"), overview, [page, tag])
        else:
            for _, route, table, base in ROUTES:
                if len(stage) == 1 or stage.endswith(route):
                    self.label(table, base + int(stage[0]) - 1, overview, [page, tag])

        items = [
            (path, i, s)
            for name in SCRIPTS[stage].split()
            for path in [f"script/thc/{name}.dnh"]
            for i, s in enumerate(self.original[path])
        ]
        target = {}
        if stage in BOSSES:
            ident, v = next(
                (key, c)
                for key, (kind, c) in rows_here.items()
                if kind == "tt-header" and key != first and "BGM" not in c[-2]
            )
            for pos, (jp, zh) in enumerate(
                zip(v[-2].splitlines(), v[-1].splitlines(), strict=True)
            ):
                (slot,) = [
                    (path, i) for path, i, s in items if normalized(s) == normalized(jp)
                ]
                target[slot] = zh
                self.refs[f"{slot[0]}/{slot[1]}"] = [page, ident, pos + 1]
                number = BOSSES[stage] + (0 if pos else 28)
                self.label("MENU", number, zh, [page, ident, pos + 1])
                if stage == "6":
                    self.label("MENU", number + 2, zh, [page, ident, pos + 1])

        wiki = []
        for ident, (kind, c) in rows_here.items():
            if kind != "tt-content":
                continue
            ja, zh = c[-2].splitlines(), c[-1].splitlines()
            # The stage 3C reply occupies two rows on screen.
            if stage == "3c" and ident == "Stage_3-12":
                zh[-1:] = [zh[-1][:4], zh[-1][4:]]
            # Only the Japanese column includes the extra clause here.
            if stage == "ex" and ident == "Extra-40":
                ja = self.original["script/thc/suikab99.dnh"][1].split("\\n")
            for j, (jp, cn) in enumerate(zip(ja, zh, strict=True), 1):
                wiki.append((jp, cn, [page, ident, j]))
        it = iter(wiki)
        for path, i, s in items:
            if (path, i) in target:
                self.dialogue[path][i] = target[path, i]
                continue
            lines = []
            refs = []
            for line in s.split("\\n"):
                jp, cn, ref = next(it)
                # One kana is missing from the 3A transcript.
                if normalized(jp) != normalized(line) and not (
                    stage == "3a" and path.endswith("/patchouli0.dnh") and i == 9
                ):
                    raise ValueError(f"Japanese mismatch: {path}:{i} {ref}")
                prefix = re.match(r"^(?:\\c\[\w+\])*", line)[0]
                lines.append(prefix + cn)
                refs.append(ref)
            self.dialogue[path][i] = "\\n".join(lines)
            self.refs[f"{path}/{i}"] = refs
        if next(it, None) is not None:
            raise ValueError(f"Unused lines: {stage}")

    def scenario(self):
        pages = {}
        for name in ["星符", "光符", "魔符", "恋符", "共有", "extra", "phantasm"]:
            page = "设定与剧情-" + name
            items = list(rows(self.pages[page]))
            pages[name] = {key: v for key, _, v in items}
            if name == "共有":
                for i in "456":
                    self.story(i, page, "Stage_" + i, items)
                ed = [v for key, _, v in items if not key and len(v) == 2]
                if len(ed) != 61:
                    raise ValueError("Missing endings")
                for i, (_, cn) in enumerate(ed, 565):
                    if i not in (579, 601, 625):
                        self.label(
                            "ED",
                            i,
                            fit(cn, self.breaks.pop(f"ending/{i}", None)),
                            [page, "ED", i - 564],
                        )
            elif name in ("extra", "phantasm"):
                self.story(
                    "ex" if name == "extra" else "ex__", page, name.title(), items
                )
            else:
                suffix = next(route for group, route, _, _ in ROUTES if group == name)
                for i in "123":
                    self.story(i + suffix, page, "Stage_" + i, items)
        for n, (name, tag, actor, boundary) in ENTRIES.items():
            value = pages[name][tag][-1].removesuffix("入场").split("、")[actor]
            if boundary:
                value = value[:boundary] + " " + value[boundary:]
            self.label("MENU", n, value, ["设定与剧情-" + name, tag, actor + 1])

        for idx, (name, row, offset) in load(SOURCE / "epithets.json").items():
            article = "@" + name
            cells = list(rows(self.pages[article]))[row][-1]
            pieces = [p for cell in cells for p in cell.splitlines()]
            self.label("MENU", idx, pieces[offset], [article, row + 1, offset + 1])

    def system(self):
        page = "系统"
        for i, s in enumerate(self.pages[page].splitlines(), 1):
            m = re.match(r"\*\*雾雨魔理沙[A-D]\*\*（(.*?)）：.*?（(.*?)）", s)
            if m:
                self.ships.append(list(m.groups()))
                self.refs[f"ship/{len(self.ships)}"] = [page, i]
            m = re.match(r"(高|低)速bomb：(.*?)\s*（(.*?)「(.*?)」）", s)
            if m:
                path = f"player/thc_marisa/{len(self.ships)}.dnh"
                slot = int(m[1] == "低")
                if self.original[path][slot] != m[2]:
                    raise ValueError(f"Player spell {path}")
                self.dialogue[path][slot] = m[3] + "「" + m[4] + "」"
                self.ships[-1].append(m[4])
                self.refs[f"{path}/{slot}"] = [page, i]
        if len(self.ships) != 4 or any(len(r) != 4 for r in self.ships):
            raise ValueError("Missing shot types")

    def music(self):
        track = -1
        for key, cls, c in rows(self.pages["音乐"]):
            if cls == "tt-header":
                track += 1
                self.label("MENU", 501 + track, compact(c[2]), ["音乐", key])
            elif cls == "tt-comment":
                self.label(
                    "MENU",
                    1151 + track,
                    fit(c[-1], self.breaks.pop(f"music/{track + 1}", None)),
                    ["音乐", key],
                )
        if track != 37:
            raise ValueError("Missing music")

    def cards(self):
        for page, text in self.pages.items():
            if not page.startswith("符卡-"):
                continue
            current = None
            for _, _, fields in rows(text):
                if len(fields) < 2:
                    continue
                title, value = fields[:2]
                if title == "符卡编号":
                    if value in self.spells:
                        raise ValueError(f"Duplicate card {value}")
                    number = value
                    current = self.spells[value] = {}
                    self.refs["spell/" + value] = [page, value]
                elif title == "符卡译名":
                    current["name"] = compact(value)
                elif title == "说明译文":
                    current["comment"] = fit(
                        value, self.breaks.pop("spell/" + number, None)
                    )
        if set(self.spells) != {f"{i:03}" for i in range(1, 389)}:
            raise ValueError("Missing card")
        if any(set(c) != {"name", "comment"} for c in self.spells.values()):
            raise ValueError("Incomplete card")

    def write(self, archive, output):
        self.scenario()
        self.system()
        self.music()
        self.cards()
        if self.breaks:
            raise ValueError(f"Unused breaks: {list(self.breaks)}")
        map_dialogue(archive, self.dialogue)
        for k, v in self.labels.items():
            self.labels[k] = dict(sorted(v.items(), key=lambda k: int(k[0])))
        data = {
            "labels": self.labels,
            "dialogue": self.dialogue,
            "stages": self.stages,
            "spells": dict(sorted(self.spells.items())),
            "ships": self.ships,
            "sources": {"revision": REVISION, "rows": self.refs},
        }
        for name, values in data.items():
            (output / (name + ".json")).write_text(
                json.dumps(values, ensure_ascii=False, indent=2) + "\n",
                encoding="utf8",
                newline="\n",
            )


def generate(original, source, output):
    if output.exists() or output.is_symlink():
        raise ValueError(f"Choose a new directory: {output}")
    archive_path = verified(original, JAPANESE)
    pages = read_pages(source)
    output.parent.mkdir(parents=True, exist_ok=True)
    with (
        ZipFile(archive_path) as archive,
        tempfile.TemporaryDirectory(dir=output.parent) as temp,
    ):
        work = Path(temp) / "text"
        work.mkdir()
        Importer(archive, pages).write(archive, work)
        work.rename(output)
    print(f"THBWiki: {len(pages)} pages, 388 spells, 38 tracks, 3 endings")


if __name__ == "__main__":
    cli = argparse.ArgumentParser(description=__doc__)
    cli.add_argument("original", type=Path)
    mode = cli.add_mutually_exclusive_group(required=True)
    mode.add_argument(
        "snapshot",
        nargs="?",
        type=Path,
        help="Local THBWiki-Markdown repository or sources directory",
    )
    mode.add_argument(
        "--fetch",
        action="store_true",
        help="Fetch only the pinned wiki pages from GitHub",
    )
    cli.add_argument("--output", type=Path, required=True)
    params = cli.parse_args()
    try:
        generate(params.original, params.snapshot, params.output)
    except (OSError, ValueError) as exc:
        cli.error(str(exc))
