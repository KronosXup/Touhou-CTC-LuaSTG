"""Translate an authenticated CTC 2.01 archive in a fresh staging directory."""

import argparse
import json
import re
import shutil
import struct
import subprocess
import sys
import tempfile
import zlib
from pathlib import Path
from zipfile import ZIP_STORED, ZipFile, ZipInfo

TOOLS = Path(__file__).resolve().parent
ROOT = TOOLS.parent
sys.path[:0] = [str(TOOLS), str(ROOT)]
from compiler import Transpiler, parse
from game_data import common_data, font_array, font_gaps, glyph_position, write_lua
from inputs import JAPANESE, RUNTIME_MODULES, verified

from patches import apply

if not __debug__:
    raise SystemExit("This compiler requires Python assertions (omit -O).")


def arguments():
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument("original", type=Path)
    parser.add_argument("--scc", type=Path, help="Local Spell Card Collection ZIP")
    parser.add_argument("--output", type=Path, default=ROOT / "build" / "data")
    return parser.parse_args()


def script(archive, name):
    return archive.read("th_dnh/" + name).decode("cp932", errors="replace").replace("\r", "")


def shot_entry(body):
    def attr(key, fallback):
        match = re.search(r"(?<!\w)" + key + r"\s*=\s*([^\n]+)", body)
        return match[1].split("//")[0].strip() if match else fallback

    def numbers(source):
        return [int(n) for n in re.findall(r"-?\d+", source)]

    rect = numbers(attr("rect", ""))
    frames = [numbers(row) for row in re.findall(r"animation_data\s*=\s*(.*)", body)]
    if len(rect) < 4:
        rect = frames[0][-4:] if frames else [0, 0, 0, 0]
    left, top, right, bottom = rect[:4]
    delay = numbers(attr("delay_color", "(255,255,255)"))
    return int(attr("id", "-1")), [
        left,
        top,
        right - left,
        bottom - top,
        int(attr("alpha", "255")),
        attr("render", "ALPHA") == "ADD",
        sum(v * 2 ** (16 - 8 * i) for i, v in enumerate(delay)),
        float(attr("angular_velocity", "0")),
        frames,
    ]


def shots(source):
    entries = re.findall(r"ShotData\s*\{(.*?)(?=\n\})", source, re.DOTALL)
    return dict(map(shot_entry, entries))


def ascii_font(source, size):
    def number(key):
        return int(re.search(rf"let CL_FONT_{size}_{key}\s*=\s*(-?\d+)", source)[1])

    xs = font_array(source, f"{size}_X")
    cuts = font_array(source, f"{size}_RIGHTCUT")
    y, h, kern, space, gap = map(number, ("Y", "HEIGHT", "KERNING", "SPACING", "SPACING_HEIGHT"))
    chars = {" ": [-1, -1, -1, space, h, kern, gap], "\n": [-1, -2, -2, 0, h, kern, gap]}
    row = 0
    for i, x in enumerate(xs):
        if i and x < xs[i - 1]:
            row += 1
        right = xs[i + 1] if i + 1 < len(xs) and xs[i + 1] > x else 1024 - cuts[row]
        chars[chr(i + 33)] = [-1, x, y + h * row, right - x, h, kern, gap]
    return chars


def fontdb(source):
    gaps = font_gaps(source)
    chars = {}
    for c in range(0x8140, 0xEFFF):
        try:
            ch = c.to_bytes(2, "big").decode("cp932")
        except UnicodeError:
            continue
        if len(ch) != 1:
            continue
        sheet, x, y = glyph_position(c, gaps)
        if sheet < 3:
            chars[ch] = [sheet, x + 1, y, 20, 21, 3, 1]
    for pt in (12, 16, 24, 32, 48):
        chars[pt] = ascii_font(source, pt)
    return chars


# Only these entries of th_dnh.dat are used by the runtime.
BUILTIN_MEDIA = frozenset({
    "effect.png",
    "font.png",
    "magiccircle.png",
    "shot.png",
    "system.png",
    "se1up.wav",
    "segetspellcardbonus.wav",
    "seplayercollision.wav",
    "seplayerspellcard.wav",
    "seusespellcard.wav",
})


def builtins(b):
    selected = {}
    i = 14
    for _ in range(struct.unpack_from("<I", b, 10)[0]):
        n = struct.unpack_from("<I", b, i)[0]
        i += 4
        key = b[i : i + n - 1].decode("cp932").lower()
        i += n
        off, size = struct.unpack_from("<II", b, i)
        i += 8
        if key not in BUILTIN_MEDIA:
            continue
        if key in selected or b[off : off + 13] != b"COMPRESS_ZIP\0":
            raise ValueError(f"Invalid th_dnh.dat entry: {key}")
        selected[key] = zlib.decompress(b[off + 17 : off + size])
    missing = BUILTIN_MEDIA - selected.keys()
    if missing:
        raise ValueError("Missing th_dnh.dat entries: " + ", ".join(sorted(missing)))
    return {"builtin/" + key: data for key, data in selected.items()}


def texture_info(blob):
    if blob[:8] != b"\x89PNG\r\n\x1a\n":
        raise ValueError("Expected a PNG from the 2.01 media list")
    width, height = struct.unpack_from(">II", blob, 16)
    i = 8
    gamma = None
    transparent = False
    while i + 12 <= len(blob):
        size, tag = struct.unpack_from(">I4s", blob, i)
        if tag == b"gAMA":
            gamma = struct.unpack_from(">I", blob, i + 8)[0]
        if tag == b"tRNS":
            transparent = True
        if tag == b"IDAT":
            break
        i += size + 12
    return [width, height], gamma == 22727 or (blob[25] in (2, 3) and not transparent)


def media(archive, output, tmp, fonts):
    meta = {}
    files = {}
    img = tmp / "atlas-in"
    adjust = tmp / "ad"
    img.mkdir()
    for p in archive.namelist():
        if not p.startswith(
            (
                "th_dnh/script/thC/",
                "th_dnh/player/THC_MARISA/",
                "th_dnh/lib/THCCL/",
                "th_dnh/img/",
                "th_dnh/se/",
            )
        ):
            continue
        name = p.removeprefix("th_dnh/").lower()
        if name.endswith((".png", ".jpg", ".mp3", ".wav")):
            files[name] = archive.read(p)
    assert len(files) == 363
    files.update(builtins(archive.read("th_dnh/th_dnh.dat")))
    for i, (k, blob) in enumerate(files.items()):
        if not k.endswith((".png", ".jpg")):
            continue
        meta[k], convert = texture_info(blob)
        if convert:
            (img / (str(i) + ".png")).write_bytes(blob)
    assert len(meta) == 296
    subprocess.run(["node", str(TOOLS / "fixgamma.cjs"), str(img), str(adjust)], check=True)
    outfile = output / "ctc-full.pack"
    hud_inputs = {
        "lib/thccl/image/font/font.png": "font.png",
        "player/thc_marisa/image/player_marisa.png": "player.png",
    }
    with ZipFile(outfile.with_suffix(".tmp"), "w", ZIP_STORED) as out:
        for i, (k, b) in enumerate(files.items()):
            fixed = adjust / (str(i) + ".png")
            payload = fixed.read_bytes() if fixed.is_file() else b
            entry = ZipInfo(k, (2006, 12, 31, 0, 0, 0))
            entry.create_system = 3
            entry.external_attr = 0o100644 << 16
            out.writestr(entry, payload)
            if k in hud_inputs:
                (tmp / hud_inputs[k]).write_bytes(payload)
            if k not in meta:
                meta[k] = [0, len(b)]
    outfile.with_suffix(".tmp").replace(outfile)
    write_lua(output / "src/media.lua", meta)
    (tmp / "font.json").write_text(json.dumps({n: fonts[n] for n in (16, 24)}), encoding="utf-8")
    subprocess.run(["node", str(TOOLS / "hud.cjs"), str(tmp), str(output)], check=True)
    print(len(meta), "media resources")


def compile_scripts(archive, raw, compiled, scc=None):
    for path in archive.namelist():
        if not (path.startswith("th_dnh/") and path.endswith(".dnh")):
            continue
        name = path.removeprefix("th_dnh/")
        destination = raw / name
        if not destination.resolve().is_relative_to(raw.resolve()):
            raise ValueError(path)
        destination.parent.mkdir(parents=True, exist_ok=True)
        destination.write_text(script(archive, name), encoding="utf-8", newline="\n")
    scripts = parse(raw)
    assert len(scripts) == 574
    compiler = Transpiler(scripts)
    compiler.generate(compiled)
    assert len(list(compiled.glob("u????.lua"))) == 714
    apply(compiled)
    if scc:
        from scc import build

        build(scc, compiler, compiled / 'scc')


def compile_data(archive, output, tmp, scc=None):
    src = output / "src"
    compiled = src / "compiled"
    compile_scripts(archive, tmp / "dnh", compiled, scc)
    for name in (
        "CONFIG",
        "RESULT",
        "TTH_ED",
        "TTH_EIYA",
        "TTH_EXPH",
        "TTH_KAEI",
        "TTH_KOUMA",
        "TTH_LOTUS",
        "TTH_MENU",
        "TTH_SPELL",
    ):
        data = archive.read(f"th_dnh/script/thC/DATA/{name}.DAT")
        write_lua(compiled / f"{name.lower()}.lua", common_data(data))
    write_lua(
        src / "shots.lua",
        {
            "enemy": shots(script(archive, "lib/THCCL/shot_All.dnh")),
            "player": shots(script(archive, "player/THC_MARISA/Shot.dnh")),
        },
    )
    fonts = fontdb(script(archive, "lib/THCCL/Font.dnh"))
    write_lua(src / "fontdb.lua", fonts)
    media(archive, output, tmp, fonts)


def copy_runtime(output):
    for module in RUNTIME_MODULES:
        rel = Path("src") / f"{module}.lua"
        shutil.copyfile(ROOT / rel, output / rel)
    shutil.copyfile(ROOT / "src/miss.glsl", output / "src/miss.glsl")
    shutil.copyfile(ROOT / "launch", output / "launch")


def main():
    opt = arguments()
    package = verified(opt.original, JAPANESE)
    if opt.output.exists() or opt.output.is_symlink():
        raise SystemExit(f"Choose a new directory: {opt.output}")
    final = opt.output.resolve()
    final.parent.mkdir(parents=True, exist_ok=True)
    with tempfile.TemporaryDirectory(prefix=".ctc-", dir=final.parent) as work:
        tmp = Path(work)
        output = tmp / "game"
        output.mkdir()
        with ZipFile(package) as archive:
            compile_data(archive, output, tmp, opt.scc)
        copy_runtime(output)
        output.rename(final)


if __name__ == "__main__":
    main()
