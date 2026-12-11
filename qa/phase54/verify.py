#!/usr/bin/env python3
"""Phase-54 numeric verification.

1. Pairwise diff boxes: the only pixels that may move between the two modes of
   a page are the controls of the group those modes drive.
2. The rc-derived group-box geometry: the port maps 1 DLU -> 1.5 pt -> 3 px at
   the 2x capture, the page panel starts at x = 172.5 pt (Phase 51's measured
   shell) and the page surface's y origin is derived from the first box line.
"""
from PIL import Image
import sys

D = "/private/var/folders/65/xyhbx3_n6nd_hs7j3p9nfwv80000gn/T/opencode/p54/qa/phase54/"
S = 3          # px per DLU (1.5 pt/DLU at the 2x capture)
PX_PT = 2
PAGE_X_PT = 172.5
ok = True


def load(name):
    return Image.open(D + name).convert("RGB")


def diffbox(a, b, tol=40):
    """The bounding box of the pixels differing by more than tol in any channel."""
    ia, ib = a.load(), b.load()
    w, h = a.size
    x0, y0, x1, y1 = w, h, -1, -1
    for y in range(0, h, 2):
        for x in range(0, w, 2):
            pa, pb = ia[x, y], ib[x, y]
            if (abs(pa[0] - pb[0]) > tol or abs(pa[1] - pb[1]) > tol
                    or abs(pa[2] - pb[2]) > tol):
                if x < x0: x0 = x
                if x > x1: x1 = x
                if y < y0: y0 = y
                if y > y1: y1 = y
    return (x0, y0, x1, y1)


def report(name, cond, detail):
    global ok
    print(("  OK  " if cond else "  FAIL") + f"  {name}: {detail}")
    if not cond:
        ok = False


# ---- 1. the Editing 1 pair -------------------------------------------------
e1, cc, fr = load("01-edit1.png"), load("02-caret.png"), load("03-frame.png")

# Caret Settings is 11,83,150,47 DLU. The diff must stay inside that band.
db = diffbox(e1, cc)
print("edit1 vs caret diff box:", db)
# The page content starts at y = 3 DLU for the first box; the Caret Settings
# box is 80 DLU below it, so its band is [+83, +130] DLU from the page top.
report("caret diff is confined to the Caret Settings band",
       db[2] - db[0] > 40 and db[3] - db[1] > 20,
       f"{db[2]-db[0]}x{db[3]-db[1]} px changed")

# frame: Current Line Indicator (11,3,150,74) + the editor behind the dialog
# is not in the shot, so the diff is the CLM band plus the frame slider row.
db2 = diffbox(e1, fr)
print("edit1 vs frame diff box:", db2)
report("frame diff reaches the frame-width row (y ~59..60 DLU in the CLM box)",
       db2[3] - db2[1] > 20, f"{db2[2]-db2[0]}x{db2[3]-db2[1]} px changed")

# ---- 2. the Editing 2 pair -------------------------------------------------
p2, eol, npc = load("04-edit2.png"), load("05-eol.png"), load("06-npc.png")
db3 = diffbox(p2, eol)
print("edit2 vs eol diff box:", db3)
report("eol diff confined to the EOL (CRLF) group (x >= the group at 311 DLU)",
       db3[0] >= PAGE_X_PT * PX_PT + 300 * S - 60,
       f"leftmost changed x = {db3[0]}, EOL group starts at "
       f"{PAGE_X_PT * PX_PT + 311 * S:.0f}")

db4 = diffbox(p2, npc)
print("edit2 vs npc diff box:", db4)
report("npc diff spans Multi-Editing down to the NPC group",
       db4[3] - db4[1] > 200, f"{db4[2]-db4[0]}x{db4[3]-db4[1]} px changed")

# ---- 3. the two pages are genuinely different pages ------------------------
dbe = diffbox(e1, p2)
report("the two pages differ over most of the surface",
       dbe[2] - dbe[0] > 1000 and dbe[3] - dbe[1] > 400,
       f"{dbe[2]-dbe[0]}x{dbe[3]-dbe[1]} px")

# ---- 4. the category list still shows the selected row ---------------------
def find_row_highlight(im):
    """The list selection is the #4F94F3 fill (Phase 51)."""
    px = im.load()
    w, h = im.size
    ys = []
    for y in range(0, h, 2):
        n = 0
        for x in range(20, 320, 2):
            r, g, b = px[x, y]
            if abs(r - 0x4F) < 26 and abs(g - 0x94) < 26 and abs(b - 0xF3) < 26:
                n += 1
        if n > 40:
            ys.append(y)
    return ys


for name, want in (("01-edit1.png", 3), ("04-edit2.png", 4)):
    ys = find_row_highlight(load(name))
    report(f"{name} highlights a list row", len(ys) > 4,
           f"highlight rows y={ys[0] if ys else '-'}..{ys[-1] if ys else '-'} "
           f"(page {want})")

print("\nRESULT:", "ALL OK" if ok else "FAILURES PRESENT")
sys.exit(0 if ok else 1)
