#!/usr/bin/env python3
"""Phase-59 QA parity: verifies the offscreen print renders numerically.

Reads the p59-qa: log lines (page counts, per-page chrg, frame) and the PNGs
the NPP_QA_PHASE59 renderers produced, and asserts the Printer.cpp geometry on
the pixels: the header rule at rc.top - hl/4, the footer rule at
rc.bottom + fl/4, the band ink, the page-number substitution and the white
margins. Never touches a printer (the port side only renders into
CGBitmapContext/CGPDFContext).

Usage: parity.py <mode> <out-dir> <log-file>
"""
import re
import sys
import os

from PIL import Image

def dark_rows(img, x0, x1, thresh=128, frac=0.5):
    """Rows in [0,h) whose [x0,x1) span is at least frac dark."""
    px = img.load()
    w, h = img.size
    x1 = min(x1, w - 1)
    out = []
    for y in range(h):
        dark = sum(1 for x in range(x0, x1 + 1, 2) if px[x, y] < thresh)
        if dark / ((x1 - x0) / 2 + 1) >= frac:
            out.append(y)
    return out

def ink_bbox(img, x0, y0, x1, y1, thresh=128):
    px = img.load()
    minx = miny = 1 << 30
    maxx = maxy = -1
    for y in range(y0, y1):
        for x in range(x0, x1):
            if px[x, y] < thresh:
                if x < minx: minx = x
                if x > maxx: maxx = x
                if y < miny: miny = y
                if y > maxy: maxy = y
    return None if maxx < 0 else (minx, miny, maxx, maxy)

def main():
    mode, out, log = sys.argv[1], sys.argv[2], sys.argv[3]
    text = open(log).read()
    m = re.search(r"p59-qa: (\w+) (.*)", text)
    assert m, "no p59-qa: line in the log"
    kv = dict(re.findall(r"(\w+)=\[?([^\] ,]+)\]?", m.group(2)))
    fails = []
    def check(cond, what):
        print(("PASS " if cond else "FAIL ") + what)
        if not cond:
            fails.append(what)

    if mode == "ff":
        n, n2, n3 = (int(kv["pages"].split("/")[i]) for i in range(3))
        check(n == 2 and n2 == 2 and n3 == 2, "ff: two pages measured/pdf/png")
        p1 = [int(v) for v in m.group(2).split("p1=[")[1].split("]")[0].split(",")]
        p2 = [int(v) for v in m.group(2).split("p2=[")[1].split("]")[0].split(",")]
        ff = int(kv["ff"])
        check(p1 == [0, ff - 1], f"ff: page 1 stops at foundFormFeed-1 ({p1})")
        check(p2[0] == ff + 1, f"ff: page 2 resumes after the FF ({p2})")
        pngs = sorted(f for f in os.listdir(out) if f.endswith(".png"))
        check(len(pngs) == 2, "ff: two page PNGs written")
        # The FF line itself prints on page 2 (Scintilla formats whole lines
        # past cpMax; the reference quirk kept): page 2 carries the same line
        # count as page 1.
        im1 = Image.open(os.path.join(out, "page-001.png")).convert("L")
        im2 = Image.open(os.path.join(out, "page-002.png")).convert("L")
        body1 = sum(1 for y in range(5, 700) if any(
            im1.getpixel((x, y)) < 128 for x in range(20, 560, 2)))
        body2 = sum(1 for y in range(5, 700) if any(
            im2.getpixel((x, y)) < 128 for x in range(20, 560, 2)))
        check(body1 > 0 and abs(body1 - body2) <= 2,
              f"ff: both pages carry body text rows ({body1}/{body2})")

    elif mode == "sel":
        n = int(kv["pages"])
        p1 = [int(v) for v in m.group(2).split("p1=[")[1].split("]")[0].split(",")]
        check(n == 1 and p1 == [5, 20],
              f"sel: startPos 20 > endPos 5 prints the swapped range {p1}")

    else:  # bands
        n, n2, n3 = (int(kv["pages"].split("/")[i]) for i in range(3))
        check(n == n2 == n3 and n >= 2, f"bands: measure/pdf/png agree ({n}/{n2}/{n3})")
        rc = [int(v) for v in m.group(2).split("rc=[")[1].split("]")[0].split(",")]
        rcPage = [int(v) for v in m.group(2).split("rcPage=[")[1].split("]")[0].split(",")]
        hl, fl, pm = int(kv["hl"]), int(kv["fl"]), int(kv["printMarge"])
        check(rcPage == [0, 0, 611, 791], f"bands: rcPage is the page minus one ({rcPage})")
        check(pm == fl + fl // 2, f"bands: printMarge = fl + fl/2 ({pm})")
        check(rc[0] == 28 + pm and rc[1] == 28 + pm + hl + hl // 2,
              f"bands: rc.top = 28mm + printMarge + hl + hl/2 ({rc})")

        pngs = sorted(f for f in os.listdir(out) if f.endswith(".png"))
        check(len(pngs) == n, f"bands: one PNG per page ({len(pngs)})")
        pdf = os.path.join(out, "bands.pdf")
        raw = open(pdf, "rb").read()
        npages = len(re.findall(rb"/Type\s*/Page[^s]", raw))
        check(npages == n, f"bands: the PDF carries {n} pages ({npages})")

        im = Image.open(os.path.join(out, pngs[0])).convert("L")
        L, T, R, B = rc
        # Header rule: rc.top - hl/4 (+0.5 pixel center).
        want = T - hl / 4.0 + 0.5
        rows = dark_rows(im, L, R)
        rule = [y for y in rows if abs(y - want) <= 2]
        check(bool(rule), f"bands: header rule at y={want:.1f} (dark rows {rows[:6]})")
        # Footer rule: rc.bottom + fl/4.
        wantf = B + fl / 4.0 + 0.5
        rulef = [y for y in rows if abs(y - wantf) <= 2]
        check(bool(rulef), f"bands: footer rule at y={wantf:.1f}")
        # Band ink: the three header fields above the rule, the page number
        # below the footer rule near the right edge.
        hband = (L, max(0, int(want) - hl - 2), R, int(want) - 1)
        check(ink_bbox(im, *hband) is not None, "bands: header band carries ink")
        fright = ink_bbox(im, R - 40, int(wantf) + 2, R, int(wantf) + fl + 4)
        check(fright is not None, "bands: footer-right page number ink")
        # White margins: the top strip and the left strip stay white.
        strip = im.crop((0, 0, 612, int(T - hl * 2))).getextrema()
        check(strip[0] == 255, "bands: the strip above the header band is white")
        left = im.crop((0, 0, 20, 792)).getextrema()
        check(left[0] == 255, "bands: the left margin strip is white")
        # The page-number substitution: page 2 shows a different number.
        if len(pngs) >= 2:
            im2 = Image.open(os.path.join(out, pngs[1])).convert("L")
            box = (R - 40, int(wantf) + 2, R, int(wantf) + fl + 4)
            b1 = ink_bbox(im, *box)
            b2 = ink_bbox(im2, *box)
            pat1 = [im.getpixel((x, y)) for x in range(box[0], box[2]) for y in range(box[1], box[3])]
            pat2 = [im2.getpixel((x, y)) for x in range(box[0], box[2]) for y in range(box[1], box[3])]
            check(b1 != b2 and pat1 != pat2,
                  "bands: the footer page number differs between pages 1 and 2")

    print("\n%d checks failed" % len(fails))
    sys.exit(1 if fails else 0)

main()
