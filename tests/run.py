"""Run self-contained tests against an assembled desktop game using LuaJIT."""

import argparse
import os
import shutil
import subprocess
import tempfile
from concurrent.futures import ThreadPoolExecutor
from pathlib import Path

ROOT = Path(__file__).resolve().parent
HELPERS = {"catalog", "tape", "replayrun", "matrix", "native"}
CHECKS = sorted(f.stem for f in ROOT.glob("*.lua") if f.stem not in HELPERS)


def run_case(args, entry):
    locale, check = entry
    auto = "zh" if (args.game / "src/zh/media.lua").is_file() else "ja"
    language = auto if locale == "default" else locale
    with tempfile.TemporaryDirectory(prefix="ctc-tests-") as temp:
        env = {
            k: v
            for k, v in os.environ.items()
            if not k.startswith("CTC_") and k not in {"RISK", "SKIPSEEK"}
        }
        env.update(
            HOME=temp,
            TEMP=temp,
            TMP=temp,
            TMPDIR=temp,
            SDL_AUDIODRIVER="dummy",
            CTC_EXPECT_LOCALE=language,
        )
        if locale != "default":
            env["CTC_LANG"] = language
        command = [args.luajit, str(ROOT / (check + ".lua"))]
        result = subprocess.run(
            command,
            cwd=args.game,
            env=env,
            stdout=subprocess.PIPE,
            stderr=subprocess.STDOUT,
            timeout=300,
            text=True,
            encoding="utf-8",
            errors="replace",
        )
    if result.returncode:
        print(f"FAIL {locale} / {check}\n{result.stdout}", flush=True)
        return False
    print(f"ok {locale} / {check}", flush=True)
    return True


def main():
    p = argparse.ArgumentParser(description=__doc__)
    p.add_argument("game", type=Path)
    p.add_argument("--lang", choices=["all", "default", "ja", "zh"], default="all")
    p.add_argument("--only", nargs="+", choices=CHECKS)
    p.add_argument("--workers", type=int, default=3)
    p.add_argument("--luajit", default="luajit")
    args = p.parse_args()
    if not (args.game / "src/compiled/packages.lua").is_file():
        p.error("Expected a built game directory")
    if not shutil.which(args.luajit):
        p.error("LuaJIT not found")
    zh = (args.game / "src/zh/media.lua").is_file()
    if args.lang == "zh" and not zh:
        p.error("Build with --zh-hans or --zh to test Simplified Chinese")
    if args.workers < 1:
        p.error("Need at least one worker")
    auto = ["default", "ja"] if zh else ["default"]
    locales = auto if args.lang == "all" else [args.lang]
    jobs = [(lang, test) for lang in locales for test in args.only or CHECKS]
    with ThreadPoolExecutor(args.workers) as pool:
        results = list(pool.map(lambda j: run_case(args, j), jobs))
    print(f"{sum(results)}/{len(results)} checks passed")
    if not all(results):
        raise SystemExit(1)


if __name__ == "__main__":
    main()
