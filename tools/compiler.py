"""Compile the authenticated CTC 2.01 script subset into LuaJIT functions."""

from pathlib import Path
from collections import Counter
import argparse, re, sys, json, tempfile
from dataclasses import dataclass

TYPES = "script_stage_main script_enemy_main script_player_main script_enemy script_shot script_event script_spell".split()
BINARY = {
    k: p
    for p, ks in enumerate(["||", "&&", "== !=", "< <= > >=", "+ - ~", "* / %", "^"])
    for k in ks.split()
}
ASSIGN = "= += -= *= /= %= ~= ++ --".split()
LEX = re.compile(
    r"""\s+|//[^\n]*|/\*.*?\*/|\#include_function\s*"[^"]*"|\#\w+\s*\[[^\]]*\]|\#\w+|"[^"]*"|'[^']*'|\w*[a-zA-Z_]\w*|\d+(?:\.(?!\.)\d*)?|\.\.|\.\d+|\+\+|--|\&\&|\|\||[=!><+*/%~\-]=|.""",
    re.S,
)


def q(s):
    return json.dumps(s, ensure_ascii=False)


def ident(s):
    return bool(re.match("^[A-Za-z_]\\w*$", s))


class Error(Exception):
    pass


@dataclass
class Stmt:
    op: str
    args: tuple
    line: int


class Parser:
    def __init__(self, name, s):
        self.name = name
        self.src = s
        self.t = []
        self.loc = []
        self.meta = {}
        self.i = 0
        line = 1
        for m in LEX.finditer(s.lstrip("\ufeff")):
            w = m[0]
            n = line
            line += w.count("\n")
            if w.isspace() or w.startswith("//") or w.startswith("/*"):
                continue
            if w.startswith("#") and not w.startswith("#include"):
                if w == "#ScriptNextStep":
                    self.meta.setdefault(w, []).append(len(self.meta.get("#ScriptPath", [])))
                elif "[" in w:
                    k, v = w.split("[", 1)
                    self.meta.setdefault(k.strip(), []).append(v.rstrip("]").strip())
                continue
            self.t.append(w)
            self.loc.append(n)
        self.t += ["<end>"] * 3
        self.loc += [line] * 3

    def look(self):
        return self.t[self.i]

    def take(self, s=None):
        v = self.look()
        if (s and v != s) or v == "<end>":
            self.err(s)
        self.i += 1
        return v

    def err(self, s):
        raise Error(
            "%s:%d expected %s, got %s in %s"
            % (
                self.name,
                self.loc[self.i],
                s,
                self.look(),
                self.src.split("\n")[self.loc[self.i] - 1][:110].strip(),
            )
        )

    def match(self, s):
        if self.look() != s:
            return False
        self.i += 1
        return True

    def identifier(self):
        if not ident(self.look()):
            self.err("identifier")
        return self.take()

    def many(self, end, read):
        a = []
        while self.look() != end:
            a.append(read())
            if not self.match(","):
                break
        self.take(end)
        return a

    def expr(self, prec=0):
        w = self.take()
        if w in ("-", "+", "!"):
            a = ("unary", w, self.expr(7))
        elif w == "(":
            a = self.expr()
            self.take(")")
        elif w == "|":
            a = ("abs", self.expr())
            self.take("|")
        elif w == "[":
            a = ("array", self.many("]", self.expr))
        elif w[0] in ('"', "'") and len(w) >= 2:
            a = ("text", w[1:-1])
        elif re.fullmatch(r"[0-9]+(?:\.[0-9]*)?|\.[0-9]+", w):
            a = ("num", w)
        elif w in ("true", "false"):
            a = ("bool", w)
        elif ident(w):
            a = ("call", w, self.many(")", self.expr)) if self.match("(") else ("id", w)
        else:
            self.i -= 1
            self.err("expression")
        while self.match("["):
            idx = self.expr()
            a = ("slice", a, idx, self.expr()) if self.match("..") else ("at", a, idx)
            self.take("]")
        while BINARY.get(self.look(), -1) >= prec:
            op = self.take()
            a = ("op", op, a, self.expr(BINARY[op] + (op != "^")))
        return a

    def cond(self):
        self.take("(")
        a = self.expr()
        self.take(")")
        return a

    def block(self):
        self.take("{")
        a = self.statements("}")
        self.take("}")
        return a

    def namearg(self):
        self.match("let")
        return self.identifier()

    def statements(self, stop="<end>"):
        a = []
        while self.look() != stop:
            if self.match(";"):
                continue
            n = self.loc[self.i]
            op, *args = self.statement()
            a.append(Stmt(op, args, n))
            self.match(";")
        return a

    def statement(self):
        start = self.i
        w = self.take()
        if w.startswith("#include"):
            if '"' not in w:
                self.i = start
                self.err("quoted include path")
            return ("include", w.split('"')[1])
        if w in TYPES:
            name = self.identifier() if self.look() != "{" else ""
            return ("script", w, name, self.block())
        if w in ("@", "function", "task"):
            name = self.identifier()
            args = self.many(")", self.namearg) if self.match("(") else []
            return ("fn", w, name, args, self.block())
        if w == "let":
            name = self.identifier()
            return ("var", name, self.expr() if self.match("=") else None)
        if w == "local":
            return ("local", self.block())
        if w == "if":
            c = self.cond()
            b = self.block()
            other = None
            if self.match("else"):
                if self.look() == "if":
                    other = [Stmt("if", self.statement()[1:], self.loc[self.i])]
                else:
                    other = self.block()
            return ("if", c, b, other)
        if w in ("loop", "while", "times"):
            c = self.cond() if self.look() == "(" else None
            if w != "loop":
                self.match("loop")
            return ("while" if w == "while" else "loop", c, self.block())
        if w in ("ascent", "descent"):
            self.take("(")
            name = self.namearg()
            self.take("in")
            a = self.expr()
            self.take("..")
            b = self.expr()
            self.take(")")
            self.match("loop")
            return (w, name, a, b, self.block())
        if w == "alternative":
            c = self.cond()
            cases = []
            while self.match("case"):
                self.take("(")
                cs = self.many(")", self.expr)
                cases.append((cs, self.block()))
            other = self.block() if self.match("others") else None
            return ("alt", c, cases, other)
        if w in ("break", "yield"):
            return (w,)
        if w == "return":
            return ("return", None if self.look() in (";", "}") else self.expr())
        self.i = start
        a = self.expr()
        if self.look() in ASSIGN:
            target = a
            while target[0] == "at":
                target = target[1]
            if target[0] != "id":
                self.i = start
                self.err("assignment target")
            op = self.take()
            return ("assign", a, op, None if op in ("++", "--") else self.expr())
        if a[0] not in ("id", "call"):
            self.i = start
            self.err("call or assignment")
        return ("do", a)


def parse(base):
    files = {}
    errors = []
    # WindowsPath sorts without case. Unit numbers and patch targets must
    # follow the same case-sensitive component order on both platforms.
    for f in sorted(base.rglob("*"), key=lambda p: p.relative_to(base).parts):
        name = f.relative_to(base).as_posix()
        if f.suffix.lower() != ".dnh" or not name.startswith(
            ("script/thC/", "lib/", "player/THC_MARISA/", "img/", "se/")
        ):
            continue
        s = f.read_text(encoding="utf-8")
        if "#UserShotData" in s or "#PlayerShotData" in s or name.endswith("shot_All_Delete.dnh"):
            continue
        if name == "script/thC/SuikaBL.dnh" and s.startswith("[\n"):
            s = s[1:]
        # Ran can time out on the exact tick her last barrier spawns.
        # A zero-life phase must not replace the still-active shadow order
        # with the empty list for phase two. Ignore late sibling notifications
        # once the current order has no entry left after its sentinel.
        if name == "script/thC/LW_Ran.dnh":
            for at, guard in (
                ("while( m_nPhase == 0 ){ yield; }", " if( GetLife() <= 0 ){ return; }"),
                (
                    "ascent( let i in 0 .. length( anBeatShadowArray ) ){",
                    " if( length( m_anShadowArray ) <= 1 ){ nReset = 1; break; }",
                ),
            ):
                if s.count(at) != 1:
                    raise Error("Unexpected Ran task: " + at)
                s = s.replace(at, at + guard)
        p = Parser(name, s)
        try:
            ast = p.statements()
            files[name] = (p.meta, ast)
        except Error as ex:
            errors.append(str(ex))
    if errors:
        raise Error(f"{len(errors)} invalid script(s)\n" + "\n".join(errors))
    if not files:
        raise Error("No DNH scripts in the supported directories")
    print("parsed", len(files), "errors", len(errors))
    return files


from posixpath import normpath, dirname


def walk(x):
    if isinstance(x, Stmt):
        yield x
        yield from walk(x.args)
    elif isinstance(x, (list, tuple)):
        for i in x:
            yield from walk(i)


def exprs(x):
    if isinstance(x, Stmt):
        yield from exprs(x.args)
    elif isinstance(x, (list, tuple)):
        if x and isinstance(x[0], str) and x[0] in ("call", "at", "id", "op", "num"):
            yield x
        for i in x:
            yield from exprs(i)


def normalized(path, relative=""):
    n = path.replace("\\", "/")
    return normpath(dirname(relative) + "/" + n if n.startswith(".") else n).lstrip("/").lower()


# Non-local DNH names normally live directly on the actor for interop with
# FLAN and the bridge. A script may also declare unrelated variables named
# like actor state (o_04 uses x/y as atlas offsets, angle for its orbit).
# Encode those in a key space a source identifier can never spell.
ACTOR_FIELDS = set(
    """
 w path kind sub closure seen tasks spareTasks x y speed angle arg parent age hp
 rate brate inv delay show auto limit bonus lifeEnd hitCount circles targets
 visual draw incCount final dead id isBoss sequence seqpos lifeBar marker last duration
 captured award failed misses vanished timeout dying postEnd bonusAt maxhp flash
 motion relative rx ry tint alpha hit script ally owner t pic r fade fadeMax
 layer damage laser len width points trail plan shotTint plans shotDirection
 defaultHit explicitAlpha resist toItem events children source timer
""".split()
)


def field(name):
    return "e[" + q("dnh:" + name) + "]" if name in ACTOR_FIELDS else "e." + name


class Transpiler:
    def __init__(self, files):
        self.files = files
        self.functions = {s.args[1] for _, a in files.values() for s in walk(a) if s.op == "fn"}
        self.calls = Counter(x[1] for _, a in files.values() for x in exprs(a) if x[0] == "call")
        self.api = set(self.calls) - self.functions
        self.vars = Counter(s.args[0] for _, a in files.values() for s in walk(a) if s.op == "var")
        self.i = 0
        self.symbols = []
        self.out = []
        self.indent = 0
        self.uses = Counter()
        self.moduleNames = {}
        self.allnames = {n.lower(): n for n in files}

    def uid(self, prefix="T"):
        self.i += 1
        return prefix + str(self.i)

    def push(self):
        self.symbols.append({})

    def pop(self):
        self.symbols.pop()

    def decl(self, name, t="val"):
        self.symbols[-1][name] = (t, "_" + name)
        return "_" + name

    def lookup(self, name):
        for scope in reversed(self.symbols):
            if name in scope:
                return scope[name]
        return None, None

    def call(self, name, args):
        ty, v = self.lookup(name)
        if ty == "fn":
            return v + "(e" + (" ," + ",".join(args) if args else "") + ")"
        if name == "pi":
            return "math.pi"
        self.uses[name] += 1
        return "e:" + name + "(" + ",".join(args) + ")"

    def name(self, n):
        ty, v = self.lookup(n)
        if ty in ("val", "pre"):
            return v
        if ty == "fn" or n in self.functions or n in self.api or n == "pi":
            return self.call(n, [])
        return field(n)

    def ex(self, t):
        if not t:
            return "0"
        typ, *a = t
        v = self.ex
        if typ == "num":
            return a[0]
        if typ == "text":
            return q(a[0])
        if typ == "bool":
            return a[0]
        if typ == "array":
            return "{" + ",".join(v(x) for x in a[0]) + "}"
        if typ == "id":
            return self.name(a[0])
        if typ == "call":
            return self.call(a[0], [v(x) for x in a[1]])
        if typ == "at":
            return "at(" + v(a[0]) + "," + v(a[1]) + ")"
        if typ == "slice":
            return "slice(" + ",".join(v(x) for x in a) + ")"
        if typ == "abs":
            return "math.abs(" + v(a[0]) + ")"
        if typ == "unary":
            op, x = a
            return (
                "(not B.truth(" + v(x) + "))"
                if op == "!"
                else "(- " + v(x) + ")"
                if op == "-"
                else v(x)
            )
        if typ == "op":
            op, x, y = a
            xx, yy = v(x), v(y)
            if op in ("+", "-"):
                return ("B.add(" if op == "+" else "B.sub(") + xx + "," + yy + ")"
            if op in ("&&", "||"):
                return (
                    "(B.truth("
                    + xx
                    + ") "
                    + ("and" if op == "&&" else "or")
                    + " B.truth("
                    + yy
                    + "))"
                )
            if op == "~":
                return "cat(" + xx + "," + yy + ")"
            if op == "%":
                return "mod(" + xx + "," + yy + ")"
            if op in ("==", "!=") and ((x and x[0] == "array") or (y and y[0] == "array")):
                return ("not " if op == "!=" else "") + "eq(" + xx + "," + yy + ")"
            op = {"!=": "~=", "&&": "and", "||": "or"}.get(op, op)
            return "(" + xx + " " + op + " " + yy + ")"
        raise Error(str(t))

    def write(self, s):
        self.out.append(" " * self.indent + s)

    def block(self, body):
        self.push()
        self.indent += 1
        nested = []
        for st in body:
            if st.op == "fn":
                name = st.args[1]
                if name not in nested:
                    nested.append(name)
                    self.decl(name, "fn")
        if nested:
            for st in body:
                if st.op == "var" and st.args[0] not in nested:
                    nested.append(st.args[0])
                    self.decl(st.args[0], "pre")
            self.write("local " + ",".join("_" + x for x in nested))
        # Nested functions are captured by subsequent calls and may also be declared after use.
        remaining = [st for st in body if st.op == "fn"]
        for st in body:
            if st.op == "fn":
                if st not in remaining:
                    continue
                remaining.remove(st)
            elif remaining:
                names = {item[1] for item in exprs(st) if item[0] in ("id", "call")}
                if any(fn.args[1] in names for fn in remaining):
                    for fn in remaining:
                        self.statement(fn)
                    remaining = []
            self.statement(st)
        self.indent -= 1
        self.pop()

    def fn(self, st, top=False):
        kind, name, args, body = st.args
        if kind == "@" and body and body[-1].op == "yield":
            body = body[:-1]
        var = "F." + name if top else "_" + name
        self.push()
        sig = "e" + "".join("," + self.decl(n) for n in args)
        if kind == "task":
            self.write("do")
            self.write("local function work(" + sig + ")")
            self.write("repeat")
            self.block(body)
            self.write("until true")
            self.write("end")
            self.write(var + "=function(e,...) return spawn(e,work,...) end")
            self.write("end")
        else:
            self.write(var + "=function(" + sig + ")")
            self.write("repeat")
            self.block(body)
            self.write("until true end")
        self.pop()

    def statement(self, st, top=False):
        op, a = st.op, st.args
        v = self.ex
        w = self.write
        if op == "fn":
            return self.fn(st, top)
        if op == "var":
            name, t = a
            val = v(t)
            if top:
                dest = field(name)
            elif self.symbols[-1].get(name, ("", ""))[0] == "pre":
                dest = "_" + name
            else:
                dest = "local " + self.decl(name)
            w(dest + "=" + val)
        elif op == "include":
            w("inc(e," + q(a[0]) + ")")
        elif op == "yield":
            w("yield(1)")
        elif op == "break":
            w("do break end")
        elif op == "return":
            w("do return " + (v(a[0]) if a[0] else "") + " end")
        elif op == "local":
            w("do")
            self.block(a[0])
            w("end")
        elif op in ("loop", "while"):
            c, body = a
            if c is None:
                w("while true do")
            elif op == "while":
                w("while B.truth(" + v(c) + ") do")
            else:
                w("for " + self.uid() + "=1,math.ceil(" + v(c) + ") do")
            self.block(body)
            w("end")
        elif op in ("ascent", "descent"):
            name, m, n, body = a
            lo = v(m)
            hi = v(n)
            self.push()
            c = self.decl(name)
            seq = (
                lo + ",math.ceil(" + hi + ")-1"
                if op == "ascent"
                else "math.ceil(" + hi + ")-1," + lo + ",-1"
            )
            w("for " + c + "=" + seq + " do")
            self.block(body)
            w("end")
            self.pop()
        elif op == "if":
            cond, b, other = a
            w("if B.truth(" + v(cond) + ") then")
            self.block(b)
            if other:
                w("else")
                self.block(other)
            w("end")
        elif op == "alt":
            cond, branches, other = a
            nm = self.uid("case")
            w("do local " + nm + "=" + v(cond))
            for i, (values, b) in enumerate(branches):
                tests = " or ".join(nm + "==" + v(val) for val in values)
                w(("if " if i == 0 else "elseif ") + tests + " then")
                self.block(b)
            if other:
                w("else")
                self.block(other)
            w("end end")
        elif op == "do":
            if a[0][0] == "id":
                w(self.call(a[0][1], []))
            else:
                w(v(a[0]))
        elif op == "assign":
            lhs, s, rhs = a
            if s in ("++", "--"):
                rhs = ("num", "1")
            if s != "=":
                rhs = ("op", s[0], lhs, rhs)
            index = []
            while lhs[0] == "at":
                index.append(v(lhs[2]))
                lhs = lhs[1]
            assert lhs[0] == "id", lhs
            nm = v(lhs)
            val = v(rhs)
            if index:
                val = "put(" + nm + "," + val + "," + ",".join(reversed(index)) + ")"
            w(nm + "=" + val)
        else:
            raise Error(str(st))

    def module(self, n, kind, body):
        self.out = []
        self.symbols = []
        self.indent = 0
        self.write("-- " + n + " " + kind)
        self.write('local B=require("bridge")')
        self.write(
            "local at,slice,cat,mod,put,eq,spawn,inc,yield=B.at,B.slice,B.cat,B.mod,B.put,B.eq,B.spawn,B.include,coroutine.yield"
        )
        self.write("local F={}")
        for st in body:
            if st.op == "fn":
                self.fn(st, True)
        self.write("local function init(e)")
        for st in body:
            if st.op != "fn":
                self.statement(st, True)
        self.write("end")
        deps = [st.args[0] for st in body if st.op == "include"]
        self.write(
            "return {init=init,F=F,inc={" + ",".join(q(x) for x in deps) + "},file=" + q(n) + "}"
        )
        return "\n".join(self.out) + "\n"

    def boss_bars(self, seq, meta):
        # Danmakufu reads the first SetLife in each main script before the
        # fight starts. Later SetLife calls can belong to summoned enemies.
        stops = set(meta.get("#ScriptNextStep", []))
        groups = []
        for i, path in enumerate(seq):
            if i == 0 or i in stops:
                groups.append([])
            ast = self.files[self.allnames[path]][1]
            main = next(
                st.args[2] for st in ast if st.op == "script" and st.args[0] == "script_enemy_main"
            )
            value = next((a[2][0] for a in exprs(main) if a[:2] == ("call", "SetLife")), None)
            if not value or value[0] != "num" or int(value[1]) <= 0:
                raise Error("Expected a literal starting life in " + path)
            groups[-1].append(int(value[1]))
        # A trailing #ScriptNextStep (EX and PH) does not start another bar.
        return groups

    def generate(self, dest, *, prefix=""):
        dest.mkdir(parents=True, exist_ok=True)
        db = {}
        bars = {}
        idx = 0
        for n, (meta, ast) in self.files.items():
            scripts = [st.args for st in ast if st.op == "script"]
            if not scripts and ast:
                scripts = [("include", "", ast)]
            group = {}
            for typ, name, b in scripts:
                idx += 1
                key = "u%04d" % idx
                s = self.module(n, typ, b)
                (dest / (key + ".lua")).write_text(s, encoding="utf-8", newline="\n")
                group[name] = [prefix + key, typ]
            if group:
                db[n.lower()] = group
            elif meta.get("#ScriptPath"):
                seq = [normalized(a, n) for a in meta["#ScriptPath"]]
                db[n.lower()] = seq
                bars[n.lower()] = self.boss_bars(seq, meta)

        def lua(v):
            if isinstance(v, list):
                return "{" + ",".join(lua(x) for x in v) + "}"
            if isinstance(v, dict):
                return "{" + ",".join("[" + q(k) + "]=" + lua(x) for k, x in v.items()) + "}"
            if isinstance(v, int):
                return str(v)
            return q(v)

        def package(k, v):
            if k in bars:
                return "{" + ",".join(map(q, v)) + ",bars=" + lua(bars[k]) + "}"
            return lua(v)

        (dest / "packages.lua").write_text(
            "return {\n"
            + "\n".join("[" + q(k) + "]=" + package(k, v) + "," for k, v in db.items())
            + "\n}\n",
            encoding="utf-8",
            newline="\n",
        )
        (dest / "api.txt").write_text(
            "\n".join(
                "%5d %s" % (v, k) for k, v in self.uses.most_common() if k not in self.functions
            )
            + "\n",
            encoding="utf-8",
            newline="\n",
        )
        print("units", idx, "paths", len(db))


def main():
    args = argparse.ArgumentParser(description=__doc__)
    args.add_argument(
        "input", type=Path, help="Directory containing lib, player or script/thC (UTF-8)"
    )
    args.add_argument("output", type=Path, help="New directory for the compiled units")
    options = args.parse_args()
    destination = options.output
    try:
        scripts = parse(options.input)
        if destination.is_symlink() or (
            destination.exists() and (not destination.is_dir() or any(destination.iterdir()))
        ):
            raise Error(f"Choose a new or empty output directory: {destination}")
        destination.parent.mkdir(parents=True, exist_ok=True)
        with tempfile.TemporaryDirectory(dir=destination.parent, prefix=".compile-") as work:
            out = Path(work) / "units"
            Transpiler(scripts).generate(out)
            if destination.exists():
                destination.rmdir()  # Windows cannot rename onto even an empty directory.
            out.rename(destination)
    except (Error, OSError, UnicodeError) as problem:
        print(str(problem), file=sys.stderr)
        return 1
    return 0


if __name__ == "__main__":
    raise SystemExit(main())
