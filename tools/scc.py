"""Build an optional Another Last Word catalogue from a local SCC ZIP."""

import hashlib
import re
from pathlib import Path
from zipfile import ZipFile

from compiler import Error, Parser, Transpiler, normalized, walk
from game_data import write_lua
from inputs import CHINESE

SCC_201 = "75111266d299a315a36e072fe05226728f53c4ad42458d866948699b2a95a20c"
# Version, archive root, script encoding, LW level, LW count.
PACKAGES = {
    CHINESE: ("1.00", "thc-cn/", "gbk", 6, 28),
    SCC_201: ("2.01", "thC_SCC/th_dnh/", "cp932", 8, 29),
}
ACTOR = re.compile(r"SCC_[a-zA-Z0-9]+\.dnh")
INCLUDE = re.compile(r'^\s*#include_script\s+"\.\\(SCC_\w+\.dnh)"\s*$', re.MULTILINE)
ROOT = "script/thC/"


def tables(text):
    result = {}
    for stmt in Parser("SCC_spell.dnh", text).statements():
        if stmt.op == "var":
            key, value = stmt.args
            if key in ("asBoss", "aanSpell") and value[0] == "array":
                result[key] = value[1]
    if len(result) != 2:
        raise ValueError("Missing SCC index")
    return result["asBoss"], result["aanSpell"]


def catalogue(text, level, count):
    bosses, spells = tables(text)
    # SCC's array is one-based after a placeholder. The comments and #Title
    # fields repeat several numbers, including the last entry of R2.01.
    rows = []
    for number, entry in enumerate(spells[1:], 1):
        values = entry[1]
        if entry[0] != "array" or len(values) != 5 or any(v[0] != "num" for v in values):
            raise ValueError(f"Invalid SCC row {number}")
        actor, difficulty, _, ref, music = (int(v[1]) for v in values)
        if number <= 388:
            continue
        if not (0 <= ref < len(bosses)):
            raise ValueError(f"Invalid SCC reference {number}")
        path = bosses[ref]
        if path[:2] != ("op", "~") or path[3][0] != "text":
            raise ValueError(f"Invalid SCC path {number}")
        filename = path[3][1]
        if not ACTOR.fullmatch(filename):
            continue
        if number != 389 + len(rows) or difficulty != level or not 0 <= actor <= 28:
            raise ValueError(f"Unexpected SCC layout at {number}")
        rows.append(
            {"number": number, "actor": actor, "level": level, "file": filename, "music": music}
        )
    if len(rows) != count or len({item["file"] for item in rows}) != count:
        raise ValueError(f"Expected {count} distinct SCC entries")
    return rows


def parse_scripts(files, cards, base):
    modules = {}
    included = set()
    base_names = {path.lower() for path in base.files}

    def expand(match):
        name = match[1]
        if name in included or name not in files or "#include_script" in files[name]:
            raise ValueError(f"Bad SCC subscript reference: {name}")
        included.add(name)
        return "\n" + files[name] + "\n"

    def parse(name, script):
        key = ROOT + name
        p = Parser(key, script)
        code = p.statements()
        modules[key] = p.meta, code
        return p.meta, code

    for card in cards:
        name = card.pop("file")
        if name not in files:
            raise ValueError(f"Missing SCC actor {name}")
        # Danmakufu resolves CreateShotFromScript in the main actor's namespace.
        meta, body = parse(name, INCLUDE.sub(expand, files[name]))
        scripts = [s.args[1] for s in body if s.op == "script"]
        if not any(s.op == "script" and s.args[:2] == ["script_enemy_main", ""] for s in body):
            raise ValueError(f"Missing SCC entry point {name}")
        if len(set(scripts)) != len(scripts):
            raise ValueError(f"Duplicate SCC script in {name}")
        card["path"] = (ROOT + name).lower()
        card["title"] = meta["#Text"][0]
    for name in sorted(files.keys() - included):
        if ROOT + name not in modules:
            _, body = parse(name, files[name])
            if any(s.op == "script" for s in body):
                raise ValueError(f"Unreferenced SCC script {name}")
    available = base_names | {name.lower() for name in modules}
    for key, (_, body) in modules.items():
        if key.lower() in base_names:
            raise ValueError(f"Conflicting SCC path {key}")
        for stmt in walk(body):
            if stmt.op == "include" and normalized(stmt.args[0], key) not in available:
                raise ValueError(f"Missing include for {key}: {stmt.args[0]}")
    return modules


def compile_extra(archive, spec, base, dest):
    version, prefix, encoding, level, count = spec
    root = prefix + ROOT

    def read(name):
        return archive.read(root + name).decode(encoding).replace("\r", "")

    if "R" + version not in read("SCC.dnh"):
        raise ValueError(f"Expected SCC R{version}")
    cards = catalogue(read("SCC/SCC_spell.dnh"), level, count)
    names = [
        p[len(root) :]
        for p in archive.namelist()
        if p.startswith(root) and ACTOR.fullmatch(p[len(root) :])
    ]
    if len({name.lower() for name in names}) != len(names):
        raise ValueError("Duplicate SCC paths")
    files = {name: read(name) for name in names}
    extra = Transpiler(parse_scripts(files, cards, base))
    extra.functions.update(base.functions)
    extra.api.update(base.api)
    extra.generate(dest, prefix="scc.")
    description = re.search(r"\[\s*//\s*389\s*\n([^\]]*)\]", read("SCC/SCC_text.dnh"))
    lines = re.findall(r'"([^"]+)"', description[1]) if description else []
    write_lua(
        dest / "index.lua", {"version": version, "cards": cards, "description": "\n".join(lines)}
    )
    print(f"SCC R{version}: {len(cards)} Another Last Words")


def build(path, base, dest):
    with Path(path).open("rb") as stream:
        digest = hashlib.file_digest(stream, "sha256").hexdigest()
        if digest not in PACKAGES:
            raise ValueError(f"Unsupported SCC ZIP. SHA-256 {digest}")
        stream.seek(0)
        with ZipFile(stream) as archive:
            try:
                compile_extra(archive, PACKAGES[digest], base, dest)
            except (Error, KeyError, IndexError) as exc:
                raise ValueError(f"Invalid SCC input: {exc}") from exc
