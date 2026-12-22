"""Record in one build and compare every replay tick in another build."""

from pathlib import Path
import argparse
import collections
import concurrent.futures
import hashlib
import itertools
import os
import shutil
import subprocess
import tempfile
import time

TESTS = Path(__file__).resolve().parent
MODES = ("main", "extra", "stage", "spell")


def arguments():
    p = argparse.ArgumentParser(description=__doc__)
    p.add_argument("record", type=Path)
    p.add_argument("play", type=Path)
    p.add_argument("output", type=Path, help="New directory for per-case results")
    p.add_argument("--mode", choices=MODES, nargs="+", default=MODES)
    p.add_argument("--lang", choices=["ja", "zh"], default="ja")
    p.add_argument("--legacy-input", action="store_true", help="Record with the pre-F9 input rules")
    p.add_argument("--workers", type=int, default=4)
    p.add_argument("--luajit", default="luajit")
    p.add_argument("--one", type=int, metavar="N", help="Only spell N (1..388), all four ships")
    a = p.parse_args()
    if a.one is not None:
        if not 1 <= a.one <= 388:
            p.error("Spell must be between 1 and 388")
        a.mode = ["spell"]
    if a.workers < 1:
        p.error("Need at least one worker")
    if not shutil.which(a.luajit):
        p.error("LuaJIT not found")
    for game in [a.record, a.play]:
        if not (game / "src/compiled/packages.lua").is_file():
            p.error(f"Not a built game: {game}")
        if a.lang == "zh" and not (game / "src/zh/media.lua").is_file():
            p.error("The Chinese translation is not installed in both games")
    return a


def environment(folder, lang, risk):
    env = {k: v for k, v in os.environ.items() if not k.startswith("CTC_") and k != "RISK"}
    env.update(TMPDIR=folder, HOME=folder, CTC_LANG=lang, SDL_AUDIODRIVER="dummy")
    if risk:
        env["RISK"] = "1"
    return env


def catalog(a):
    with tempfile.TemporaryDirectory(prefix="ctc-list-") as t:
        raw = subprocess.check_output(
            [a.luajit, str(TESTS / "catalog.lua")],
            cwd=a.record,
            env=environment(t, a.lang, False),
            text=True,
            timeout=60,
        )
    spells = [tuple(map(int, line.split())) for line in raw.splitlines()]
    if len(spells) != 388 or {i for i, _, _ in spells} != set(range(388)):
        raise RuntimeError("Invalid practice list")
    return spells


def cases(args):
    modes = set(args.mode)
    if "main" in modes:
        for route, level, ship in itertools.product(range(4), range(4), range(1, 5)):
            yield "main", (-1, level, route, ship, 0)
    if "extra" in modes:
        for stage, ship in itertools.product((10, 11), range(1, 5)):
            yield "extra", (stage, stage - 10, 0, ship, 0)
    if "stage" in modes:
        for stage in range(6):
            for route, level, ship in itertools.product(
                range(4) if stage < 3 else (0,), range(4), range(1, 5)
            ):
                yield "stage", (stage, level, route, ship, 0)
    if "spell" in modes:
        for i, level, route in catalog(args):
            if args.one is not None and i + 1 != args.one:
                continue
            for ship in range(1, 5):
                yield "spell", (7, level, route, ship, i)


def run(args, entry):
    mode, case, risk = entry
    label = ("risk_" if risk else "safe_") + mode + "_" + "_".join(map(str, case))
    path = args.output / (label + ".log")
    with (
        tempfile.TemporaryDirectory(prefix="ctc-comparison-") as d,
        path.open("x", encoding="utf-8") as f,
    ):
        env = environment(d, args.lang, risk)
        if not args.legacy_input:
            env["CTC_TAPE_F9"] = "1"
        for operation, base in [("record", args.record), ("play", args.play)]:
            try:
                subprocess.run(
                    [args.luajit, str(TESTS / "tape.lua"), operation, d, *map(str, case)],
                    cwd=base,
                    env=env,
                    timeout=900,
                    stdout=f,
                    stderr=subprocess.STDOUT,
                    check=True,
                )
            except (subprocess.CalledProcessError, subprocess.TimeoutExpired) as error:
                print(operation, error, file=f)
                print("FAILED", label, operation, flush=True)
                return "fail"
        print("STATE", hashlib.sha256((Path(d) / "signature.dat").read_bytes()).hexdigest(), file=f)
        print("PASS", file=f)
    return "ok"


def main():
    args = arguments()
    base = list(cases(args))
    jobs = [(mode, case, risk) for risk in [False, True] for mode, case in base]
    args.output.mkdir(parents=True, exist_ok=False)
    print(f"Checking {len(jobs)} replays", flush=True)
    start = time.monotonic()
    tally = collections.Counter()
    with concurrent.futures.ThreadPoolExecutor(max_workers=args.workers) as pool:
        results = [pool.submit(run, args, j) for j in jobs]
        for n, f in enumerate(concurrent.futures.as_completed(results), 1):
            tally[f.result()] += 1
            if n % 100 == 0 or n == len(jobs):
                print(f"{n}/{len(jobs)}  {time.monotonic() - start:.1f} s  {dict(tally)}", flush=True)
    if tally["fail"]:
        raise SystemExit(1)


if __name__ == "__main__":
    main()
