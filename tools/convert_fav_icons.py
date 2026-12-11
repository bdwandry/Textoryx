#!/usr/bin/env python3
# convert_fav_icons.py — Phase 47 Folder as Workspace icon pipeline (documented,
# reproducible; see docs/PLATFORM_MAPPING.md "Folder as Workspace icons").
#
# Reads the Windows reference's File Browser (Folder as Workspace) panel icon
# resources and writes PNGs into Resources/fav/ with the `fav-` prefix, which
# the panel loads through [NSImage imageNamed:] (NppFolderAsWorkspacePanel).
#
#   * the dock tab caption icon (launchFileBrowser, Notepad_plus.cpp:7766
#     loadPanelIcon with {IDR_FILEBROWSER_ICO, IDR_FILEBROWSER_ICO_DM,
#     IDR_FILEBROWSER_ICO2}): panels/tabbar/fileBrowser.ico in the three sets
#     NppDarkMode's tab-icon chooser selects between (standard / dark / light).
#
#   * the tree node icons (fileBrowser.cpp:130-140 the three ID sets:
#     IDI_FB_ROOTOPEN/IDI_FB_ROOTCLOSE/IDI_PROJECT_FOLDEROPEN/
#     IDI_PROJECT_FOLDERCLOSE/IDI_PROJECT_FILE, their _DM (dark) and _2
#     (light) variants — Notepad_plus.rc:409-414): panels/treeview/.
#
#   * the panel's three-button strip glyphs (fileBrowser.cpp:167
#     IDI_FB_SELECTCURRENTFILE(_DM)/IDI_FB_FOLDALL(_DM)/IDI_FB_EXPANDALL(_DM)
#     — panels/toolbar/ has only a standard and a dark set, no light one,
#     mirroring the reference): fb_select_current_file, fb_fold_all,
#     fb_expand_all.
#
# Same policy as convert_doclist_icons.py: PNG-compressed ICO entries are
# extracted verbatim and 32bpp DIB entries are decoded 1:1, so the 1x PNG is the
# source pixel grid and AppKit synthesizes the Retina representation from it
# (the tree rows and the strip draw the icons at 16pt — g_treeviewIcoSize = 16,
# NppConstants.h:411).
#
# The standard/ icons are single-entry ICOs; the dark/ and light/ sets are
# multi-resolution (16/20/24/32/48, for the Windows DPI manager), so the
# converter picks the 16px entry — the pixels Windows draws at 100% scaling.
#
# Usage: python3 tools/convert_fav_icons.py [path-to-windows-reference]

import os
import struct
import sys

REF = sys.argv[1] if len(sys.argv) > 1 else "/Users/bwandrych/Desktop/notepad-plus-plus"
ICONS = os.path.join(REF, "PowerEditor/src/icons")
OUT = os.path.join(os.path.dirname(os.path.dirname(os.path.abspath(__file__))),
                   "Resources/fav")

# name -> (icon dir, ico base name). The dir is relative to PowerEditor/src/icons.
ICONS_TO_CONVERT = {
    # Dock tab caption icon (DWS_ICONTAB, DWS_USEOWNDARKMODE).
    "fav-panel":           "standard/panels/tabbar/fileBrowser",
    "fav-panel-dark":      "dark/panels/tabbar/fileBrowser",
    "fav-panel-light":     "light/panels/tabbar/fileBrowser",

    # Tree node icons — root open/close.
    "fav-root-open":       "standard/panels/treeview/fb_root_open",
    "fav-root-open-dark":  "dark/panels/treeview/fb_root_open",
    "fav-root-open-light": "light/panels/treeview/fb_root_open",
    "fav-root-close":      "standard/panels/treeview/fb_root_close",
    "fav-root-close-dark": "dark/panels/treeview/fb_root_close",
    "fav-root-close-light": "light/panels/treeview/fb_root_close",

    # Tree node icons — folder open/close.
    "fav-folder-open":       "standard/panels/treeview/project_folder_open",
    "fav-folder-open-dark":  "dark/panels/treeview/project_folder_open",
    "fav-folder-open-light": "light/panels/treeview/project_folder_open",
    "fav-folder-close":      "standard/panels/treeview/project_folder_close",
    "fav-folder-close-dark": "dark/panels/treeview/project_folder_close",
    "fav-folder-close-light": "light/panels/treeview/project_folder_close",

    # Tree node icon — file leaf.
    "fav-file":            "standard/panels/treeview/project_file",
    "fav-file-dark":       "dark/panels/treeview/project_file",
    "fav-file-light":      "light/panels/treeview/project_file",

    # Panel strip glyphs (locate / fold all / expand all), no light set.
    "fav-locate":          "standard/panels/toolbar/fb_select_current_file",
    "fav-locate-dark":     "dark/panels/toolbar/fb_select_current_file",
    "fav-fold-all":        "standard/panels/toolbar/fb_fold_all",
    "fav-fold-all-dark":   "dark/panels/toolbar/fb_fold_all",
    "fav-expand-all":      "standard/panels/toolbar/fb_expand_all",
    "fav-expand-all-dark": "dark/panels/toolbar/fb_expand_all",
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
    """ICO -> png bytes for the `want`-pixel image (the tree rows and the
    panel strip draw the icons at 16pt).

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
