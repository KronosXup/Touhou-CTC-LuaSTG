"""Portable desktop/web list. Every entry is relative to the game directory."""

import hashlib
import json
import re
import zipfile

ROUTES = (
    "language",
    "typecache",
    "text",
    "choice",
    "runview",
    "progressview",
    "replayview",
    "scc",
    "screen",
)
SECTIONS = dict.fromkeys(("ui", "names", "cards", "stages", "stage_music"), True)
SECTIONS.update(dict.fromkeys(("dialogue", "ending", "music_room", "card_notes"), False))
FILE = "font/manifest.json"
FAMILY = "CTC Lishu"


def sha(data):
    return hashlib.sha256(data).hexdigest()


def require(ok, msg):
    if not ok:
        raise ValueError(msg)


def source_path(version):
    require(
        isinstance(version, str) and re.fullmatch(r"[0-9]+(?:\.[0-9]+){1,3}", version),
        "无效的字体版本",
    )
    return f"font/CTCLi-{version}-source.zip"


def filelist(root, source):
    names = [f"src/{f}.lua" for f in ROUTES]
    if (root / "src/numerals.lua").is_file():
        names.append("src/numerals.lua")
    for pattern in ("src/zh/*.lua", "art/zh/*.png", "art/zh/special/*.png"):
        names.extend(p.relative_to(root).as_posix() for p in root.glob(pattern))
    names.append(source)
    return sorted(names)


def safe_file(root, path):
    p = root / path
    require(
        p.is_file() and not p.is_symlink() and root.resolve() in p.resolve().parents,
        f"文件不存在或超出目录 {path}",
    )
    return p


def write(root, version, revision, sections):
    source = source_path(version)
    files = {p: sha(safe_file(root, p).read_bytes()) for p in filelist(root, source)}
    with zipfile.ZipFile(root / source) as archive:
        font = archive.read("CTCLi-Merged.ttf")
    data = {
        "format": "ctc-fontpack-1",
        "family": FAMILY,
        "version": version,
        "revision": revision,
        "source": source,
        "font_sha256": sha(font),
        "sections": sections,
        "files": files,
    }
    (root / FILE).write_text(
        json.dumps(data, ensure_ascii=False, indent=2) + "\n", encoding="utf8", newline="\n"
    )
    return verify(root)


def verify(root):
    data = json.loads(safe_file(root, FILE).read_text(encoding="utf8"))
    require(data["format"] == "ctc-fontpack-1" and data["family"] == FAMILY, "字库清单格式不符")
    source = source_path(data["version"])
    require(
        data["source"] == source
        and re.fullmatch(r"[A-Za-z0-9][A-Za-z0-9._-]{0,40}", data["revision"]),
        "字库路径或修订号无效",
    )
    flags = data["sections"]
    require(
        flags.keys() == SECTIONS.keys() and all(type(x) is bool for x in flags.values()),
        "字库分区不全",
    )
    files = data["files"]
    expected = filelist(root, source)
    require(sorted(files) == expected, "字库清单与游戏目录不一致")
    has_numbers = "src/numerals.lua" in files
    require(
        has_numbers == ("src/zh/numerals.lua" in files) == ("art/zh/numerals.png" in files),
        "数字字图和字格表必须一同更新",
    )
    require(
        sum(p.startswith("art/zh/") for p in files) == 34 + int(has_numbers),
        "需要 18 张字页、16 张关卡图和本版的数字页",
    )
    for p in expected:
        require(sha(safe_file(root, p).read_bytes()) == files[p], f"校验失败 {p}")
    with zipfile.ZipFile(root / source) as arc:
        for name in ("NOTICE.txt", "COPYING.txt", "CTCLi-Merged.ttx", "README.md"):
            require(arc.getinfo(name).file_size > 0, f"字体源码缺少 {name}")
        if has_numbers:
            for name in (
                "masters/wang-digits.ttf",
                "masters/wang-digits.ttx",
                "bitmap/numberpage.py",
            ):
                require(arc.getinfo(name).file_size > 0, "缺少数字来源 " + name)
        require(sha(arc.read("CTCLi-Merged.ttf")) == data["font_sha256"], "字库摘要不符")
        require(arc.testzip() is None, "字体源码归档损坏")
    return data
