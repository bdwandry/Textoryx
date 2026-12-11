#!/usr/bin/env python3
# convert_tab_icons.py — Phase 15 tab-bar icon pipeline (documented,
# reproducible; see docs/PLATFORM_MAPPING.md "Tab bar icons").
#
# Reads the Windows reference repo's tab-bar icon resources (the .ico files
# named by Notepad_plus.rc for DocTabView's status icon set + the close/pin
# button image lists, TabBar.cpp setCloseBtnImageList/setPinBtnImageList)
# and writes PNGs into Resources/tabbar/ with the `tab-` prefix.
#
# All files are single-entry ICOs with PNG-compressed images (verified);
# the 16px status icons and 11px close buttons are extracted verbatim as 1x,
# and nearest-neighbour 2x copies provide the Retina @2x (the toolbar
# converter's approach, kept consistent). The pin buttons ship as 16px
# sources but draw at 11pt (g_TabPinBtnSize) — the PNG is stored at 16 and
# scaled down by AppKit (downscale looks better than upscaling 11).
#
# Phase 55 added the dark set (icons/dark/tabbar/*, DocTabView.cpp:41
# docTabIconIDs_darkMode + the IDR_*_DM close/pin lists). The dark status list
# has no saved.ico at all — IDI_SAVED_DM_ICON points at empty.ico
# (Notepad_plus.rc:279), i.e. a clean tab draws NO icon — and there is no dark
# alt set, which is why getTabIconSet(true) answers 2, not 1 (NppDarkMode.cpp:
# 650-661).
#
# Usage: python3 tools/convert_tab_icons.py [path-to-windows-reference]

import os
import struct
import sys

REF = sys.argv[1] if len(sys.argv) > 1 else "/Users/bwandrych/Desktop/notepad-plus-plus"
SRC = os.path.join(REF, "PowerEditor/src/icons/standard/tabbar")
SRC_DARK = os.path.join(REF, "PowerEditor/src/icons/dark/tabbar")
OUT = os.path.join(os.path.dirname(os.path.dirname(os.path.abspath(__file__))),
                   "Resources/tabbar")

# DocTabView.cpp:40 docTabIconIDs (light set) + the alt set (:42).
STATUS_ICONS = {
    "tab-status-saved": "saved",
    "tab-status-unsaved": "unsaved",
    "tab-status-readonly": "readonly",
    "tab-status-readonly-sys": "readonly_sys",
    "tab-status-monitoring": "monitoring",
    "tab-status-saved-alt": "saved_alt",
    "tab-status-unsaved-alt": "unsaved_alt",
    "tab-status-readonly-alt": "readonly_alt",
    "tab-status-readonly-sys-alt": "readonly_sys_alt",
}

# DocTabView.cpp:41 docTabIconIDs_darkMode — the dark list's saved slot is
# empty.ico, so it gets no asset (the view draws nothing for a clean tab).
STATUS_ICONS_DARK = {
    "tab-status-unsaved-dark": "unsaved",
    "tab-status-readonly-dark": "readonly",
    "tab-status-readonly-sys-dark": "readonly_sys",
    "tab-status-monitoring-dark": "monitoring",
}

# TabBar.cpp setCloseBtnImageList (light, show-inactive-buttons OFF):
# idx 0 IDR_CLOSETAB / 1 INACT_EMPTY (no file) / 2 HOVERIN / 3 HOVERONTAB /
# 4 PUSH.  empty.ico is a blank 16x16 — no asset needed (draw nothing).
CLOSE_ICONS = {
    "tab-close": "closeTabButton",
    "tab-close-hoverin": "closeTabButton_hoverIn",
    "tab-close-hoverontab": "closeTabButton_hoverOnTab",
    "tab-close-push": "closeTabButton_push",
}

# TabBar.cpp setPinBtnImageList (light): 0 IDR_PINTAB (unpinned) / 1 empty /
# 2 HOVERIN (= pinned.ico) / 3 HOVERONTAB (= pinTabButton.ico) / 4 PINNED /
# 5 PINNEDHOVERIN (= unpinned.ico). Unique sources:
PIN_ICONS = {
    "tab-pin": "pinTabButton",
    "tab-pin-pinned": "pinTabButton_pinned",
}

# TabBar.cpp:528-541 / :579-592 — the dark lists are the same five/seven-entry
# shapes over icons/dark/tabbar/*; the unique sources are the same four files.
# g_TabCloseBtnSize_DM / g_TabPinBtnSize_DM (NppConstants.h:290-291) are both 16
# instead of the light theme's 11, which is a draw-size change, not an asset one.
CLOSE_ICONS_DARK = {
    "tab-close-dark": "closeTabButton",
    "tab-close-hoverin-dark": "closeTabButton_hoverIn",
    "tab-close-hoverontab-dark": "closeTabButton_hoverOnTab",
    "tab-close-push-dark": "closeTabButton_push",
}

PIN_ICONS_DARK = {
    "tab-pin-dark": "pinTabButton",
    "tab-pin-pinned-dark": "pinTabButton_pinned",
}


def png_size(data):
    return struct.unpack_from(">II", data, 16)


def dib_to_rgba(d, off):
    """ICONIMAGE (32bpp BGRA, or 8bpp palettized) + the 1bpp AND mask that
    doubles the stored height -> (w, h, rows)."""
    size, w, h2, planes, bpp, imgsize = struct.unpack_from("<IiiHHI", d, off)
    h = abs(h2) // 2
    px = off + size
    if bpp == 8:
        # ICONIMAGE layout: header, colour table (biClrUsed or 256 RGBQUADs),
        # the 8bpp XOR rows padded to 4 bytes, then the AND mask.
        clr_used = struct.unpack_from("<I", d, off + 32)[0] if size >= 40 else 0
        n_clr = clr_used or 256
        table = [struct.unpack_from("<4B", d, off + size + i * 4)
                 for i in range(n_clr)]
        px = off + size + n_clr * 4
        rows = []
        for y in range(h - 1, -1, -1):   # bottom-up colour rows
            stride = (w + 3) // 4 * 4
            row = []
            for x in range(w):
                idx = d[px + y * stride + x]
                b, g, r, _ = table[idx] if idx < n_clr else (0, 0, 0, 0)
                row.append((r, g, b, 255))
            rows.append(row)
        xor_bytes = h * ((w + 3) // 4 * 4)
    else:
        assert bpp == 32, off
        rows = []
        for y in range(h - 1, -1, -1):  # bottom-up colour rows
            row = []
            for x in range(w):
                b, g, r, a = struct.unpack_from("<4B", d, px + y * w * 4 + x * 4)
                row.append((r, g, b, a))
            rows.append(row)
        xor_bytes = h * w * 4
    # 1bpp AND mask, rows padded to 4 bytes; Windows convention: bit 1 =
    # transparent (erase), bit 0 = opaque. 32bpp-alpha icons store an
    # all-zero mask (fully opaque) — do not blank them.
    mask_off = px + xor_bytes
    stride = ((w + 31) // 32) * 4
    if mask_off + h * stride <= len(d):
        for y in range(h):
            mrow = d[mask_off + (h - 1 - y) * stride: mask_off + (h - 1 - y) * stride + stride]
            for x in range(w):
                if (mrow[x // 8] >> (7 - x % 8)) & 1:
                    r, g, b, _ = rows[y][x]
                    rows[y][x] = (r, g, b, 0)
    return w, h, rows


def ico_extract(path, want=16):
    """ICO -> png bytes for the `want`-pixel entry. The light theme's tab-bar
    icons are single-entry files; the dark theme's (icons/dark/tabbar/*) carry
    the 16/20/24/32(/48) DPI set the Win32 loader picks from, so the 16px entry
    — the one the reference draws at 100 % — is selected. Entries are either
    PNG-compressed (extracted verbatim) or 32bpp DIB (decoded + re-encoded)."""
    d = open(path, "rb").read()
    assert struct.unpack_from("<HHH", d, 0)[1] == 1, path  # type == icon
    count = struct.unpack_from("<H", d, 4)[0]
    entries = []
    for i in range(count):
        hdr = 6 + i * 16
        off = struct.unpack_from("<I", d, hdr + 12)[0]
        if d[off:off + 4] == b"\x89PNG":
            w, h = struct.unpack_from(">II", d, off + 16)
        else:
            w, h = struct.unpack_from("<ii", d, off + 4)
            h = abs(h) // 2   # the AND mask doubles the stored height
        entries.append((w, h, off))
    if want is None:
        assert count == 1, (path, count)
        off = entries[0][2]
    else:
        exact = [e for e in entries if e[0] == want]
        bigger = sorted([e for e in entries if e[0] > want])
        chosen = exact[0] if exact else (bigger[0] if bigger
                                         else max(entries, key=lambda e: e[0]))
        off = chosen[2]
    if d[off:off + 4] == b"\x89PNG":
        return d[off:]
    w, h, rows = dib_to_rgba(d, off)
    import io
    buf = io.BytesIO()
    write_png_buf(buf, w, h, rows)
    return buf.getvalue()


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


def main():
    os.makedirs(OUT, exist_ok=True)
    n = 0
    jobs = [(SRC, mapping) for mapping in
            (STATUS_ICONS, CLOSE_ICONS, PIN_ICONS)]
    jobs += [(SRC_DARK, mapping) for mapping in
             (STATUS_ICONS_DARK, CLOSE_ICONS_DARK, PIN_ICONS_DARK)]
    for src, mapping in jobs:
        for name, base in mapping.items():
            data = ico_extract(os.path.join(src, base + ".ico"))
            with open(os.path.join(OUT, name + ".png"), "wb") as f:
                f.write(data)
            n += 1
            print("%-32s %dx%d" % (name, *png_size(data)))
    print("wrote %d PNGs to %s" % (n, OUT))


if __name__ == "__main__":
    main()
