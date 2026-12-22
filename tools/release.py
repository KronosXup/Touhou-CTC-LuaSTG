"""Bundle the two clean F9 builds in a new directory, preserving the Linux launcher."""

import argparse
import gzip
import hashlib
import io
import shutil
import sys
import tarfile
import tempfile
from datetime import UTC, datetime
from pathlib import Path
from zipfile import ZIP_DEFLATED, ZipFile, ZipInfo

TOOLS = Path(__file__).resolve().parent
ROOT = TOOLS.parent
sys.path[:0] = [str(TOOLS), str(TOOLS / "ctcfont")]
import manifest
from inputs import RUNTIME_MODULES

VERSION = "F9-W1012D"
STAMP = datetime(2026, 12, 22, tzinfo=UTC)
PREFIX = "Touhou-CTC-LuaSTG"
WINDOWS = {
    "Play.cmd",
    "Software.cmd",
    "Japanese.cmd",
    "Touhou-CTC-Modern.exe",
    "runtime/software/opengl32.dll",
    "runtime/software/libgallium_wgl.dll",
    "runtime/software/LuaSTG.exe",
    "runtime/ctc-sfx.dll",
}
LINUX = {"東方夢終劇", "runtime/LuaSTG", "runtime/libctc-sfx.so"}
EXECUTABLE = {"東方夢終劇", "runtime/LuaSTG"}


def checksum(path):
    with path.open("rb") as stream:
        return hashlib.file_digest(stream, "sha256").hexdigest()


def inventory(game, system):
    """Accept only files emitted by build.py for the current desktop release."""
    files = set()
    for path in game.rglob("*"):
        rel = path.relative_to(game)
        if path.is_symlink() or (not path.is_dir() and not path.is_file()):
            raise ValueError(f"Unexpected link or special file: {rel}")
        if {"save", "tests", ".git", "__pycache__"} & set(rel.parts):
            raise ValueError(f"Use a fresh build: {rel}")
        if path.is_file():
            files.add(rel.as_posix())

    required = WINDOWS if system == "windows" else LINUX
    allowed = set(required)
    allowed.update(
        {
            "LICENSE",
            "THIRD_PARTY.md",
            "DIFFERENCES.md",
            "docs/PLAY.md",
            "launch",
            "ctc-full.pack",
            "art/labels.png",
            "art/reward.png",
            "art/focus.png",
            "runtime/icons/ctc.png",
            "runtime/icons/ctc.ico",
            "src/fontdb.lua",
            "src/shots.lua",
            "src/media.lua",
            "src/miss.glsl",
            "src/compiled/config.lua",
            "src/compiled/result.lua",
            "src/compiled/scc/index.lua",
            "licenses/ukai.py",
            "licenses/qinggu.py",
            "licenses/headings.json",
            manifest.FILE,
        }
    )
    allowed.update(f"src/{name}.lua" for name in RUNTIME_MODULES)
    allowed.update(
        p.relative_to(ROOT).as_posix() for p in (ROOT / "licenses").rglob("*") if p.is_file()
    )
    for folder, count in [("src/compiled", 714), ("src/compiled/scc", 70)]:
        allowed.update(f"{folder}/u{i:04d}.lua" for i in range(1, count + 1))
        allowed.update({f"{folder}/api.txt", f"{folder}/packages.lua"})
    allowed.update(
        f"src/compiled/tth_{s}.lua"
        for s in ("menu", "spell", "kouma", "eiya", "kaei", "lotus", "exph", "ed")
    )
    fonts = manifest.verify(game)
    if fonts["revision"] != "digits-1" or len(fonts["files"]) != 67:
        raise ValueError("Expected F9 1.012 lettering with SCC and Wang digits")
    allowed.update(fonts["files"])
    if files != allowed:
        raise ValueError(f"Unexpected or missing files: {sorted(files ^ allowed)}")
    if len({n.casefold() for n in files}) != len(files):
        raise ValueError("Case-insensitive path collision")
    for path in ("docs/PLAY.md", "DIFFERENCES.md", "LICENSE", "THIRD_PARTY.md"):
        if (game / path).read_bytes() != (ROOT / path).read_bytes():
            raise ValueError(f"Build from this checkout first: {path}")
    with ZipFile(game / "ctc-full.pack") as pack:
        if len(pack.infolist()) != 373 or pack.testzip() is not None:
            raise ValueError("Check the original media archive")
    return sorted(files), fonts["source"]


def instructions(windows):
    intro = (
        "请将完整目录解压到可写位置，双击 Play.cmd。黑屏时使用 Software.cmd。日文入口为 Japanese.cmd。"
        if windows
        else "请将完整目录解压到可写位置，执行 ./東方夢終劇。日文使用 CTC_LANG=ja ./東方夢終劇。"
    )
    body = f"""东方梦终剧 ～ Concealed the Conclusion　{VERSION}

{intro}
方向键移动　Shift 低速　Z 射击或确定　X 符卡或返回　C 阴阳玉
Esc 暂停　R 重试　F 切换窗口尺寸　F11 切换无边框模式
符卡练习选关时按 C 打开 29 张 Another Last Word。

升级时先关闭游戏，备份旧版 save，再将它复制到新版目录。
操作与存档见 docs/PLAY.md。素材、译文及字体署名见 THIRD_PARTY.md。
原作 danmaq · 东方 Project 上海アリス幻樂団／ZUN · 追加卡 END · 非商业使用
https://github.com/KronosXup/Touhou-CTC-LuaSTG
"""
    if windows:
        return body.replace("\n", "\r\n").encode("utf-8-sig")
    return body.encode("utf-8")


def bundle(game, files, dest, windows):
    label = "Windows-x64" if windows else "Linux-x86_64"
    top = f"{PREFIX}-{label}-{VERSION}"
    entries = {f"{top}/{name}": game / name for name in files}
    readme = instructions(windows)
    if windows:
        with ZipFile(dest / f"{top}.zip", "x") as z:
            for name, path in [*entries.items(), (top + "/README.txt", None)]:
                item = ZipInfo(name, STAMP.timetuple()[:6])
                item.create_system = 3
                item.external_attr = 0o100644 << 16
                item.compress_type = ZIP_DEFLATED
                with z.open(item, "w") as dst:
                    if path is None:
                        dst.write(readme)
                    else:
                        with path.open("rb") as src:
                            shutil.copyfileobj(src, dst)
    else:
        epoch = int(STAMP.timestamp())
        with (
            (dest / f"{top}.tar.gz").open("xb") as raw,
            gzip.GzipFile(
                filename="", fileobj=raw, mode="wb", mtime=epoch, compresslevel=6
            ) as stream,
            tarfile.open(mode="w|", fileobj=stream) as tf,
        ):
            for name, path in [*entries.items(), (top + "/README.txt", None)]:
                item = tarfile.TarInfo(name)
                item.size = path.stat().st_size if path else len(readme)
                item.mtime = epoch
                item.mode = 0o755 if name.split("/", 1)[1] in EXECUTABLE else 0o644
                with path.open("rb") if path else io.BytesIO(readme) as source:
                    tf.addfile(item, source)


def main():
    parser = argparse.ArgumentParser(description=__doc__)
    for k in ("linux", "windows", "output"):
        parser.add_argument(k, type=Path)
    args = parser.parse_args()
    if args.output.exists() or args.output.is_symlink():
        parser.error("Choose a new output directory")
    linux, source = inventory(args.linux, "linux")
    windows, other = inventory(args.windows, "windows")
    for name in sorted(set(linux) & set(windows)):
        if (name.startswith("src/") or name == source) and checksum(args.linux / name) != checksum(
            args.windows / name
        ):
            raise ValueError(f"Desktop builds differ: {name}")
    if other != source:
        raise ValueError("Font versions differ")
    args.output.parent.mkdir(parents=True, exist_ok=True)
    with tempfile.TemporaryDirectory(dir=args.output.parent) as tmp:
        stage = Path(tmp) / "dist"
        stage.mkdir()
        bundle(args.linux, linux, stage, False)
        bundle(args.windows, windows, stage, True)
        shutil.copyfile(args.linux / source, stage / Path(source).name)
        sums = "".join(f"{checksum(p)}  {p.name}\n" for p in sorted(stage.iterdir()))
        (stage / "SHA256SUMS").write_text(sums, encoding="utf-8", newline="\n")
        stage.rename(args.output)
        print(sums, end="")


if __name__ == "__main__":
    main()
