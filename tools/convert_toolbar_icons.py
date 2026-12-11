#!/usr/bin/env python3
# convert_toolbar_icons.py — Phase 14 toolbar icon pipeline (documented,
# reproducible; see docs/PLATFORM_MAPPING.md "ToolBar icons").
#
# Reads the Windows reference repo's toolbar icon resources and writes the
# macOS app-bundle PNGs under Resources/toolbar/. File-name prefixes match
# the icon sets of ToolBar.h:35 (toolBarStatusType):
#
#   std-  TB_STANDARD  PowerEditor/src/icons/standard/toolbar/*.bmp
#                     (16x16 palette bitmaps; the icons' background colour is
#                     RGB(192,192,192) — the toolbar control's default bitmap
#                     mask colour (TB_SETBITMAPMASKCOLOR docs: "By default,
#                     this color is RGB(192,192,192)"), so Windows draws
#                     those pixels transparent. Same rule here: every pixel
#                     of exactly that colour becomes alpha 0, in every
#                     bit depth and independent of its palette index (the
#                     classic set keeps it at palette entry 7, NOT entry 0 —
#                     keying index 0 punched holes into the glyphs and left
#                     the grey background opaque). The @2x companion is a
#                     nearest-neighbor 2x upscale, the pixel-art faithful
#                     equivalent of the Windows DPI stretch, documented in
#                     PLATFORM_MAPPING)
#   reg-  TB_SMALL / TB_LARGE  PowerEditor/src/icons/light/toolbar/regular/
#   fil-  TB_SMALL2 / TB_LARGE2  PowerEditor/src/icons/light/toolbar/filled/
#                     (multi-size .ico, PNG-compressed entries: the 16px
#                     entry becomes the 1x, the 32px entry the @2x — the
#                     Windows small set is 16px, the large set is the same
#                     icons rendered at 32)
#
# The dark sets (icons/dark/toolbar/*) are the dark-mode variants used when
# NppDarkMode is enabled — they land with the dark-mode phase (55).
#
# NSImage auto-pairs "name.png" + "name@2x.png", so the app loads each icon
# with [NSImage imageNamed:@"std-newFile"] etc.
#
# Usage: python3 tools/convert_toolbar_icons.py [path-to-windows-reference]
#
# Copyright (C)2025 Notepad++ macOS port contributors.
# SPDX-License-Identifier: GPL-3.0-or-later (derivative of Notepad++, GPL-3.0).

import os
import struct
import sys
import zlib

HERE = os.path.dirname(os.path.abspath(__file__))
REPO = os.path.dirname(HERE)
REF = sys.argv[1] if len(sys.argv) > 1 else os.path.join(
    os.path.dirname(REPO), "notepad-plus-plus")
OUT = os.path.join(REPO, "Resources", "toolbar")


def write_png(path, w, h, rgba_rows):
    """Minimal RGBA PNG writer (filter 0 on every row)."""
    raw = b"".join(b"\x00" + row for row in rgba_rows)

    def chunk(tag, data):
        c = struct.pack(">I", len(data)) + tag + data
        return c + struct.pack(">I", zlib.crc32(tag + data) & 0xFFFFFFFF)

    png = (b"\x89PNG\r\n\x1a\n"
           + chunk(b"IHDR", struct.pack(">IIBBBBB", w, h, 8, 6, 0, 0, 0))
           + chunk(b"IDAT", zlib.compress(raw, 9))
           + chunk(b"IEND", b""))
    with open(path, "wb") as f:
        f.write(png)


# Toolbar bitmap mask colour (TB_SETBITMAPMASKCOLOR docs: "By default, this
# color is RGB(192,192,192)") — the toolbar control draws pixels of exactly
# this colour transparent, in every bit depth and independent of the palette
# index (the classic set carries it at palette entry 7, NOT entry 0).
MASK_RGB = (192, 192, 192)


def decode_bmp(path):
    """Windows palette/true-color BMP -> RGBA rows (bottom-up corrected).
    Pixels of exactly MASK_RGB become transparent (the toolbar mask colour);
    32bpp BMPs additionally keep their stored alpha."""
    d = open(path, "rb").read()
    assert d[:2] == b"BM", path
    offbits = struct.unpack_from("<I", d, 10)[0]
    w = struct.unpack_from("<i", d, 18)[0]
    h = struct.unpack_from("<i", d, 22)[0]
    hdrsize = struct.unpack_from("<I", d, 14)[0]
    bpp = struct.unpack_from("<H", d, 28)[0]
    assert bpp in (4, 8, 24, 32), (path, bpp)
    topdown = h < 0
    h = abs(h)
    clrused = struct.unpack_from("<I", d, 46)[0]
    ncolors = {4: 16, 8: 256}.get(bpp, 0)
    if ncolors and clrused:
        ncolors = min(ncolors, clrused)
    pal_off = 14 + hdrsize
    pal = [d[pal_off + 4 * i: pal_off + 4 * i + 3] for i in range(ncolors)]  # BGR
    stride = (w * bpp + 31) // 32 * 4

    def keyed(rgb):
        r, g, b = rgb
        return bytes((r, g, b, 0)) if (r, g, b) == MASK_RGB else bytes((r, g, b, 255))

    rows = []
    for y in range(h):
        sy = y if topdown else h - 1 - y
        line = d[offbits + sy * stride: offbits + sy * stride + stride]
        out = bytearray()
        if bpp == 32:
            for px in range(w):
                bl, g, r, a = line[px * 4: px * 4 + 4]
                k = keyed((r, g, bl))
                out += k[:3] + bytes((min(a, k[3]),))
        elif bpp == 24:
            for px in range(w):
                bl, g, r = line[px * 3: px * 3 + 3]
                out += keyed((r, g, bl))
        elif bpp == 8:
            for b in line[:w]:
                out += keyed(tuple(pal[b][::-1])) if b < len(pal) else b"\x00\x00\x00\x00"
        else:  # 4bpp, two pixels per byte
            for px in range(w):
                b = line[px // 2]
                b = (b >> 4 if px % 2 == 0 else b & 0xF)
                out += keyed(tuple(pal[b][::-1])) if b < len(pal) else b"\x00\x00\x00\x00"
        rows.append(bytes(out))
    return w, h, rows


def nearest_2x(w, h, rows):
    big = []
    for row in rows:
        doubled = bytearray()
        for px in range(w):
            doubled += row[px * 4: px * 4 + 4] * 2
        big.append(bytes(doubled))
        big.append(bytes(doubled))
    return w * 2, h * 2, big


def ico_extract(path, want_sizes):
    """Multi-size ICO with PNG-compressed entries (verified for all toolbar
    icons) -> {size: png bytes}."""
    d = open(path, "rb").read()
    assert struct.unpack_from("<HHH", d, 0)[1] == 1, path  # type == icon
    count = struct.unpack_from("<H", d, 4)[0]
    got = {}
    for i in range(count):
        e = d[6 + 16 * i: 22 + 16 * i]
        w = e[0] or 256
        size, off = struct.unpack_from("<II", e, 8)
        if w in want_sizes and d[off:off + 4] == b"\x89PNG":
            got[w] = d[off:off + size]
    return got


def main():
    os.makedirs(OUT, exist_ok=True)
    n = 0

    # --- TB_STANDARD: classic 16x16 palette bitmaps ------------------------
    std_dir = os.path.join(REF, "PowerEditor", "src", "icons", "standard", "toolbar")
    for name in sorted(os.listdir(std_dir)):
        if not name.endswith(".bmp"):
            continue
        stem = name[:-4]
        w, h, rows = decode_bmp(os.path.join(std_dir, name))
        write_png(os.path.join(OUT, f"std-{stem}.png"), w, h, rows)
        bw, bh, brows = nearest_2x(w, h, rows)
        write_png(os.path.join(OUT, f"std-{stem}@2x.png"), bw, bh, brows)
        n += 2

    # --- TB_SMALL/LARGE (+2): Fluent-style multi-size ICOs -----------------
    for prefix, sub in (("reg", "regular"), ("fil", "filled")):
        ico_dir = os.path.join(REF, "PowerEditor", "src", "icons", "light",
                               "toolbar", sub)
        for name in sorted(os.listdir(ico_dir)):
            if not name.endswith(".ico"):
                continue
            stem = name[:-4]
            got = ico_extract(os.path.join(ico_dir, name), {16, 32})
            assert 16 in got and 32 in got, (name, sorted(got))
            for size, suffix in ((16, ""), (32, "@2x")):
                with open(os.path.join(OUT, f"{prefix}-{stem}{suffix}.png"), "wb") as f:
                    f.write(got[size])
            n += 2

    print(f"{n} files -> {OUT}")


if __name__ == "__main__":
    main()
