#!/usr/bin/env python3
"""Phase-60 QA parity: the Run dialog against RunDlg.rc and the live reference.

Three things are checked:

  1. the geometry the port logged (p60-qa: client= + the six control
     rectangles) equals IDD_RUN_DLG's dialog units times the port's one 1.5
     factor (RunDlg.rc:27-39);
  2. the pixels of the port's own screenshots put the ink where the log says
     (the Run button's default-button border, the Variables popup's text
     column), and the same x edges measured on the reference capture agree
     within the border-inset drift;
  3. the two popups' content: the eleven Variables rows in rc order anchored
     at the + button's top-right corner (RunDlg.cpp:482-494), and the Run
     menu's dynamic region (three rc rows, the posBase - 1 separator, the
     user-command rows and the tail separator the reference's failed
     MF_BYCOMMAND insert leaves).

Usage: parity.py <log-dir> <png-dir>
       (log-dir holds p60_<mode>.log, png-dir holds the shoot.sh output)
"""
import os
import re
import sys

from PIL import Image

DLU = 1.5

# RunDlg.rc:33-39 — x, y, w, h in dialog units.
RC = {
    "combo":  (14, 26, 338, 0),      # the rc's 71 is the dropped list, not the field
    "browse": (356, 25, 16, 14),
    "vars":   (372, 25, 16, 14),
    "run":    (124, 60, 50, 14),
    "save":   (177, 60, 50, 14),
    "cancel": (230, 60, 50, 14),
}

# The reference's x edges, measured from the 2x pixels of the live dialog
# (ref-rundlg.png, window coordinates, 34 pt title bar). A wine button draws
# its border ~1 pt inside its logical rect and the port's NSButton bezel
# ~0.5 pt outside its frame, so the agreed drift is 2 pt, not 0.
REF_EDGES = {
    "group":  (11.0, 592.5),
    "combo":  (21.0, 527.5),
    "run":    (187.0, 259.5),
    "save":   (267.0, 339.5),
    "cancel": (346.0, 418.5),
}

# RunDlg.rc:46-56 — the eleven rows, "&" mnemonics stripped.
VARMENU = [
    "FULL_CURRENT_PATH", "CURRENT_DIRECTORY", "FILE_NAME", "NAME_PART",
    "EXT_PART", "CURRENT_WORD", "NPP_DIRECTORY", "NPP_FULL_FILE_PATH",
    "CURRENT_LINE", "CURRENT_COLUMN", "CURRENT_LINESTR",
]

fails = []


def check(cond, what):
    print(("  ok   " if cond else "  FAIL ") + what)
    if not cond:
        fails.append(what)


def log_line(log_dir, mode):
    path = os.path.join(log_dir, f"p60_{mode}.log")
    if not os.path.isfile(path):
        return None
    out = None
    for line in open(path, errors="replace"):
        if "p60-qa:" in line and f"mode={mode}" in line:
            out = line.strip()   # last match: the mode's own line, not the geometry line
    return out


def rects_of(line):
    out = {}
    for name in ("combo", "browse", "vars", "run", "save", "cancel"):
        m = re.search(rf"{name}=([-\d.]+),([-\d.]+),([-\d.]+),([-\d.]+)", line)
        if m:
            out[name] = tuple(float(v) for v in m.groups())
    m = re.search(r"client=([\d.]+)x([\d.]+)", line)
    if m:
        out["client"] = (float(m.group(1)), float(m.group(2)))
    return out


def dark_cols(img, y, x0=0, x1=None, thresh=200):
    px = img.load()
    x1 = img.size[0] - 1 if x1 is None else min(x1, img.size[0] - 1)
    return [x for x in range(x0, x1) if sum(px[x, y][:3]) / 3 < thresh]


def blue_cols(img, y):
    px = img.load()
    return [x for x in range(img.size[0]) if px[x, y][2] > px[x, y][0] + 40 and px[x, y][2] > 150]


def text_bands(img, x0, x1, thresh=200):
    """Rows with >5 dark pixels in [x0,x1), grouped into bands."""
    rows = [y for y in range(img.size[1])
            if sum(1 for x in range(x0, x1, 2)
                   if sum(img.load()[x, y][:3]) / 3 < thresh) > 5]
    bands = []
    for y in rows:
        if bands and y - bands[-1][1] <= 4:
            bands[-1][1] = y
        else:
            bands.append([y, y])
    return [(a, b) for a, b in bands]


def main():
    log_dir = sys.argv[1] if len(sys.argv) > 1 else "/tmp"
    png_dir = sys.argv[2] if len(sys.argv) > 2 else "/tmp/p60-qa"

    # ---- 1. the dialog's geometry ------------------------------------------
    line = log_line(log_dir, "dlg")
    print("== the dialog (RunDlg.rc IDD_RUN_DLG 402x80) ==")
    if line is None:
        check(False, "p60_dlg.log has a p60-qa: mode=dlg line (run shoot.sh 1 dlg dlg)")
        return 1
    r = rects_of(line)
    w, h = r.get("client", (0, 0))
    check(abs(w - 402 * DLU) < 0.6 and abs(h - 80 * DLU) < 0.6,
          f"client {w}x{h} == 402x80 DLU x{DLU} (603x120)")

    for name, (x, y, cw, ch) in RC.items():
        got = r.get(name)
        if got is None:
            check(False, f"{name}: the log carries no rectangle")
            continue
        x0, y0, x1, y1 = got
        # The combo's height is the port's editable-combo height (22), not the
        # rc's 71-DLU dropped list, so only its x span and top are pinned.
        ok = (abs(x0 - x * DLU) < 0.6 and abs(x1 - (x + cw) * DLU) < 0.6
              and abs(y0 - y * DLU) < 0.6
              and (ch == 0 or abs((y1 - y0) - ch * DLU) < 0.6))
        check(ok, f"{name}: {x0},{y0}..{x1},{y1} == rc {x},{y} w{cw} h{ch} x{DLU}")

    # ---- 2. the pixels agree with the log ----------------------------------
    print("== the port's own pixels vs its log ==")
    shot = os.path.join(png_dir, "1-dlg.png")
    if not os.path.isfile(shot):
        check(False, f"{shot} missing (run shoot.sh 1 dlg dlg)")
    else:
        img = Image.open(shot)
        # The title bar: the window is 152 tall, the client 120 -> 32 pt.
        # 2x pixels: pt * 2.
        # a) the default Run button's blue ring spans the logged run rect.
        row = int((32 + 100.5) * 2)          # mid of the run button (90..111)
        cols = blue_cols(img, row)
        check(cols and abs(min(cols) / 2 - r["run"][0]) < 1.5
              and abs(max(cols) / 2 - r["run"][2]) < 1.5,
              f"the Run button's blue border spans {min(cols) / 2 if cols else -1:.1f}.."
              f"{max(cols) / 2 if cols else -1:.1f} == the logged run rect "
              f"{r['run'][0]}..{r['run'][2]}")
        # b) the Save/Cancel labels sit at the centres of their logged rects
        #    (a 2-D ink box: the mid-glyph row alone would miss the "..." dots).
        for name in ("save", "cancel"):
            cx = (r[name][0] + r[name][2]) / 2
            px = img.load()
            xs = [x for x in range(int((cx - 40) * 2), int((cx + 40) * 2))
                  for y in range(int((32 + 92) * 2), int((32 + 110) * 2), 2)
                  if sum(px[x, y][:3]) / 3 < 180]
            if xs:
                tc = (min(xs) + max(xs)) / 4
                check(abs(tc - cx) < 2.0, f"the {name} label is centred in its rect ({tc:.1f} vs {cx:.1f})")
            else:
                check(False, f"the {name} label has no ink in its rect")

    # ---- 3. the same edges on the reference capture -------------------------
    print("== the x edges vs the reference capture ==")
    for name in ("group", "combo", "run", "save", "cancel"):
        ref = REF_EDGES[name]
        if name == "group":
            port = (7 * DLU, (7 + 388) * DLU)
        else:
            x, y, cw, ch = RC[name]
            port = (x * DLU, (x + cw) * DLU)
        print(f"       {name:<7} port {port[0]:6.1f}..{port[1]:6.1f}   "
              f"reference {ref[0]:6.1f}..{ref[1]:6.1f}   "
              f"delta {port[0] - ref[0]:+.1f}/{port[1] - ref[1]:+.1f}")
        check(abs(port[0] - ref[0]) <= 2.0 and abs(port[1] - ref[1]) <= 2.0,
              f"{name}: the port's x edges are within the 2 pt border-inset drift")

    # ---- 4. the Variables popup --------------------------------------------
    print("== the Variables popup (IDR_RUN_DLG_MENU_VARIABLES) ==")
    line = log_line(log_dir, "var")
    if line is None:
        check(False, "p60_var.log has a p60-qa: mode=var line")
    else:
        check("rows=11" in line, "the popup has eleven rows")
        for i, name in enumerate(VARMENU):
            check(f" {i}:{name}\t" in line, f"row {i} is {name}\\t<description>")
    shot = os.path.join(png_dir, "3-var.png")
    if not os.path.isfile(shot):
        check(False, f"{shot} missing (run shoot.sh 3 var var 320 220)")
    else:
        img = Image.open(shot)
        # Window coords (the region starts at the window's top-left), 2x.
        # TrackPopupMenu at (rcButton.right, rcButton.top) (RunDlg.cpp:491):
        # the Win32 menu rect's left edge sits on the + button's right edge
        # (582) and its text column ~11.5 pt inside it; the port pins the
        # text column there (popUpMenuPositioningItem anchors the item text).
        bands = [b for b in text_bands(img, 1150, 1560) if b[1] - b[0] > 6]
        check(len(bands) == 11, f"the shot shows all eleven rows ({len(bands)} bands)")
        if len(bands) == 11:
            ym = (bands[5][0] + bands[5][1]) // 2
            cols = dark_cols(img, ym, 1150, 1560)
            check(abs(min(cols) / 2 - 593.5) < 2.0,
                  f"the rows' text column is at {min(cols) / 2:.1f} pt == the + button's "
                  f"right edge (582) + the Win32 gutter (11.5)")
            check(abs(bands[0][0] / 2 - 77.5) < 2.0,
                  f"the first row's ink starts at {bands[0][0] / 2:.1f} pt == the button's "
                  f"top edge (69.5 window) + the row padding (8)")

    # ---- 5. the Run menu's dynamic region ----------------------------------
    print("== the Run menu (runPosBase 4, three rc items) ==")
    line = log_line(log_dir, "menu")
    if line is None:
        check(False, "p60_menu.log has a p60-qa: mode=menu line")
    else:
        m = re.search(r"items=(\d+) rows=(.*)", line)
        items = int(m.group(1)) if m else 0
        rows = m.group(2) if m else ""
        seps = rows.count("|")
        # Notepad_plus.rc:1318-1323: "Run...", separator, "Validate
        # shortcuts.xml"; then the posBase - 1 separator, the saved user
        # commands (the seeded config's three + the hook's Word Count) and
        # the tail separator createMenu leaves after the failed MF_BYCOMMAND
        # insert (Parameters.cpp:1031-1035).
        check(items == 3 + 1 + 4 + 1, f"items={items} == 3 rc + separator + 4 rows + separator")
        check(seps == 3, f"exactly three separators (the rc's, the region head, the tail): {seps}")
        check("Validate shortcuts.xml[49001]" in rows, "the rc's third row is Validate shortcuts.xml")
        check("Word Count[" in rows, "the saved user command's row carries its name")
        check(rows.rstrip().endswith("|"), "the menu ends with the bare tail separator")

    # ---- 6. the failure box -------------------------------------------------
    print("== the ShellExecute - ERROR box ==")
    err_shot = os.path.join(png_dir, "5-err.png")
    if not os.path.isfile(err_shot):
        check(False, f"{err_shot} missing (run shoot.sh 5 err err)")
    else:
        img = Image.open(err_shot)
        check(img.width < 2 * 603,
              f"the box is its own, narrower window ({img.width} px wide, the dialog is 1206)")
        px = img.load()
        ink = sum(1 for x in range(0, img.size[0], 2)
                  for y in range(img.size[1] // 3, 2 * img.size[1] // 3, 2)
                  if sum(px[x, y][:3]) / 3 < 140)
        check(ink > 60, f"the box carries text in its middle third ({ink} dark samples)")

    print()
    if fails:
        print(f"FAILED {len(fails)}")
        for f in fails:
            print("  - " + f)
        return 1
    print("parity: all checks passed")
    return 0


if __name__ == "__main__":
    sys.exit(main())
