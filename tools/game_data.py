"""Tables shared by the Japanese build and the optional translation."""

import json
import re
import struct
from pathlib import Path

TOKENS = re.compile(r'//[^\n]*|/\*.*?\*/|"([^"]*)"', re.DOTALL)


def literals(source):
    return [m[1] for m in TOKENS.finditer(source) if m[1] and not m[1].isascii()]


def common_data(data: bytes, *, encoding="cp932", max_depth=32) -> dict:
    if not data.startswith(b"COMMON_DATA\0"):
        raise ValueError("Invalid COMMON_DATA header")
    offset = 12

    def read(fmt="<I"):
        nonlocal offset
        (value,) = struct.unpack_from(fmt, data, offset)
        offset += struct.calcsize(fmt)
        return value

    def value(depth=0):
        if depth >= max_depth:
            raise ValueError("COMMON_DATA nesting limit exceeded")
        tag = read()
        if tag == 0:
            return read("<d")
        if tag == 1:
            return bool(read("<B"))
        if tag == 3:
            return [value(depth + 1) for _ in range(read())]
        raise ValueError(f"Unknown COMMON_DATA type {tag} at byte {offset - 4}")

    table = {}
    for _ in range(read()):
        size = read()
        key = data[offset : offset + size].decode(encoding)
        offset += size
        if key in table:
            raise ValueError(f"Duplicate COMMON_DATA key {key!r}")
        table[key] = value()
    if offset != len(data):
        raise ValueError("Trailing COMMON_DATA bytes")
    return table


def write_lua(path: Path, table, *, multiline=False):
    # Keep each pack's original whitespace for byte-identical rebuilds.
    newline = "\n" if multiline else ""

    def encode(value):
        if isinstance(value, dict):
            rows = (f"[{encode(k)}]={encode(v)}" for k, v in value.items())
            return "{" + newline + ",\n".join(rows) + newline + "}"
        if isinstance(value, (tuple, list)):
            return "{" + ",".join(map(encode, value)) + "}"
        if isinstance(value, float) and value.is_integer():
            return str(int(value))
        if isinstance(value, (float, int)) and not isinstance(value, bool):
            return str(value)
        return json.dumps(value, ensure_ascii=False)

    path.write_text("return " + encode(table) + "\n", encoding="utf-8", newline="\n")


def font_array(source: str, key: str) -> list[int]:
    match = re.search(r"let CL_FONT_" + key + r"\s*=\s*\[([^\]]+)", source)
    if not match:
        raise ValueError(f"Missing font array {key}")
    return [int(n) for n in re.findall(r"\d+", match[1])]


def font_gaps(source: str):
    offsets = font_array(source, "SJIS_GAPPOS")
    sizes = font_array(source, "SJIS_GAPLEN")
    return list(zip(offsets, sizes, strict=True))


def glyph_position(code: int, gaps):
    for start, size in gaps:
        if code > start:
            code -= size
    sheet, index = divmod(code, 51 * 48)
    return sheet, index % 51 * 20, index // 51 * 21
