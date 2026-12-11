#!/usr/bin/env python3
# convert_funclist_icons.py — Phase 41 Function List icon pipeline (documented,
# reproducible; see docs/PLATFORM_MAPPING.md "Function List icons").
#
# Reads the Windows reference's Function List icon resources (the .ico files
# Notepad_plus.rc binds to IDI_FUNCLIST_* / IDR_FUNC_LIST_ICO*) and writes PNGs
# into Resources/funcList/ with the `funclist-` prefix, which the panel loads
# through [NSImage imageNamed:].
#
#   * tree items (functionListPanel.cpp setTVImageList, indices 0/1/2 =
#     root/node/leaf): project_file.ico (IDI_FUNCLIST_ROOT is defined as
#     IDI_PROJECT_FILE, "using same file" in resource.h:313), funcList_node.ico
#     and funcList_leaf.ico, in the three sets getImageIds() selects between
#     (standard / dark / light);
#   * the panel toolbar (run_dlgProc WM_INITDIALOG image list): funclstSort,
#     funclstReload, funclstPreferences in the standard + dark sets (the
#     reference ships no light variant of these three);
#   * the dock tab caption icon (launchFunctionList, IDR_FUNC_LIST_ICO*):
#     panels/tabbar/functionList.ico, three sets.
#
# Same policy as convert_tab_icons.py / convert_toolbar_icons.py: PNG-compressed
# ICO entries are extracted verbatim and 32bpp DIB entries are decoded 1:1, so
# the 1x PNG is the source pixel grid and AppKit synthesizes the Retina
# representation from it (the panel draws at 16pt = g_treeviewIcoSize).
#
# The standard/ icons are single-entry ICOs; the dark/ and light/ sets are
# multi-resolution (16/20/24/32/48, for the Windows DPI manager), so the
# converter picks the 16px entry — the pixels Windows draws at 100% scaling.
#
# Usage: python3 tools/convert_funclist_icons.py [path-to-windows-reference]

import os
import struct
import sys

REF = sys.argv[1] if len(sys.argv) > 1 else "/Users/bwandrych/Desktop/notepad-plus-plus"
ICONS = os.path.join(REF, "PowerEditor/src/icons")
OUT = os.path.join(os.path.dirname(os.path.dirname(os.path.abspath(__file__))),
                   "Resources/funcList")

# name -> (icon dir, ico base name). The dir is relative to PowerEditor/src/icons.
ICONS_TO_CONVERT = {
    # TreeView image list (setTVImageList): INDEX_ROOT / INDEX_NODE / INDEX_LEAF.
    "funclist-root":          "standard/panels/treeview/project_file",
    "funclist-node":          "standard/panels/treeview/funcList_node",
    "funclist-leaf":          "standard/panels/treeview/funcList_leaf",
    "funclist-root-dark":     "dark/panels/treeview/project_file",
    "funclist-node-dark":     "dark/panels/treeview/funcList_node",
    "funclist-leaf-dark":     "dark/panels/treeview/funcList_leaf",
    "funclist-root-light":    "light/panels/treeview/project_file",
    "funclist-node-light":    "light/panels/treeview/funcList_node",
    "funclist-leaf-light":    "light/panels/treeview/funcList_leaf",
    # Panel toolbar (WM_INITDIALOG image list: sort / reload / preferences).
    "funclist-sort":          "standard/panels/toolbar/funclstSort",
    "funclist-reload":        "standard/panels/toolbar/funclstReload",
    "funclist-prefs":         "standard/panels/toolbar/funclstPreferences",
    "funclist-sort-dark":     "dark/panels/toolbar/funclstSort",
    "funclist-reload-dark":   "dark/panels/toolbar/funclstReload",
    "funclist-prefs-dark":    "dark/panels/toolbar/funclstPreferences",
    # Dock tab caption icon (DWS_ICONTAB).
    "funclist-panel":         "standard/panels/tabbar/functionList",
    "funclist-panel-dark":    "dark/panels/tabbar/functionList",
    "funclist-panel-light":   "light/panels/tabbar/functionList",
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
    """ICO -> png bytes for the `want`-pixel image (the panel draws at 16pt =
    TreeView.cpp g_treeviewIcoSize / functionListPanel.cpp:729).

    The standard-set files are single-entry; the dark/ and light/ sets are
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
    os.makedirs(OUT, exist_ok=True)
    n = 0
    for name, rel in ICONS_TO_CONVERT.items():
        src = os.path.join(ICONS, rel + ".ico")
        if not os.path.exists(src):
            print("MISSING %s (%s)" % (name, rel))
            continue
        data = ico_extract(src)
        with open(os.path.join(OUT, name + ".png"), "wb") as f:
            f.write(data)
        n += 1
        print("%-24s %dx%d" % (name, *png_size(data)))
    print("wrote %d PNGs to %s" % (n, OUT))


if __name__ == "__main__":
    main()
