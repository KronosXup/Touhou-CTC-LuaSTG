"""Build the optional Another Last Word translations from THBWiki."""

import argparse
import json
import re
import sys
from pathlib import Path

sys.path.insert(0, str(Path(__file__).resolve().parent))

from game_data import write_lua
from thbwiki import REVISION, checked_text, fetch_page, filename, rows
from zh_hans import SOURCE, load

PAGE = load(SOURCE / "scc.json")
SLOTS = range(389, 418)
LAST = {"1.00": 416, "2.01": 417}


def extract(text):
    titles = {}
    number = None
    description = None
    for _, _, fields in rows(text):
        if len(fields) < 2:
            continue
        label, value = fields[:2]
        if label == "符卡编号":
            number = int(value)
            if number in titles or number not in SLOTS:
                raise ValueError(f"Unexpected SCC number {number}")
            titles[number] = None
        elif label == "符卡译名":
            if not number or titles[number] is not None or not value or "\n" in value:
                raise ValueError(f"Invalid SCC title {number}")
            titles[number] = value
        # In SCC all Another LWs share comment 389. The following five
        # descriptions on the wiki are for nonspells.
        elif label == "说明译文" and number == 389:
            if description is not None:
                raise ValueError("Duplicate SCC description")
            description = value
    if set(titles) != set(SLOTS) or not all(titles.values()):
        raise ValueError("Expected all 29 SCC translations")
    if not description or description.count("29张") != 1:
        raise ValueError("Unexpected SCC description")
    return {
        "source": PAGE["page"],
        "revision": REVISION,
        "titles": {str(n): titles[n] for n in SLOTS},
        "description": description,
    }


def generate(folder, output):
    page, digest = PAGE["page"], PAGE["sha256"]
    if folder is None:
        _, text = fetch_page((page, digest))
    else:
        root = folder / "sources" if (folder / "sources").is_dir() else folder
        path = root / filename(page)
        text = checked_text(path.name, path.read_bytes(), digest)
    obj = extract(text)
    payload = json.dumps(obj, ensure_ascii=False, indent=2) + "\n"
    checked_text(page, payload.encode("utf-8"), PAGE["translation_sha256"])
    output.parent.mkdir(parents=True, exist_ok=True)
    with output.open("x", encoding="utf-8", newline="\n") as dst:
        dst.write(payload)


def localize(data, version):
    if version not in LAST:
        raise ValueError("Unknown SCC version")
    if data.get("source") != PAGE["page"] or data.get("revision") != REVISION:
        raise ValueError("Unexpected SCC translation source")
    titles = data.get("titles")
    if not isinstance(titles, dict) or set(titles) != set(map(str, SLOTS)):
        raise ValueError("Incomplete SCC title table")
    if any(not isinstance(v, str) or not v.strip() or "\n" in v for v in titles.values()):
        raise ValueError("Invalid SCC title")
    desc = data.get("description")
    if not isinstance(desc, str) or desc.count("29张") != 1:
        raise ValueError("Invalid SCC description")
    if version == "1.00":
        desc = desc.replace("29张", "28张")
    return {
        n: {"title": titles[str(n)], "description": desc} for n in range(389, LAST[version] + 1)
    }


def install(folder, source):
    zh = folder / "src/zh"
    index = (folder / "src/compiled/scc/index.lua").read_text(encoding="utf-8")
    match = re.match(r'return\s*\{\s*\["version"\]="([^"]+)"', index)
    if not match:
        raise ValueError("Missing SCC catalogue version")
    data = json.loads(checked_text(source.name, source.read_bytes(), PAGE["translation_sha256"]))
    cards = localize(data, match[1])
    numbers = [int(i) for i in re.findall(r'\["number"\]=(\d+)', index)]
    if numbers != list(cards):
        raise ValueError("SCC card order does not match")
    font = (zh / "font.lua").read_text(encoding="utf-8")
    chars = set("".join(v for card in cards.values() for v in card.values()))
    missing = sorted(c for c in chars if not c.isascii() and f'["{c}"]=' not in font)
    if missing:
        raise ValueError("Missing SCC glyphs: " + "".join(missing))
    write_lua(zh / "scc.lua", cards, multiline=True)


def main():
    parser = argparse.ArgumentParser(description=__doc__)
    choices = parser.add_mutually_exclusive_group(required=True)
    choices.add_argument("--fetch", action="store_true")
    choices.add_argument("--sources", type=Path)
    choices.add_argument("--text", type=Path)
    parser.add_argument("--output", type=Path, required=True)
    opts = parser.parse_args()
    if opts.text:
        install(opts.output, opts.text)
    else:
        generate(opts.sources, opts.output)


if __name__ == "__main__":
    try:
        main()
    except (OSError, ValueError) as error:
        raise SystemExit(str(error)) from error
