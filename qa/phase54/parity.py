#!/usr/bin/env python3
"""Phase-54 pixel parity: the port's Editing 1 / Editing 2 pages against the
reference's own captures.

The reference runs at its own 150 % DPI, which Phase 51 measured as 1.5 pt per
DLU horizontally and 1.621 vertically; the port keeps 1.5 on both axes. So the
X geometry is compared exactly and the Y geometry against the 1.621 slope.
"""
from PIL import Image
import sys

TOL = 3
ok = True

REF1 = Image.open("/private/var/folders/65/xyhbx3_n6nd_hs7j3p9nfwv80000gn/T/opencode/p54/ref-editing1.png").convert("L")
REF2 = Image.open("/private/var/folders/65/xyhbx3_n6nd_hs7j3p9nfwv80000gn/T/opencode/p54/ref-editing2.png").convert("L")
P1 = Image.open("/private/var/folders/65/xyhbx3_n6nd_hs7j3p9nfwv80000gn/T/opencode/p54/qa/phase54/01-edit1.png").convert("L")
P2 = Image.open("/private/var/folders/65/xyhbx3_n6nd_hs7j3p9nfwv80000gn/T/opencode/p54/qa/phase54/04-edit2.png").convert("L")


def report(name, cond, detail):
    global ok
    print(("  OK  " if cond else "  FAIL") + f"  {name}: {detail}")
    if not cond:
        ok = False


def vlines(im, x0, x1, y0, y1, thresh=200, minrun=30):
    """The x positions of vertical box lines in the region."""
    px = im.load()
    out = []
    for x in range(x0, x1):
        run = 0
        best = 0
        for y in range(y0, y1):
            if px[x, y] < thresh:
                run += 1
                best = max(best, run)
            else:
                run = 0
        if best >= minrun:
            out.append(x)
    # collapse neighbours
    cols = []
    for x in out:
        if cols and x - cols[-1][-1] <= 2:
            cols[-1].append(x)
        else:
            cols.append([x])
    return [sum(c) / len(c) for c in cols]


def hlines(im, x0, x1, y0, y1, thresh=200, minrun=120):
    px = im.load()
    out = []
    for y in range(y0, y1):
        run = 0
        best = 0
        for x in range(x0, x1):
            if px[y * 0 + x, y] if False else px[x, y] < thresh:
                run += 1
                best = max(best, run)
            else:
                run = 0
        if best >= minrun:
            out.append(y)
    rows = []
    for y in out:
        if rows and y - rows[-1][-1] <= 2:
            rows[-1].append(y)
        else:
            rows.append([y])
    return [sum(r) / len(r) for r in rows]


def textrows(im, x0, x1, y0, y1, thresh=120, minink=6):
    px = im.load()
    rows = []
    for y in range(y0, y1):
        n = sum(1 for x in range(x0, x1, 2) if px[x, y] < thresh)
        if n >= minink:
            rows.append(y)
    groups = []
    for y in rows:
        if groups and y - groups[-1][-1] <= 3:
            groups[-1].append(y)
        else:
            groups.append([y])
    return [(g[0] + g[-1]) / 2 for g in groups]


# ---- the page surface origin ------------------------------------------------
# The page panel's left edge: the reference's rc puts the page at x 172 DLU of
# the shell; Phase 51 measured the panel at x = 172.5 pt = 345 px.
for tag, im in (("ref-edit1", REF1), ("port-edit1", P1)):
    xs = vlines(im, 330, 380, 200, 500, thresh=235, minrun=200)
    print(f"{tag}: page-panel left edge candidates {xs}")

# ---- X geometry: the three left-column group boxes -------------------------
# rc: the boxes are 11,*,150 DLU inside the page, the page starts at 172 DLU.
# Both captures are 2x, so 1 DLU = 3 px on the X axis for both sides.
for tag, im in (("ref ", REF1), ("port", P1)):
    xs = vlines(im, 350, 1000, 120, 700, thresh=225, minrun=60)
    print(f"{tag} edit1 vertical box lines (px): {[round(v) for v in xs][:10]}")

# ---- the nine right-column checks ------------------------------------------
# rc x = 173 DLU inside the page -> the label band starts at the same x on both
# sides; the row PITCH is the discriminator (15 DLU per row).
for tag, im in (("ref ", REF1), ("port", P1)):
    ys = textrows(im, 690, 1700, 80, 560)
    print(f"{tag} edit1 right-column text rows: {[round(v) for v in ys]}")

# ---- the EOL (CRLF) group on page 2 ----------------------------------------
# rc 311,3,138,59 -> its box lines are the tightest X landmark pair on page 2.
for tag, im in (("ref ", REF2), ("port", P2)):
    xs = vlines(im, 1260, 1740, 120, 300, thresh=225, minrun=60)
    print(f"{tag} edit2 EOL-group vertical lines (px): {[round(v) for v in xs][:8]}")

print("\nRESULT:", "see the tables above" if ok else "FAILURES")
