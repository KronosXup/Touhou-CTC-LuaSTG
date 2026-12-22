#!/usr/bin/env python3
"""维护 F9 简中位图。输出可供桌面和网页共同使用的独立目录。"""

import argparse
import io
import re
import shutil
import sys
import tempfile
import zipfile
from pathlib import Path

sys.dont_write_bytecode = True
HERE = Path(__file__).resolve().parent
sys.path.insert(0, str(HERE / "ctcfont"))
from manifest import FILE, require, source_path, verify, write


def update_archive(pack, font, version, revision, note, target):
    """Keep the starting masters for repeatable builds after more font updates."""
    from fontTools.ttLib import TTFont

    name = source_path(version)
    out = target / name
    out.parent.mkdir(exist_ok=True)
    ttx = io.BytesIO()
    TTFont(io.BytesIO(font.raw), recalcTimestamp=False).saveXML(ttx)
    with zipfile.ZipFile(pack.archive) as src, zipfile.ZipFile(out, "w") as dest:

        def put(key, value):
            item = zipfile.ZipInfo(key, (2026, 12, 22, 0, 0, 0))
            item.external_attr = 0o100644 << 16
            dest.writestr(item, value, zipfile.ZIP_DEFLATED, compresslevel=8)

        for key in sorted(src.namelist()):
            path = Path(key)
            require(
                not path.is_absolute() and ".." not in path.parts and path.as_posix() == key,
                "源码归档路径无效",
            )
            if key not in {"CTCLi-Merged.ttf", "CTCLi-Merged.ttx", "NOTICE.txt", "README.md"}:
                put(key, src.read(key))
        if "masters/lian-1.ttf" not in src.namelist():
            put("masters/lian-1.ttf", pack.base.raw)
            put("masters/README-1.012.md", src.read("README.md"))
        notice = src.read("NOTICE.txt").decode("utf8").rstrip()
        put("CTCLi-Merged.ttf", font.raw)
        put("CTCLi-Merged.ttx", ttx.getvalue())
        put("NOTICE.txt", notice + f"\n\n{version} {revision}\n{note}\n")
        put(
            "README.md",
            f"""# CTC Lishu {version} · {revision}

王汉宗中隶书繁的项目衍生字库。修改见 NOTICE.txt，许可见 COPYING.txt。
当前稿是 CTCLi-Merged.ttf。编辑 CTCLi-Merged.ttx 后可用 fontTools 编译。

    fonttools ttx -o edited.ttf CTCLi-Merged.ttx

masters/README-1.012.md 记录原始 1.012 的构建方法。metal.py 和 slim.py 仅重建该基准版本。
""",
        )


def load_font(pack, path):
    from glyphs import Typeface

    return Typeface(path.read_bytes()) if path else pack.old


def raster_check(pack):
    from PIL import Image

    checked = 0
    for rel, expected in pack.draw(pack.old, set(), full=True):
        with Image.open(pack.game / "art/zh" / rel) as im:
            require(
                im.size == expected.size and im.convert("RGBA").tobytes() == expected.tobytes(),
                "重建的字图有差异 " + rel,
            )
        checked += 1
    numbers = pack.number_font is not None
    require(checked == 25 + int(numbers), "字页或标题数量异常")
    label = "、数字 1 张" if numbers else ""
    print(f"字页 9 张、标题 16 张{label}，像素一致")


def build(pack, args):
    from PIL import Image

    font = load_font(pack, args.font)
    changed = pack.changed(font)
    info = pack.info
    unchanged = font.raw == pack.old.raw
    version = args.version or (info["version"] if unchanged else font.version)
    revision = args.revision or (info["revision"] if unchanged else "")
    require(
        re.fullmatch(r"[A-Za-z0-9][A-Za-z0-9._-]{0,40}", revision),
        "请为新字稿指定 --revision，使用字母、数字、点、下划线或连字符",
    )
    name = source_path(version)
    tag = version, revision
    previous = info["version"], info["revision"]
    if not unchanged:
        require(tag != previous, "字体内容变化后请更新版本或修订号")
        require(not font.version or version == font.version, "版本号与字体内部记录不符")
    target = args.out.resolve()
    require(not target.exists(), "输出目录已存在 " + str(target))
    require(pack.game not in target.parents, "请将候选目录放在游戏目录外")
    note = (
        args.notice.read_text(encoding="utf-8-sig").strip()
        if args.notice
        else ("更新字形 " + "".join(sorted(changed)) if changed else "更新字体元数据。")
    )
    target.parent.mkdir(parents=True, exist_ok=True)
    with tempfile.TemporaryDirectory(dir=target.parent, prefix=".ctc-font-") as temp:
        dest = Path(temp) / "fontpack"
        for f in info["files"]:
            if f == info["source"]:
                continue
            dst = dest / f
            dst.parent.mkdir(parents=True, exist_ok=True)
            shutil.copyfile(pack.game / f, dst)
        if unchanged and tag == previous and not args.notice:
            (dest / "font").mkdir()
            shutil.copyfile(pack.archive, dest / name)
        else:
            require(tag != previous, "修订记录有变化，请指定新修订号")
            update_archive(pack, font, version, revision, note, dest)
        modified = []
        for rel, image in pack.draw(font, changed, full=args.full):
            dst = dest / "art/zh" / rel
            with Image.open(dst) as old:
                require(old.size == image.size, "尺寸改变 " + rel)
                if old.convert("RGBA").tobytes() == image.tobytes():
                    continue
            image.save(dst)
            modified.append(rel)
        if args.full and unchanged:
            require(not modified, "既有字图发生变化 " + "、".join(modified))
        updated = write(dest, version, revision, info["sections"])
        if unchanged and tag == previous:
            require(updated == info, "同稿重建清单不一致")
        dest.rename(target)
    print(f"{version} {revision}，{len(changed)} 字，{len(modified)} 张字图变更。")
    for item in sorted(modified):
        print(item)
    print(target / FILE)


def main():
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument("--root", type=Path, default=HERE.parent, help="游戏根目录")
    sub = parser.add_subparsers(dest="command", required=True)
    check = sub.add_parser("verify", help="检查文件和源码归档")
    check.add_argument("--raster", action="store_true", help="重新栅格化并按像素比对")
    cov = sub.add_parser("coverage", help="按分区报告缺字")
    cov.add_argument("--font", type=Path)
    cov.add_argument("--list", action="store_true", help="列出待补字")
    job = sub.add_parser("build", help="生成独立的字库候选目录")
    job.add_argument("--font", type=Path, help="同一字库的完整 TTF")
    job.add_argument("--version", help="默认读取 TTF 内部版本")
    job.add_argument("--revision", help="例如 lian-2")
    job.add_argument("--notice", type=Path, help="追加到取笔记录的 UTF-8 文本")
    job.add_argument("--full", action="store_true", help="重建并校验全部字页和标题")
    job.add_argument("--out", type=Path, required=True)
    args = parser.parse_args()
    root = args.root.resolve(strict=True)
    if args.command == "verify":
        d = verify(root)
        print(f"{d['version']} {d['revision']}，{len(d['files'])} 项校验通过")
        if not args.raster:
            return
    from glyphs import Pack, coverage

    pack = Pack(root)
    if args.command == "coverage":
        font = load_font(pack, args.font)
        coverage(font, pack.reserve, pack.info["sections"], "full" if args.list else True)
        print("已启用范围之外的补字不会自动替换正文。")
        pack.changed(font)
    elif args.command == "build":
        build(pack, args)
    else:
        pack.changed(pack.old)
        raster_check(pack)


if __name__ == "__main__":
    try:
        main()
    except (ImportError, OSError, ValueError, KeyError, zipfile.BadZipFile) as exc:
        sys.exit("字库检查失败　" + str(exc))
