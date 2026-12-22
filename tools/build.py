"""Build the desktop player in a new directory. Never merge into a live save."""

import argparse
import os
import platform
import shlex
import shutil
import subprocess
import sys
import tempfile
import urllib.request
import zipfile
from pathlib import Path

TOOLS = Path(__file__).resolve().parent
ROOT = TOOLS.parent
sys.path.insert(0, str(TOOLS))
from inputs import CHINESE, JAPANESE, verified

ENGINE = {
    "linux": ("Linux", "LuaSTG", "d088d32a442a1c272c37263545145a62f6292d157d8acae9c94086256924a93f"),
    "windows": (
        "Windows",
        "LuaSTG.exe",
        "d84d8f6b45e6ddd8be11057419780e467b8341d46d7e8c6630ae58d489e24236",
    ),
}
MESA = {
    "opengl32.dll": "2ae2472a335b400bbc0d16b99981feacb3a7653eb4add6f694ac0e6d6351bbb3",
    "libgallium_wgl.dll": "8f6a0670aaf73604ea0ad8241af583a4ebc21d8a0c112102fafe2bf7695ef6c4",
}


def options():
    cli = argparse.ArgumentParser(description=__doc__)
    cli.add_argument("original", type=Path, help="Japanese touhou-ctc_2.01.zip")
    cli.add_argument("--scc", type=Path, help="Local Spell Card Collection ZIP")
    cli.add_argument("--lettering", type=Path, help="CTC Lishu font source ZIP for --zh-hans")
    language = cli.add_mutually_exclusive_group()
    language.add_argument("--zh", type=Path, help="Original fan translation ZIP")
    language.add_argument("--zh-hans", type=Path, help="Independent Simplified Chinese resource directory")
    cli.add_argument("--output", type=Path, help="New output directory")
    cli.add_argument("--target", choices=ENGINE, default="windows" if os.name == "nt" else "linux")
    cli.add_argument("--engine-zip", type=Path, help="Offline Evo 0.3.1 archive for this platform")
    cli.add_argument(
        "--mesa",
        type=Path,
        help="Optional Mesa3D 26.3.1 MSVC x64 directory for Windows software rendering",
    )
    cli.add_argument("--audio", choices=("auto", "native", "evo"), default="auto")
    cli.add_argument(
        "--sdl2-mingw",
        type=Path,
        help="SDL2 x86_64-w64-mingw32 development root for Windows native effects",
    )
    return cli.parse_args()


def windows_launchers(folder, translated):
    scripts = ["Play.cmd", "Software.cmd"]
    if translated:
        scripts.append("Japanese.cmd")
    for name in scripts:
        script = (TOOLS / name.lower()).read_text(encoding="ascii")
        (folder / name).write_text(script, encoding="ascii", newline="\r\n")


def install_engine(opts, folder, temp):
    label, name, digest = ENGINE[opts.target]
    runtime = folder / "runtime"
    package = opts.engine_zip
    if package is None:
        package = temp / "engine.zip"
        url = f"https://github.com/KaleiAlma/LuaSTG-Evo/releases/download/v0.3.1/LuaSTG-Evo_v0.3.1_{label}.zip"
        print("Fetching", url, flush=True)
        with urllib.request.urlopen(url, timeout=90) as stream, package.open("xb") as target:
            if not stream.geturl().startswith("https://"):
                raise ValueError("Expected an HTTPS response")
            shutil.copyfileobj(stream, target)
    exe = runtime / name if opts.target == "linux" else folder / "Touhou-CTC-Modern.exe"
    with zipfile.ZipFile(verified(package, digest)) as z:
        exe.write_bytes(z.read(name))
    if opts.target == "linux":
        exe.chmod(0o755)
        subprocess.run(
            [
                os.environ.get("CC", "cc"),
                "-std=c11",
                "-O2",
                "-Wall",
                "-Wextra",
                str(TOOLS / "launch.c"),
                "-o",
                str(folder / "東方夢終劇"),
            ],
            check=True,
        )
    elif os.name == "nt":
        from icon_win import install

        install(exe, runtime / "icons/ctc.ico")
    if opts.mesa:
        sw = runtime / "software"
        sw.mkdir()
        shutil.copyfile(exe, sw / "LuaSTG.exe")
        for file, sha in MESA.items():
            shutil.copyfile(verified(opts.mesa / file, sha), sw / file)
        windows_launchers(folder, opts.zh or opts.zh_hans)
    dest = folder / "licenses"
    shutil.copytree(ROOT / "licenses", dest)
    if opts.zh_hans:
        from zh_hans import copy_font_sources

        copy_font_sources(dest)
    (folder / "docs").mkdir()
    shutil.copyfile(ROOT / "docs/PLAY.md", folder / "docs/PLAY.md")
    for filename in ("LICENSE", "THIRD_PARTY.md", "DIFFERENCES.md"):
        shutil.copyfile(ROOT / filename, folder / filename)


def native_sound(opts, folder):
    if opts.audio == "evo":
        return False
    src = str(TOOLS / "shortsound.c")
    if opts.target == "linux":
        cfg = shutil.which("pkg-config")
        if not cfg or subprocess.run([cfg, "--exists", "sdl2"], check=False).returncode:
            if opts.audio == "auto":
                return False
            raise SystemExit("SDL2 headers and pkg-config are required for --audio native")
        deps = shlex.split(subprocess.check_output([cfg, "--cflags", "--libs", "sdl2"], text=True))
        command = [
            os.environ.get("CC", "cc"),
            "-std=c11",
            "-O3",
            "-Wall",
            "-Wextra",
            "-fPIC",
            "-shared",
            "-Wl,-z,relro,-z,now",
            src,
            *deps,
            "-lm",
            "-o",
            str(folder / "runtime/libctc-sfx.so"),
        ]
    else:
        sdl = opts.sdl2_mingw
        if sdl is None and os.environ.get("SDL2_MINGW"):
            sdl = Path(os.environ["SDL2_MINGW"])
        if not sdl and opts.audio == "auto":
            return False
        if not sdl:
            raise SystemExit("--sdl2-mingw is required for Windows native audio")
        sdl = sdl.resolve()
        command = [
            os.environ.get("ZIG", "zig"),
            "cc",
            "-target",
            "x86_64-windows-gnu",
            "-O2",
            "-s",
            "-std=c11",
            "-shared",
            "-DSDL_MAIN_HANDLED",
            "-I" + str(sdl / "include/SDL2"),
            src,
            str(sdl / "lib/libSDL2.a"),
            "-ldinput8",
            "-ldxguid",
            "-luser32",
            "-lgdi32",
            "-lwinmm",
            "-limm32",
            "-lole32",
            "-loleaut32",
            "-lshell32",
            "-lsetupapi",
            "-lversion",
            "-luuid",
            "-o",
            str(folder / "runtime/ctc-sfx.dll"),
        ]
    subprocess.run(command, check=True, cwd=folder.parent)
    # Zig can also produce an import library next to the finished DLL.
    (folder / "runtime/shortsound.lib").unlink(missing_ok=True)
    return True


def run(opts):
    if sys.version_info < (3, 11):
        raise SystemExit("Use Python 3.11 or newer")
    if opts.target == "linux" and (sys.platform != "linux" or platform.machine() != "x86_64"):
        raise SystemExit("Build the Linux player on Linux x86_64")
    if opts.target != "windows" and (opts.mesa or opts.sdl2_mingw):
        raise SystemExit("Expected --target windows")
    output = opts.output or ROOT / "build" / opts.target
    if output.exists() or output.is_symlink():
        raise SystemExit(f"Output already exists. Choose a fresh directory: {output}")
    package = verified(opts.original, JAPANESE)
    if opts.zh:
        verified(opts.zh, CHINESE)
    if opts.zh_hans and not (opts.zh_hans / "index.json").is_file():
        raise SystemExit("Pass the directory created by tools/zh_bitmap.py")
    if opts.lettering and not opts.zh_hans:
        raise SystemExit("--lettering requires --zh-hans")
    if opts.engine_zip:
        verified(opts.engine_zip, ENGINE[opts.target][2])
    if not shutil.which("node"):
        raise SystemExit("Install Node.js 22.2 or newer for PNG packing")
    subprocess.run(
        [
            "node",
            "-e",
            "if (typeof require('node:zlib').crc32 !== 'function') throw Error('Use Node.js 22.2 or newer')",
        ],
        check=True,
    )
    output = output.resolve()
    output.parent.mkdir(parents=True, exist_ok=True)
    with tempfile.TemporaryDirectory(prefix=".ctc-build-", dir=output.parent) as tmp:
        work = Path(tmp)
        folder = work / "game"

        def run_tool(name, *args):
            subprocess.run(
                [
                    sys.executable,
                    "-B",
                    "-X",
                    "utf8",
                    str(TOOLS / name),
                    *map(str, args),
                    "--output",
                    str(folder),
                ],
                check=True,
            )

        run_tool("prepare.py", package, *(("--scc", opts.scc) if opts.scc else ()))
        if opts.zh:
            run_tool("localize.py", package, opts.zh)
        if opts.zh_hans:
            run_tool("zh_hans.py", package, opts.zh_hans)
            scc_text = opts.zh_hans / "text" / "scc.json"
            if opts.scc and scc_text.is_file():
                run_tool("scc_zh.py", "--text", scc_text)
        if opts.lettering:
            run_tool("lettering.py", package, opts.zh_hans, opts.lettering)
        install_engine(opts, folder, work)
        sound = native_sound(opts, folder)
        if (folder / "save").exists():
            raise ValueError("Unexpected profile data")
        if output.exists() or output.is_symlink():
            raise SystemExit("Output path changed during build")
        folder.rename(output)
    print(
        f"Ready {output} ({opts.target}, {'zh + ja' if opts.zh or opts.zh_hans else 'ja'}, {'SDL2' if sound else 'Evo'} audio)"
    )


if __name__ == "__main__":
    try:
        run(options())
    except (OSError, ValueError, zipfile.BadZipFile, subprocess.CalledProcessError) as exc:
        raise SystemExit(str(exc)) from exc
