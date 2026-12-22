"""Inputs for the desktop build."""

import hashlib
from pathlib import Path

JAPANESE = "df4d89e14d801e4b4e5c4bec11e08c5b064a138022479946a20432dc2514af33"
CHINESE = "2d9788a253e12e1324f74cdfa15e3b1cb529d7ed62d9d5460e224f65f8442c18"

# Only ship these modules. The font builder scans the same files for UI text.
RUNTIME_MODULES = (
    "audio",
    "bridge",
    "choice",
    "combat",
    "display",
    "drawapi",
    "feedback",
    "gfx",
    "input",
    "keys",
    "language",
    "main",
    "numerals",
    "packcheck",
    "profile",
    "progressview",
    "replay",
    "replaymenu",
    "replayname",
    "replayview",
    "runmenu",
    "runview",
    "savefile",
    "scc",
    "screen",
    "session",
    "shortsound",
    "spellmenu",
    "spellview",
    "text",
    "timing",
    "titlemenu",
    "typecache",
    "world",
)


def verified(path, expected):
    path = Path(path).expanduser().resolve(strict=True)
    with path.open("rb") as stream:
        digest = hashlib.file_digest(stream, "sha256").hexdigest()
    if digest != expected:
        raise ValueError(f"Unexpected input {path.name}. SHA-256 {digest}, expected {expected}.")
    return path
