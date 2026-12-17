"""Install the generated icon on a new local copy of the Windows player."""

import ctypes
from ctypes import wintypes
import struct


def install(exe, icon):
    data = icon.read_bytes()
    reserved, kind, count = struct.unpack_from("<HHH", data)
    if (reserved, kind) != (0, 1) or not 0 < count <= 16:
        raise ValueError("Invalid icon directory")
    group = bytearray(data[:6])
    resources = []
    for n in range(count):
        pos = 6 + 16 * n
        length, offset = struct.unpack_from("<II", data, pos + 8)
        image = data[offset : offset + length]
        if len(image) != length or not image.startswith(b"\x89PNG\r\n\x1a\n"):
            raise ValueError("Invalid icon frame")
        resources.append((3, n + 1, image))
        group.extend(data[pos : pos + 12] + struct.pack("<H", n + 1))
    resources.append((14, 101, bytes(group)))

    kernel = ctypes.WinDLL("kernel32", use_last_error=True)
    begin, put, end = kernel.BeginUpdateResourceW, kernel.UpdateResourceW, kernel.EndUpdateResourceW
    begin.argtypes = [wintypes.LPCWSTR, wintypes.BOOL]
    begin.restype = wintypes.HANDLE
    put.argtypes = [
        wintypes.HANDLE,
        ctypes.c_void_p,
        ctypes.c_void_p,
        wintypes.WORD,
        ctypes.c_void_p,
        wintypes.DWORD,
    ]
    put.restype = wintypes.BOOL
    end.argtypes = [wintypes.HANDLE, wintypes.BOOL]
    end.restype = wintypes.BOOL
    handle = begin(str(exe), False)
    if not handle:
        raise ctypes.WinError(ctypes.get_last_error())
    try:
        for resource, number, payload in resources:
            if not put(handle, resource, number, 1033, payload, len(payload)):
                raise ctypes.WinError(ctypes.get_last_error())
    except BaseException:
        end(handle, True)
        raise
    if not end(handle, False):
        raise ctypes.WinError(ctypes.get_last_error())
