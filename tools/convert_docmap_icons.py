#!/usr/bin/env python3
# convert_docmap_icons.py — Phase 50 Document Map + ASCII Codes Insertion panel
# icon pipeline (documented, reproducible; see docs/PLATFORM_MAPPING.md
# "Document Map / ASCII panel icons").
#
# Reads the Windows reference's two panel icon resources and writes PNGs into
# Resources/docmap/ and Resources/ansichar/, which the panels load through
# [NSImage imageNamed:] (NppDocumentMapPanel.mm / NppAnsiCharPanel.mm
# -panelIcon).
#
#   * the Document Map dock tab caption icon (launchDocMap,
#     Notepad_plus.cpp:7942 create(&data, {IDR_DOCMAP_ICO, IDR_DOCMAP_ICO_DM,
#     IDR_DOCMAP_ICO2}) + loadPanelIcon): panels/tabbar/docMap.ico, in the three
#     sets NppDarkMode's tab-icon chooser selects between
#     (standard / dark / light).
#   * the ASCII Codes Insertion panel's tab icon (launchAnsiCharPanel,
#     Notepad_plus.cpp:7722 + loadPanelIcon with {IDR_ASCIIPANEL_ICO,
#     IDR_ASCIIPANEL_ICO_DM, IDR_ASCIIPANEL_ICO2}): panels/tabbar/asciiPanel.ico,
#     same three sets.
#
# Neither panel has per-row icons: the map is a Scintilla view (documentMap.cpp
# has no image list anywhere), and the ASCII list's six columns are text-only
# (asciiListView.cpp:564-573 appends six strings, and ansiCharPanel.cpp:66-71
# adds six plain LVCOLUMNs).
#
# Same policy as convert_clipboard_icons.py: PNG-compressed ICO entries are
# extracted verbatim and 32bpp DIB entries are decoded 1:1, so the 1x PNG is the
# source pixel grid and AppKit synthesizes the Retina representation from it
# (the tab strip draws the icon at 16pt).
#
# The standard/ icon is a single-entry ICO; the dark/ and light/ sets are
# multi-resolution (16/20/24/32/48, for the Windows DPI manager), so the
# converter picks the 16px entry — the pixels Windows draws at 100% scaling.
#
# Usage: python3 tools/convert_docmap_icons.py [path-to-windows-reference]

import os
import struct
import sys

REF = sys.argv[1] if len(sys.argv) > 1 else "/Users/bwandrych/Desktop/notepad-plus-plus"
ICONS = os.path.join(REF, "PowerEditor/src/icons")
ROOT = os.path.dirname(os.path.dirname(os.path.abspath(__file__)))

# output folder -> { png name: icon path relative to PowerEditor/src/icons }.
PANELS = {
    "Resources/docmap": {
        # Dock tab caption icon (DWS_ICONTAB, DWS_USEOWNDARKMODE).
        "docmap-panel":       "standard/panels/tabbar/docMap",
        "docmap-panel-dark":  "dark/panels/tabbar/docMap",
        "docmap-panel-light": "light/panels/tabbar/docMap",
    },
    "Resources/ansichar": {
        "ansichar-panel":       "standard/panels/tabbar/asciiPanel",
        "ansichar-panel-dark":  "dark/panels/tabbar/asciiPanel",
        "ansichar-panel-light": "light/panels/tabbar/asciiPanel",
    },
}


def png_size(data):
    return struct.unpack_from(">II", data, 16)


def dib_to_rgba(d, off):
    """32bpp bottom-up DIB (height doubled for the 1bpp AND mask, as stored
    in these ICO entries) -> (w, h, rows)."""
    size, w, h2, planes, bpp, imgsize = struct.unpack_from("<IiiHHI", d, off)
    h = abs(h2) // 2
    assert bpp == 32, off
    px = off + size
    rows = []
    for y in range(h - 1, -1, -1):  # bottom-up colour rows
        row = []
        for x in range(w):
            b, g, r, a = struct.unpack_from("<4B", d, px + y * w * 4 + x * 4)
            row.append((r, g, b, a))
        rows.append(row)
    # 1bpp AND mask, rows padded to 4 bytes; Windows convention: bit 1 =
    # transparent (erase), bit 0 = opaque.
    mask_off = px + h * w * 4
    stride = ((w + 31) // 32) * 4
    if mask_off + h * stride <= len(d):
        for y in range(h):
            mrow = d[mask_off + (h - 1 - y) * stride: mask_off + (h - 1 - y) * stride + stride]
            for x in range(w):
                if (mrow[x // 8] >> (7 - x % 8)) & 1:
                    r, g, b, _ = rows[y][x]
                    rows[y][x] = (r, g, b, 0)
    return w, h, rows


def write_png_buf(f, w, h, rgba_rows):
    import zlib

    raw = b"".join(b"\x00" + b"".join(struct.pack("<4B", r, g, b, a)
                                      for (r, g, b, a) in row)
                   for row in rgba_rows)

    def chunk(tag, data):
        c = tag + data
        return struct.pack(">I", len(data)) + c + struct.pack(">I", zlib.crc32(c))

    ihdr = struct.pack(">IIBBBBB", w, h, 8, 6, 0, 0, 0)
    f.write(b"\x89PNG\r\n\x1a\n" + chunk(b"IHDR", ihdr)
            + chunk(b"IDAT", zlib.compress(raw, 9)) + chunk(b"IEND", b""))


def ico_extract(path, want=16):
    """ICO -> png bytes for the `want`-pixel image (the tab strip draws the
    panel icon at 16pt).

    The standard-set file is single-entry; the dark/ and light/ sets are
    multi-resolution (16/20/24/32/48 for the Windows DPI manager), so the
    directory is scanned for the 16px entry — the exact pixels Windows draws at
    100% scaling, which is the reference's own baseline. A PNG-compressed entry
    is copied verbatim, a 32bpp DIB entry is decoded 1:1."""
    d = open(path, "rb").read()
    assert struct.unpack_from("<HHH", d, 0)[1] == 1, path  # type == icon
    count = struct.unpack_from("<H", d, 4)[0]

    chosen = None
    for i in range(count):
        e = 6 + i * 16
        w = d[e] or 256
        h = d[e + 1] or 256
        size, off = struct.unpack_from("<II", d, e + 8)
        if w == want and h == want:
            chosen = (off, size)
            break
    if chosen is None:
        # No 16px image: take the smallest available (never upscale silently).
        sizes = sorted((d[6 + i * 16] or 256, struct.unpack_from("<I", d, 6 + i * 16 + 12)[0])
                       for i in range(count))
        chosen = (sizes[0][1], None)
    off, size = chosen

    if d[off:off + 4] == b"\x89PNG":
        if size:
            png = d[off:off + size]
        else:
            end = d.find(b"IEND", off) + 8
            assert d[end - 8:end - 4] == b"IEND", path
            png = d[off:end]
        assert png[-8:-4] == b"IEND", path
        return png
    w, h, rows = dib_to_rgba(d, off)
    import io
    buf = io.BytesIO()
    write_png_buf(buf, w, h, rows)
    return buf.getvalue()


def main():
    n = 0
    for folder, icons in PANELS.items():
        out = os.path.join(ROOT, folder)
        os.makedirs(out, exist_ok=True)
        for name, rel in icons.items():
            src = os.path.join(ICONS, rel + ".ico")
            if not os.path.exists(src):
                print("MISSING %s (%s)" % (name, rel))
                continue
            data = ico_extract(src)
            with open(os.path.join(out, name + ".png"), "wb") as f:
                f.write(data)
            n += 1
            print("%-24s %dx%d" % (name, *png_size(data)))
    print("wrote %d PNGs to %s" % (n, ", ".join(PANELS)))


if __name__ == "__main__":
    main()
