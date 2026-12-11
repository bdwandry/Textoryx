#!/usr/bin/env python3
# extract_icons.py — Phase 74: the WHOLE reference icon tree, one table, one gate.
#
# Phases 14/18/28/46/47/48/49/50/55 extracted icons per FEATURE: whichever phase
# needed a glyph asked its convert_<feature>_icons.py for it. That worked — every
# one of those 78 assets is pixel-identical to the reference today (this tool
# verifies it) — but it left the port with no answer to the question "does the
# port carry the reference's icon tree?", because nobody owned the tree. The
# answer, measured on 2026-12-09 before this file existed: the port carried the
# LIGHT Fluent toolbar set and every panel/tab glyph, and NONE of the dark one —
# 94 of the reference's 327 files (icons/dark/toolbar/{regular,filled}/*) were
# simply not there. That is not a cosmetic gap: ToolBar::reset (ToolBar.cpp:502-528)
# answers NppDarkMode::isEnabled() with setDefaultImageListDM()/setDisableImageListDM(),
# and Notepad_plus.rc:177-229 wires those _DM ids to icons/dark/..., so in dark mode
# the reference draws art whose two brand colours are #4CC2FF and #DEDEDE while the
# port drew the light art — #0078D4 and #212121 — on a dark toolbar. Measured from
# the files: 47/47 dark regular icons differ from the light ones, 0 match.
#
# So this file does two jobs:
#
#   extract  — write every asset the table below says the port must carry. Files
#              that already exist are left alone unless --force, because the sibling
#              convert_*.py tools own their surfaces and re-running this over them
#              would be churn. Running it today therefore writes exactly the
#              Phase-74 additions.
#   verify   — walk the reference's 327 files and account for EVERY one: either its
#              pixels are in the bundle (compared pixel by pixel, at both 1x and @2x),
#              or it carries a recorded disposition (blank art the view draws as
#              nothing, art the reference's own .rc never registers, a bitmap that is
#              really a colour, the app icon). Anything unaccounted for is a failure.
#              This is the gate qa/phase74 runs, and it is what keeps the tree from
#              drifting again the way the dark set did.
#
# The dispositions are as much the product as the pixels: three of the reference's
# files are dead art (its own .rc never references them), one is a solid colour, and
# one is the app icon, which became AppIcon.icns at Phase 18 rather than a PNG.
#
# Naming follows the port's established convention, which the wiring depends on:
#   Resources/toolbar/std-<name>       TB_STANDARD   standard/toolbar/<name>.bmp
#   Resources/toolbar/reg-<name>       TB_SMALL/LARGE         light/toolbar/regular/
#   Resources/toolbar/fil-<name>       TB_SMALL2/LARGE2       light/toolbar/filled/
#   Resources/toolbar/reg-<name>-dark  the same, dark mode   dark/toolbar/regular/   (Phase 74)
#   Resources/toolbar/fil-<name>-dark  the same, dark mode   dark/toolbar/filled/    (Phase 74)
#   Resources/<feature>/<name>[-dark|-light]   the panel/tab surfaces, per the
#              sibling tools' tables (the -dark/-light pair is what
#              nppPanelIcon() (NppDarkModeSupport.mm) resolves against
#              Notepad_plus.cpp:8905-8912 getIcoID()).
# The toolbar carries a @2x (the reference's 32px ICO entry, which is what the
# LARGE/LARGE2 sets draw); the tab and panel surfaces are drawn at their native
# size and carry 1x only, exactly as the sibling tools left them.
#
# Usage:
#   python3 tools/extract_icons.py            # write what is missing
#   python3 tools/extract_icons.py --verify   # the gate: pixels + full accounting
#   python3 tools/extract_icons.py --list     # the table, one line per asset
#
# Copyright (C)2025 Notepad++ macOS port contributors.
# SPDX-License-Identifier: GPL-3.0-or-later (derivative of Notepad++, GPL-3.0).

import os
import struct
import sys
import zlib

HERE = os.path.dirname(os.path.abspath(__file__))
REPO = os.path.dirname(HERE)
REF = os.path.join(os.path.dirname(REPO), "notepad-plus-plus",
                   "PowerEditor", "src", "icons")
RES = os.path.join(REPO, "Resources")

# The toolbar control's bitmap mask colour. TB_SETBITMAPMASKCOLOR docs: "By
# default, this color is RGB(192,192,192)", and ToolBar.cpp:533-540 never
# overrides it — it hands the bitmap to TB_ADDBITMAP and lets the control key
# that colour out. Kept identical to convert_toolbar_icons.py.
MASK_RGB = (192, 192, 192)


# ---------------------------------------------------------------------------
# Decoding the reference's formats (no third-party dependency, same as the
# sibling tools: the tree is 8-bit RGBA PNG entries and 32bpp DIB entries).
# ---------------------------------------------------------------------------

def png_decode(data):
    """A port- or reference-side PNG -> (w, h, rows).

    The reference's icon tree is uniformly 8-bit RGBA (colour type 6, no
    interlace) — measured across all 2017 PNG-compressed ICO entries. The port's
    own tree adds colour type 2 (the DockingWnd close glyphs, which carry no
    alpha), so both are decoded here; anything else is a hard error rather than a
    silent wrong answer."""
    assert data[:8] == b"\x89PNG\r\n\x1a\n", "not a PNG"
    pos, idat, w, ctype = 8, b"", None, None
    while pos < len(data):
        (ln,) = struct.unpack_from(">I", data, pos)
        tag = data[pos + 4:pos + 8]
        body = data[pos + 8:pos + 8 + ln]
        if tag == b"IHDR":
            w, h, depth, ctype, comp, filt, inter = struct.unpack(">IIBBBBB", body[:13])
            assert (depth, inter) == (8, 0) and ctype in (0, 2, 4, 6), \
                f"unsupported PNG (depth {depth}, colour type {ctype}, interlace {inter})"
        elif tag == b"IDAT":
            idat += body
        elif tag == b"IEND":
            break
        pos += 12 + ln
    bpp_ch = {0: 1, 2: 3, 4: 2, 6: 4}[ctype]
    raw = zlib.decompress(idat)
    stride = w * bpp_ch
    rows, prev = [], bytearray(stride)
    off = 0
    for _y in range(h):
        f = raw[off]
        line = bytearray(raw[off + 1:off + 1 + stride])
        assert len(line) == stride, f"truncated PNG scanline data ({len(line)} != {stride})"
        off += 1 + stride
        # PNG's five scanline filters, applied per channel.
        for i in range(stride):
            a = line[i - bpp_ch] if i >= bpp_ch else 0
            b_ = prev[i]
            c = prev[i - bpp_ch] if i >= bpp_ch else 0
            if f == 1:
                line[i] = (line[i] + a) & 0xFF
            elif f == 2:
                line[i] = (line[i] + b_) & 0xFF
            elif f == 3:
                line[i] = (line[i] + ((a + b_) >> 1)) & 0xFF
            elif f == 4:
                p = a + b_ - c
                pa, pb, pc = abs(p - a), abs(p - b_), abs(p - c)
                pr = a if (pa <= pb and pa <= pc) else (b_ if pb <= pc else c)
                line[i] = (line[i] + pr) & 0xFF
        if bpp_ch == 4:
            rows.append([tuple(line[x * 4:x * 4 + 4]) for x in range(w)])
        elif bpp_ch == 3:
            rows.append([(line[x * 3], line[x * 3 + 1], line[x * 3 + 2], 255) for x in range(w)])
        elif bpp_ch == 2:
            rows.append([(line[x * 2],) * 3 + (line[x * 2 + 1],) for x in range(w)])
        else:
            rows.append([(line[x],) * 3 + (255,) for x in range(w)])
        prev = line
    return w, len(rows), rows


def dib_decode(d, off, apply_mask=True):
    """A DIB, as stored bare inside an ICO entry (4/8/24/32bpp; the height is
    doubled to cover the trailing 1bpp AND mask) -> (w, h, rows).

    Inside an ICO the colour rows are bottom-up and the mask follows them, one
    bit per pixel, rows padded to 4 bytes; bit 1 means "erase" (Windows
    convention). A 32bpp entry carries a real alpha channel and the mask on top
    of it — both are honoured, which is what convert_fav_icons.py:176-196 does
    and what the shipped panel assets match."""
    size, w, h2, _planes, bpp, _imgsize = struct.unpack_from("<IiiHHI", d, off)
    h = abs(h2) // 2 if apply_mask else abs(h2)
    ncolors = {4: 16, 8: 256}.get(bpp, 0)
    pal = [d[off + size + i * 4: off + size + i * 4 + 3][::-1] for i in range(ncolors)]
    px = off + size + ncolors * 4
    stride = (w * bpp + 31) // 32 * 4
    rows = []
    for y in range(h - 1, -1, -1):
        base = px + y * stride
        row = []
        for x in range(w):
            if bpp == 32:
                b, g, r, a = struct.unpack_from("<4B", d, base + x * 4)
            elif bpp == 24:
                r, g, b = d[base + x * 3: base + x * 3 + 3]
                a = 255
            else:
                if bpp == 8:
                    idx = d[base + x]
                else:  # 4bpp, two pixels per byte, high nibble first
                    idx = (d[base + x // 2] >> (4 if x % 2 == 0 else 0)) & 0xF
                r, g, b = pal[idx]
                a = 255
            row.append((r, g, b, a))
        rows.append(row)
    if not apply_mask:
        return w, h, rows
    mask_off = px + h * stride
    mstride = ((w + 31) // 32) * 4
    if mask_off + h * mstride <= len(d):
        for y in range(h):
            base = mask_off + (h - 1 - y) * mstride
            mrow = d[base:base + mstride]
            for x in range(w):
                if (mrow[x // 8] >> (7 - x % 8)) & 1:
                    r, g, b, _a = rows[y][x]
                    rows[y][x] = (r, g, b, 0)
    return w, h, rows


def bmp_decode(path):
    """A classic toolbar BITMAP resource (4/8/24/32bpp) -> (w, h, rows), keyed the
    way the toolbar control draws it: pixels of exactly MASK_RGB become transparent,
    and a 32bpp source keeps its own stored alpha (openFile.bmp and fileBrowser.bmp
    are 32bpp and carry a real mask — keying their white background instead of
    their alpha would punch holes in the glyphs). Same rules as
    convert_toolbar_icons.py, which the shipped std-*.png files match exactly."""
    d = open(path, "rb").read()
    data_off = struct.unpack_from("<I", d, 10)[0]
    hdr = struct.unpack_from("<IiiHHII", d, 14)
    w, h, bpp = hdr[1], hdr[2], hdr[4]
    ncolors = {4: 16, 8: 256}.get(bpp, 0)
    pal_off = 14 + hdr[0]
    # RGBQUAD is stored B,G,R,reserved.
    pal = [d[pal_off + i * 4:pal_off + i * 4 + 3][::-1] for i in range(ncolors)]
    stride = (w * bpp + 31) // 32 * 4
    rows = []
    for y in range(abs(h)):
        base = data_off + (abs(h) - 1 - y) * stride if h > 0 else data_off + y * stride
        row = []
        for x in range(w):
            if bpp == 32:
                b, g, r, a = struct.unpack_from("<4B", d, base + x * 4)
            elif bpp == 24:
                r, g, b = d[base + x * 3:base + x * 3 + 3]
                a = 255
            else:
                if bpp == 8:
                    idx = d[base + x]
                else:  # 4bpp, two pixels per byte, high nibble first
                    idx = (d[base + x // 2] >> (4 if x % 2 == 0 else 0)) & 0xF
                r, g, b = pal[idx]
                a = 255
            if (r, g, b) == MASK_RGB:
                a = 0
            row.append((r, g, b, a))
        rows.append(row)
    return w, len(rows), rows


def write_png(path, w, h, rows):
    raw = b"".join(b"\x00" + b"".join(struct.pack("<4B", *px) for px in row)
                   for row in rows)

    def chunk(tag, body):
        c = tag + body
        return struct.pack(">I", len(body)) + c + struct.pack(">I", zlib.crc32(c))

    tmp = path + ".tmp"
    with open(tmp, "wb") as f:
        f.write(b"\x89PNG\r\n\x1a\n"
                + chunk(b"IHDR", struct.pack(">IIBBBBB", w, h, 8, 6, 0, 0, 0))
                + chunk(b"IDAT", zlib.compress(raw, 9)) + chunk(b"IEND", b""))
    os.replace(tmp, path)


def upscale(rows):
    """The nearest-neighbour 2x the sibling tools use for Retina when the source
    carries no larger entry (convert_toolbar_icons.py's documented rule)."""
    out = []
    for row in rows:
        doubled = [px for px in row for _ in (0, 1)]
        out.append(doubled)
        out.append(list(doubled))
    return out


# ---------------------------------------------------------------------------
# The reference's assets, as the port names them.
# ---------------------------------------------------------------------------

def ref_files(rel):
    """sorted stems of one reference directory"""
    d = os.path.join(REF, rel)
    return sorted(os.path.splitext(f)[0] for f in os.listdir(d)
                  if not f.startswith(".") and f != ".DS_Store")


def ref_source(rel):
    """the reference file for a stem, preferring .ico (the tree's usual form)"""
    for ext in (".ico", ".bmp", ".png"):
        p = os.path.join(REF, rel + ext)
        if os.path.exists(p):
            return p
    raise FileNotFoundError(rel)


def fluent_entries():
    """the four Fluent toolbar sets: light/dark x regular/filled.
    -> (port name, reference stem path, dark?)"""
    for theme, suffix in (("light", ""), ("dark", "-dark")):
        for kind, pref in (("regular", "reg"), ("filled", "fil")):
            rel = f"{theme}/toolbar/{kind}"
            for stem in ref_files(rel):
                yield f"{pref}-{stem}{suffix}", f"{rel}/{stem}"


def std_entries():
    for stem in ref_files("standard/toolbar"):
        yield f"std-{stem}", f"standard/toolbar/{stem}"


# The tab bar and the docked panels. The names below are the sibling tools'
# names, restated here so one table accounts for the whole tree; the -dark /
# -light pairs are what getIcoID() (Notepad_plus.cpp:8905-8912) picks between and
# nppPanelIcon() (NppDarkModeSupport.mm) resolves.
TABBAR_MAP = {
    # DocTabView.cpp:40 docTabIconIDs + the alt set at :42.
    "tab-status-saved":            "standard/tabbar/saved",
    "tab-status-unsaved":          "standard/tabbar/unsaved",
    "tab-status-readonly":         "standard/tabbar/readonly",
    "tab-status-readonly-sys":     "standard/tabbar/readonly_sys",
    "tab-status-monitoring":       "standard/tabbar/monitoring",
    "tab-status-saved-alt":        "standard/tabbar/saved_alt",
    "tab-status-unsaved-alt":      "standard/tabbar/unsaved_alt",
    "tab-status-readonly-alt":     "standard/tabbar/readonly_alt",
    "tab-status-readonly-sys-alt": "standard/tabbar/readonly_sys_alt",
    # TabBar.cpp setCloseBtnImageList / setPinBtnImageList (light).
    "tab-close":                   "standard/tabbar/closeTabButton",
    "tab-close-hoverin":           "standard/tabbar/closeTabButton_hoverIn",
    "tab-close-hoverontab":        "standard/tabbar/closeTabButton_hoverOnTab",
    "tab-close-push":              "standard/tabbar/closeTabButton_push",
    "tab-pin":                     "standard/tabbar/pinTabButton",
    "tab-pin-pinned":              "standard/tabbar/pinTabButton_pinned",
    # The same lists over icons/dark/tabbar (TabBar.cpp:528-541/:579-592). The
    # dark status list's saved slot is empty.ico (docTabIconIDs_darkMode), so a
    # clean tab draws nothing in dark mode and gets no asset.
    "tab-status-unsaved-dark":     "dark/tabbar/unsaved",
    "tab-status-readonly-dark":    "dark/tabbar/readonly",
    "tab-status-readonly-sys-dark": "dark/tabbar/readonly_sys",
    "tab-status-monitoring-dark":  "dark/tabbar/monitoring",
    "tab-close-dark":              "dark/tabbar/closeTabButton",
    "tab-close-hoverin-dark":      "dark/tabbar/closeTabButton_hoverIn",
    "tab-close-hoverontab-dark":   "dark/tabbar/closeTabButton_hoverOnTab",
    "tab-close-push-dark":         "dark/tabbar/closeTabButton_push",
    "tab-pin-dark":                "dark/tabbar/pinTabButton",
    "tab-pin-pinned-dark":         "dark/tabbar/pinTabButton_pinned",
}

PANELS_MAP = {
    # The docked-tab icons (IDR_*_ICO / _ICO2 / _ICO_DM, Notepad_plus.rc:361-372
    # + :293), one file per theme where the reference ships one.
    "ansichar-panel":              "standard/panels/tabbar/asciiPanel",
    "ansichar-panel-dark":         "dark/panels/tabbar/asciiPanel",
    "ansichar-panel-light":        "light/panels/tabbar/asciiPanel",
    "clipboard-panel":             "standard/panels/tabbar/clipboardPanel",
    "clipboard-panel-dark":        "dark/panels/tabbar/clipboardPanel",
    "clipboard-panel-light":       "light/panels/tabbar/clipboardPanel",
    "doclist-panel":               "standard/panels/tabbar/docList",
    "doclist-panel-dark":          "dark/panels/tabbar/docList",
    "doclist-panel-light":         "light/panels/tabbar/docList",
    "docmap-panel":                "standard/panels/tabbar/docMap",
    "docmap-panel-dark":           "dark/panels/tabbar/docMap",
    "docmap-panel-light":          "light/panels/tabbar/docMap",
    "fav-panel":                   "standard/panels/tabbar/fileBrowser",
    "fav-panel-dark":              "dark/panels/tabbar/fileBrowser",
    "fav-panel-light":             "light/panels/tabbar/fileBrowser",
    "funclist-panel":              "standard/panels/tabbar/functionList",
    "funclist-panel-dark":         "dark/panels/tabbar/functionList",
    "funclist-panel-light":        "light/panels/tabbar/functionList",
    "project-panel":               "standard/panels/tabbar/projectPanel",
    "project-panel-dark":          "dark/panels/tabbar/projectPanel",
    "project-panel-light":         "light/panels/tabbar/projectPanel",
    # IDI_FIND_RESULT_ICON (Notepad_plus.rc:293) — the Search Results panel's
    # docked tab. Phase 74: the port drew an SF Symbol here until now.
    "findresult-panel":            "standard/panels/tabbar/findResult",

    # The panel strip buttons (panels/toolbar; no light set exists).
    "fav-expand-all":              "standard/panels/toolbar/fb_expand_all",
    "fav-expand-all-dark":         "dark/panels/toolbar/fb_expand_all",
    "fav-fold-all":                "standard/panels/toolbar/fb_fold_all",
    "fav-fold-all-dark":           "dark/panels/toolbar/fb_fold_all",
    "fav-locate":                  "standard/panels/toolbar/fb_select_current_file",
    "fav-locate-dark":             "dark/panels/toolbar/fb_select_current_file",
    "funclist-sort":               "standard/panels/toolbar/funclstSort",
    "funclist-sort-dark":          "dark/panels/toolbar/funclstSort",
    "funclist-reload":             "standard/panels/toolbar/funclstReload",
    "funclist-reload-dark":        "dark/panels/toolbar/funclstReload",
    "funclist-prefs":              "standard/panels/toolbar/funclstPreferences",
    "funclist-prefs-dark":         "dark/panels/toolbar/funclstPreferences",

    # The tree nodes (panels/treeview), shared by Folder as Workspace, the
    # Function List and the Project panels.
    "fav-root-open":               "standard/panels/treeview/fb_root_open",
    "fav-root-open-dark":          "dark/panels/treeview/fb_root_open",
    "fav-root-open-light":         "light/panels/treeview/fb_root_open",
    "fav-root-close":              "standard/panels/treeview/fb_root_close",
    "fav-root-close-dark":         "dark/panels/treeview/fb_root_close",
    "fav-root-close-light":        "light/panels/treeview/fb_root_close",
    "fav-folder-open":             "standard/panels/treeview/project_folder_open",
    "fav-folder-open-dark":        "dark/panels/treeview/project_folder_open",
    "fav-folder-open-light":       "light/panels/treeview/project_folder_open",
    "fav-folder-close":            "standard/panels/treeview/project_folder_close",
    "fav-folder-close-dark":       "dark/panels/treeview/project_folder_close",
    "fav-folder-close-light":      "light/panels/treeview/project_folder_close",
    "fav-file":                    "standard/panels/treeview/project_file",
    "fav-file-dark":               "dark/panels/treeview/project_file",
    "fav-file-light":              "light/panels/treeview/project_file",
    "funclist-root":               "standard/panels/treeview/project_file",
    "funclist-root-dark":          "dark/panels/treeview/project_file",
    "funclist-root-light":         "light/panels/treeview/project_file",
    "funclist-node":               "standard/panels/treeview/funcList_node",
    "funclist-node-dark":          "dark/panels/treeview/funcList_node",
    "funclist-node-light":         "light/panels/treeview/funcList_node",
    "funclist-leaf":               "standard/panels/treeview/funcList_leaf",
    "funclist-leaf-dark":          "dark/panels/treeview/funcList_leaf",
    "funclist-leaf-light":         "light/panels/treeview/funcList_leaf",
    "proj-file":                   "standard/panels/treeview/project_file",
    "proj-file-dark":              "dark/panels/treeview/project_file",
    "proj-file-light":             "light/panels/treeview/project_file",
    "proj-file-invalid":           "standard/panels/treeview/project_file_invalid",
    "proj-file-invalid-dark":      "dark/panels/treeview/project_file_invalid",
    "proj-file-invalid-light":     "light/panels/treeview/project_file_invalid",
    "proj-folder-open":            "standard/panels/treeview/project_folder_open",
    "proj-folder-open-dark":       "dark/panels/treeview/project_folder_open",
    "proj-folder-open-light":      "light/panels/treeview/project_folder_open",
    "proj-folder-close":           "standard/panels/treeview/project_folder_close",
    "proj-folder-close-dark":      "dark/panels/treeview/project_folder_close",
    "proj-folder-close-light":     "light/panels/treeview/project_folder_close",
    "proj-project":                "standard/panels/treeview/project_root",
    "proj-project-dark":           "dark/panels/treeview/project_root",
    "proj-project-light":          "light/panels/treeview/project_root",
    "proj-root-clean":             "standard/panels/treeview/project_work_space",
    "proj-root-clean-dark":        "dark/panels/treeview/project_work_space",
    "proj-root-clean-light":       "light/panels/treeview/project_work_space",
    "proj-root-dirty":             "standard/panels/treeview/project_work_space_dirty",
    "proj-root-dirty-dark":        "dark/panels/treeview/project_work_space_dirty",
    "proj-root-dirty-light":       "light/panels/treeview/project_work_space_dirty",
}

# Where each named asset lives under Resources/. The dir is a folder reference in
# the bundle, and +[NSImage imageNamed:] finds a name anywhere under Contents/
# Resources, so the layout is a readability choice, not a lookup one.
DIRS = {
    "std-": "toolbar", "reg-": "toolbar", "fil-": "toolbar",
    "icon-absent": "toolbar",
    "tab-": "tabbar",
    "ansichar-": "ansichar", "clipboard-": "clipboard", "doclist-": "docList",
    "docmap-": "docmap", "fav-": "fav", "funclist-": "funcList",
    "proj-": "project", "project-": "project", "findresult-": "searchResult",
    "more-on-": "findDialog",
    "about-": "about",
}


def port_dir_of(name):
    """the Resources subdirectory an asset name belongs to (longest prefix wins,
    so "project-panel" is `project/` and "proj-file" is `project/` too)"""
    best = None
    for prefix in DIRS:
        if name.startswith(prefix) and (best is None or len(prefix) > len(best)):
            best = prefix
    if best is None:
        raise KeyError(f"no Resources directory mapped for {name!r}")
    return DIRS[best]

# The Phase-74 additions beyond the dark Fluent set.
EXTRA_MAP = {
    # IDI_ICONABSENT — IconList::addIcon's last resort (ImageListSet.cpp:88):
    # a glyph that failed to load is replaced by this one, so a missing asset is
    # loud instead of blank. The reference's art is a single 13px entry; the @2x
    # is the family's nearest-neighbour 2x (the reference asks DPIManagerV2 for
    # the icon-list size, 16 or 32, and Windows stretches the 13px art).
    "icon-absent":      "iconAbsent",
    # IDI_GET_INFO_FROM_TOOLTIP — FindReplaceDlg.cpp:5764-5790 draws this before
    # the Find dialog's status text whenever the strip carries a tooltip, and
    # reserves a tooltip rect over it. The port had the tooltip and no icon.
    "more-on-tooltip":  "moreOnTooltip",
    # IDI_CHAMELEON / IDI_CHAMELEON_DM — the About dialog's logo
    # (AboutDlg.cpp:207, which picks by NppDarkMode::isEnabled()). Extracted now,
    # wired by the phase that ports the About dialog: the Help menu is not
    # ported yet (no IDM_HELP_* handler exists), so wiring it today would mean
    # inventing a surface the reference has not been measured against.
    "about-chameleon":       "standard/about/chameleon",
    "about-chameleon-dark":  "dark/about/chameleon",
}

# Every reference file that is NOT a shipped asset, with the reason. The verify
# pass fails on any reference file that is neither a mapped asset nor listed here.
def dispositions():
    """reference stem -> (disposition, evidence)"""
    d = {}
    # Blank art: the reference registers a blank 16x16 for "draw nothing", and the
    # views answer nil for that slot (convert_tab_icons.py:63-64, :96-98).
    for stem in ("standard/tabbar/empty", "dark/tabbar/empty"):
        d[stem] = ("blank", "empty.ico is a blank 16x16; the view draws nothing")
    # Dead art: the reference's own .rc never references these. The pin-button
    # hover states are a known Notepad++ quirk — Notepad_plus.rc:346-358 maps
    # IDR_PINTAB_HOVERIN to pinTabButton_pinned.ico and
    # IDR_PINTAB_PINNEDHOVERIN to pinTabButton.ico, so the two "hover" files in
    # the tree are never loaded. withUkraine is commented out at :67.
    for stem in ("standard/tabbar/pinTabButton_hover",
                 "standard/tabbar/pinTabButton_pinnedHover",
                 "dark/tabbar/pinTabButton_hoverIn",
                 "dark/tabbar/pinTabButton_pinnedHoverOnTab",
                 "dark/panels/tabbar/findResult",
                 "light/panels/tabbar/findResult",
                 "standard/about/withUkraine"):
        d[stem] = ("dead", "not referenced by the reference's own .rc")
    # Not art: a 16x16 solid RGB(240,240,240) used as the ReBar band background
    # bitmap for the Find dialog's incremental band (ReBar::setGrayBackground,
    # ToolBar.cpp:818-829, called from FindReplaceDlg.cpp:6955). The port's
    # equivalent is a colour, not a PNG; NppIncrementalSearchBar.mm carries it.
    d["incrementalBg"] = ("colour", "solid RGB(240,240,240) band background")
    # The application icon became AppIcon.icns at Phase 18
    # (tools/convert_app_icon.py, CFBundleIconFile=AppIcon), not a PNG.
    d["npp"] = ("app-icon", "Resources/AppIcon.icns (Phase 18)")
    return d


def all_entries():
    """(port name, reference stem, resources dir) for every shipped asset."""
    out = []
    for name, stem in std_entries():
        out.append((name, stem, "toolbar"))
    for name, stem in fluent_entries():
        out.append((name, stem, "toolbar"))
    for name, stem in TABBAR_MAP.items():
        out.append((name, stem, "tabbar"))
    for name, stem in PANELS_MAP.items():
        out.append((name, stem, port_dir_of(name)))
    for name, stem in EXTRA_MAP.items():
        out.append((name, stem, port_dir_of(name)))
    return out


def native_size(stem):
    """the size the port draws this asset at: the reference's 16px entry when it has
    one, else its smallest entry (the tab close buttons are 11px, iconAbsent 13px,
    the About chameleon 256px)."""
    path = ref_source(stem)
    if path.endswith(".ico"):
        d = open(path, "rb").read()
        ws = [(d[6 + i * 16] or 256) for i in range(struct.unpack_from("<H", d, 4)[0])]
        return 16 if 16 in ws else min(ws)
    if path.endswith(".bmp"):
        return 16
    return png_decode(open(path, "rb").read())[0]


# The reference's own pixels decide whether an asset carries a @2x: it gets one
# exactly when the reference ships a 32px entry (the Fluent sets all do, the
# classic bitmaps do not and take the nearest-neighbour 2x documented by
# convert_toolbar_icons.py). `icon-absent` is the exception the rule would get
# wrong: its source is a single 13px entry, the reference stretches that to the
# icon-list size at draw time (DPIManagerV2::loadIcon), and the port does the same
# by drawing the 13px art at the cell's icon size — so shipping an invented 26px
# copy would replace the reference's pixels with an interpolation of them.
NOSCALE = {"icon-absent"}


def expected_1x(stem):
    native = native_size(stem)
    return native, load_ref(stem, native)


SCALE2X_DIRS = {"toolbar", "findDialog"}


def expected_2x(name, stem, native, dirn):
    """(size, rows) for the @2x companion, or (None, None) when the asset ships 1x
    only.

    The surface decides, not the file: the toolbar (16pt and 32pt sets) and the
    Find dialog's status strip draw their art at points that want a Retina
    representation, so they carry one — the reference's own 32px entry when it has
    one, otherwise the nearest-neighbour 2x that convert_toolbar_icons.py
    documents as the pixel-art equivalent of the Windows DPI stretch. The tab and
    panel surfaces ship 1x only, exactly as the sibling tools left them; whether
    they should grow a @2x is a separate question with its own visual consequences,
    recorded under Phase 74's known gaps rather than answered here."""
    if dirn not in SCALE2X_DIRS or name in NOSCALE or native == 32:
        return None, None
    bigger = load_ref(stem, 32)
    if bigger is not None:
        return 32, bigger
    return native * 2, upscale(load_ref(stem, native))


def load_ref(stem, size):
    """the reference's pixels for `stem` at `size`, or None when the file has no
    entry of that size"""
    path = ref_source(stem)
    if path.endswith(".ico"):
        d = open(path, "rb").read()
        count = struct.unpack_from("<H", d, 4)[0]
        for i in range(count):
            e = 6 + i * 16
            w = d[e] or 256
            h = d[e + 1] or 256
            sz, off = struct.unpack_from("<II", d, e + 8)
            if w != size or h != size:
                continue
            blob = d[off:off + sz]
            if blob[:4] == b"\x89PNG":
                return png_decode(blob)[2]
            return dib_decode(d, off)[2]
        return None
    if path.endswith(".bmp"):
        w, _h, rows = bmp_decode(path)
        return rows if w == size else None
    return png_decode(open(path, "rb").read())[2]


def load_port(path, size):
    if not os.path.exists(path):
        return None
    w, _h, rows = png_decode(open(path, "rb").read())
    return rows if w == size else None


def rows_equal(a, b):
    return a is not None and b is not None and a == b


def extract(force=False):
    written = skipped = 0
    for name, stem, dirn in all_entries():
        os.makedirs(os.path.join(RES, dirn), exist_ok=True)
        native, base = expected_1x(stem)
        if base is None:
            print(f"  !! {name}: no {native}px entry in {stem}")
            continue
        targets = [(os.path.join(RES, dirn, f"{name}.png"), native, base)]
        size2, rows2 = expected_2x(name, stem, native, dirn)
        if rows2 is not None:
            targets.append((os.path.join(RES, dirn, f"{name}@2x.png"), size2, rows2))
        for tpath, size, rows in targets:
            if os.path.exists(tpath) and not force:
                skipped += 1
                continue
            write_png(tpath, len(rows[0]), len(rows), rows)
            written += 1
    print(f"extract: {written} file(s) written, {skipped} already present")
    return written


def verify():
    """the gate: every reference file accounted for, every shipped asset pixel-exact."""
    problems = []
    checked = 0
    shipped = set()

    for name, stem, dirn in all_entries():
        shipped.add(stem)
        base = os.path.join(RES, dirn, name)
        native, want = expected_1x(stem)
        if not rows_equal(load_port(f"{base}.png", native), want):
            problems.append(f"{name}.png != {stem} @{native}"
                            f"  (port {'yes' if os.path.exists(base + '.png') else 'MISSING'})")
            continue
        size2, want2 = expected_2x(name, stem, native, dirn)
        if want2 is not None and not rows_equal(load_port(f"{base}@2x.png", size2), want2):
            problems.append(f"{name}@2x.png != {stem} @{size2}"
                            f"  (port {'yes' if os.path.exists(base + '@2x.png') else 'MISSING'})")
            continue
        checked += 1

    # Everything the reference ships must be shipped, dead, blank, colour or app-icon.
    disp = dispositions()
    all_stems = set()
    for root, _dirs, files in os.walk(REF):
        for f in files:
            if f.startswith(".") or f == ".DS_Store":
                continue
            rel = os.path.relpath(os.path.join(root, f), REF)
            all_stems.add(os.path.splitext(rel)[0])
    unaccounted = sorted(all_stems - shipped - set(disp))
    for s in unaccounted:
        problems.append(f"unaccounted reference file: {s}")

    print(f"verify: {checked} asset(s) pixel-identical to the reference")
    print(f"        {len(shipped)} of {len(all_stems)} reference files shipped as PNGs")
    print(f"        {len(disp)} carry a disposition")
    for stem in sorted(disp):
        kind, why = disp[stem]
        print(f"          {kind:9} {stem}  — {why}")
    if problems:
        print(f"\nPROBLEMS ({len(problems)}):")
        for p in problems:
            print("  ", p)
        return 1
    print("\nthe reference's icon tree is fully accounted for")
    return 0


def main():
    mode = sys.argv[1] if len(sys.argv) > 1 else "extract"
    if mode == "--verify":
        sys.exit(verify())
    if mode == "--list":
        for name, stem, dirn in sorted(all_entries()):
            print(f"{dirn}/{name}.png  <-  {stem}")
        return
    extract(force=(mode == "--force"))
    sys.exit(verify())


if __name__ == "__main__":
    main()
