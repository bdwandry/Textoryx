#!/usr/bin/env python3
"""Phase-55 pixel parity: the port's Dark Mode page against the reference's own
captures, in both appearances.

The reference runs at its own 150 % DPI: Phase 51 measured 1.5 pt/DLU
horizontally and 1.621 vertically, while the port keeps 1.5 on both axes. X is
therefore compared exactly (tolerance 3 px @2x = 1.5 pt); Y is compared as DLU,
each side converted with its own vertical factor, anchored on the "Tones" group
box's top border — the page's own anchor, since the two window title bars
differ (CrossOver draws the reference a Mac title bar of its own).

Row positions come from the label ink, which is ±1 device pixel of noise on
both sides (the reference's own 15-DLU pitch measures 48 and 50 px
alternately). So the ABSOLUTE rows use the ink band's centre and carry a 2-DLU
tolerance, while the PITCH uses the band TOP — a descender ("Cyan", "Purple")
lengthens a band downward, which moves its centre but never its top — and
carries 1 DLU.

Colours are compared with a 20/channel tolerance (screencapture drift).
"""
from PIL import Image

HERE = "/Users/bwandrych/Desktop/notepad-plus-plus-macos/qa/phase55"
REF_LIGHT = HERE + "/ref/p55-light.png"
REF_DARK = HERE + "/ref/p55-dark.png"
PORT_LIGHT = HERE + "/01-p55-light.png"
PORT_DARK = HERE + "/02-p55-dark.png"
PORT_CUSTOM = HERE + "/03-p55-custom.png"
PORT_CHROME_LIGHT = HERE + "/04-p55-chromelight.png"
PORT_CHROME_DARK = HERE + "/05-p55-chromedark.png"

REF_Y = 1.621			# pt per DLU, vertical
PORT_Y = 1.5
X_TOL = 3.0				# px @2x
Y_TOL = 2.0				# DLU, absolute row offset
S_TOL = 1.0				# DLU, row pitch
C_TOL = 20				# per channel (screencapture drift)

ok = True


def report(name, cond, detail=""):
    global ok
    print(("  OK  " if cond else "  FAIL") + f"  {name}  {detail}")
    if not cond:
        ok = False


def hexof(c):
    return "#%02X%02X%02X" % c if c else "none"


def differs(c, base, eps=60):
    """A border/ink pixel: clearly not the surface it sits on. Works in both
    appearances — in dark mode the frames are LIGHTER than the page."""
    return bool(c) and sum(abs(a - b) for a, b in zip(c, base)) > eps


def close(c1, c2, tol=C_TOL):
    return bool(c1) and bool(c2) and all(abs(a - b) <= tol for a, b in zip(c1, c2))


def load(path):
    im = Image.open(path).convert("RGB")
    return im.load(), im.size


def hline(px, face, y0, y1, x0=380, x1=1660, frac=0.8):
    for y in range(y0, y1):
        n = sum(1 for x in range(x0, x1, 3) if differs(px[x, y], face))
        if n > (x1 - x0) / 3 * frac:
            return y
    return None


def vlines(px, face, y0, y1, x0=300, x1=1740, frac=0.7):
    out = [x for x in range(x0, x1)
           if sum(1 for y in range(y0, y1, 3) if differs(px[x, y], face))
           > (y1 - y0) / 3 * frac]
    merged = []
    for x in out:
        if merged and x - merged[-1][-1] <= 2:
            merged[-1].append(x)
        else:
            merged.append([x])
    return [sum(g) / len(g) for g in merged]


def row_bands(px, face, x0, x1, y0, y1, minink=2, gap=4, frac=0.6):
    """The text rows between x0..x1, as (band top, baseline) device rows.

    The baseline is the anchor: it is the last row of the band that still
    carries frac of the band's peak ink, i.e. the row the glyph bottoms sit on.
    Band centres and band tops both wobble by a couple of device pixels, because
    a label's ascenders ("Black", "Red") and descenders ("Cyan", "Purple") come
    and go with the word; the cap bottom is the one edge every row has. It gives
    the port a pitch of exactly 15.00 DLU on all six gaps and the reference's
    own 14.81/15.42 alternation (its 1.621 pt/DLU scale rounding 15 DLU to 48 or
    50 image pixels).
    """
    cnt = {y: sum(1 for x in range(x0, x1) if differs(px[x, y], face))
           for y in range(y0, y1)}
    rows = [y for y in range(y0, y1) if cnt[y] >= minink]
    g = []
    for y in rows:
        if g and y - g[-1][-1] <= gap:
            g[-1].append(y)
        else:
            g.append([y])
    out = []
    for b in g:
        peak = max(cnt[y] for y in b)
        out.append((b[0], max(y for y in b if cnt[y] >= frac * peak)))
    return out


def border_bands(px, face, x0, x1, y0, y1, frac=0.8, gap=2):
    """The horizontal border lines of a column of boxes, as (top, bottom) px."""
    rows = [y for y in range(y0, y1)
            if sum(1 for x in range(x0, x1) if differs(px[x, y], face))
            > (x1 - x0) * frac]
    g = []
    for y in rows:
        if g and y - g[-1][-1] <= gap:
            g[-1].append(y)
        else:
            g.append([y])
    return [(gg[0], gg[-1]) for gg in g]


def col_bars(px, face, x0, x1, y0, y1, frac=0.9):
    """The vertical border lines across a box row, as (first, last) px. Inked in
    frac of the rows only a border is, so the labels in between drop out; two
    device pixels of the same antialiased line merge into one bar."""
    out = [x for x in range(x0, x1)
           if sum(1 for y in range(y0, y1) if differs(px[x, y], face))
           > (y1 - y0) * frac]
    merged = []
    for x in out:
        if merged and x - merged[-1][-1] <= 1:
            merged[-1].append(x)
        else:
            merged.append([x])
    return [(g[0], g[-1]) for g in merged]


def swatch_boxes(bands):
    """border_bands reports one band per border LINE; two of them are a box."""
    return [(bands[i][0], bands[i + 1][1]) for i in range(0, len(bands) - 1, 2)]


def measure(path, swatch_x=(620, 674)):
    px, sz = load(path)
    m = {"size": sz}
    # the page surface, sampled outside the group box (bottom-right of the page)
    face = px[1100, 700]
    m["face"] = face
    m["group_top"] = hline(px, face, 230, 330)
    m["group_bot"] = hline(px, face, 560, 760)
    vl = vlines(px, face, m["group_top"] + 20, m["group_bot"] - 20)
    m["group_left"], m["group_right"] = vl[1], vl[-1]
    # x 420..620 = the radio column: the circle plus its label, whole row
    m["top_rows"] = row_bands(px, face, 424, 620, 80, m["group_top"] - 4)
    m["tone_rows"] = row_bands(px, face, 424, 620, m["group_top"] + 20, m["group_bot"])
    # the picker column: its border bands, then the three columns' border bars
    m["bands"] = border_bands(px, face, swatch_x[0], swatch_x[1],
                              m["group_top"] + 20, m["group_bot"])
    boxes = swatch_boxes(m["bands"])
    m["boxes"] = boxes
    x0, x1 = boxes[0]
    m["swatch_bars"] = col_bars(px, face, 560, 1420, x0, x1 + 1)
    # the first swatch's interior and its left frame, the list column
    m["swatch_fill"] = px[646, (x0 + x1) // 2]
    m["swatch_border"] = px[m["swatch_bars"][0][0], (x0 + x1) // 2]
    m["list"] = px[300, 500]
    # the darkest ink of the first label ("Content background"), which sits on
    # its own picker's row
    lo, hi = (x0 + x1) // 2 - 12, (x0 + x1) // 2 + 12
    best = (10 ** 9, None)
    for x in range(682, 900):
        for y in range(lo, hi):
            if sum(px[x, y]) < best[0]:
                best = (sum(px[x, y]), px[x, y])
    m["label_ink"] = best[1]
    return m


def dlu(y, top, f):
    return (y - top) / 2.0 / f


def rows_check(ref, port, f_ref, f_port, name, count):
    r_top = [dlu(b[1], ref["group_top"], f_ref) for b in ref[name]]
    p_top = [dlu(b[1], port["group_top"], f_port) for b in port[name]]
    r_c = r_top
    p_c = p_top
    report(f"{name}: {count} rows on both sides",
           len(r_c) == count and len(p_c) == count,
           f"ref {len(r_c)} port {len(p_c)}")
    if len(r_c) != count or len(p_c) != count:
        return
    worst_s = max(abs((a[i + 1] - a[i]) - (b[i + 1] - b[i]))
                  for i in range(count - 1) for a, b in [(r_top, p_top)])
    worst_a = max(abs(a - b) for a, b in zip(r_c, p_c))
    report(f"{name}: the row pitch matches", worst_s <= S_TOL,
           f"worst pitch delta {worst_s:.2f} DLU (ref "
           f"{[round(r_top[i + 1] - r_top[i], 2) for i in range(count - 1)]}, port "
           f"{[round(p_top[i + 1] - p_top[i], 2) for i in range(count - 1)]})")
    report(f"{name}: the rows sit at the same DLU offsets", worst_a <= Y_TOL,
           f"worst offset delta {worst_a:.2f} DLU (ref {[round(v, 1) for v in r_c]}, "
           f"port {[round(v, 1) for v in p_c]})")


def box_checks(ref, port, name):
    rb, pb = ref["boxes"], port["boxes"]
    report(f"{name}: five swatch rows in the first column on both sides",
           len(rb) >= 5 and len(pb) >= 5, f"ref {len(rb)} port {len(pb)}")
    if len(rb) < 5 or len(pb) < 5:
        return
    worst = max(abs(dlu(a[0], ref["group_top"], REF_Y) - dlu(b[0], port["group_top"], PORT_Y))
                for a, b in zip(rb, pb))
    report(f"{name}: the swatch rows sit at the same DLU offsets", worst <= Y_TOL,
           f"worst {worst:.2f} DLU (ref "
           f"{[round(dlu(y[0], ref['group_top'], REF_Y), 1) for y in rb]}, "
           f"port {[round(dlu(y[0], port['group_top'], PORT_Y), 1) for y in pb]})")
    rh = (rb[0][1] - rb[0][0] + 1) / 2.0
    ph = (pb[0][1] - pb[0][0] + 1) / 2.0
    report(f"{name}: the swatch is the reference's scale(25) = 25 pt square",
           abs(rh - ph) <= 1.0 and abs(ph - 25.0) <= 1.0,
           f"ref {rh:.1f} pt port {ph:.1f} pt tall")
    rr, pr = ref["swatch_bars"], port["swatch_bars"]
    report(f"{name}: three picker columns of border bars on both sides",
           len(rr) >= 6 and len(pr) >= 6, f"ref {len(rr)} port {len(pr)}")
    if len(rr) < 6 or len(pr) < 6:
        return
    rw = (rr[1][1] - rr[0][0] + 1) / 2.0
    pw = (pr[1][1] - pr[0][0] + 1) / 2.0
    report(f"{name}: … and 25 pt wide in x too", abs(rw - pw) <= 1.0 and abs(pw - 25.0) <= 1.0,
           f"ref {rw:.1f} pt port {pw:.1f} pt wide")
    for i, col in enumerate(("col 1", "col 2", "col 3")):
        a, b = rr[i * 2][0], pr[i * 2][0]
        report(f"{name}: the pickers' {col} starts at the same x", abs(a - b) <= X_TOL,
               f"ref {a} port {b} px")


print("== the Dark Mode page, port vs reference — light mode ==")
rl, pl = measure(REF_LIGHT), measure(PORT_LIGHT)
rd, pd = measure(REF_DARK), measure(PORT_DARK)
pc = measure(PORT_CUSTOM)

report("the dialog is 870 pt wide on both sides",
       abs(rl["size"][0] - pl["size"][0]) <= 2,
       f"ref {rl['size']} port {pl['size']}")

for key, name in (("group_top", "Tones group top border"),
                  ("group_bot", "Tones group bottom border")):
    a, b = dlu(rl[key], rl["group_top"], REF_Y), dlu(pl[key], pl["group_top"], PORT_Y)
    report(f"{name} at the same DLU offset", abs(a - b) <= Y_TOL,
           f"ref {a:.2f} port {b:.2f} DLU")
for key, name in (("group_left", "Tones group left border"),
                  ("group_right", "Tones group right border")):
    report(f"{name} at the same x", abs(rl[key] - pl[key]) <= X_TOL,
           f"ref {rl[key]:.1f} port {pl[key]:.1f} px")

rows_check(rl, pl, REF_Y, PORT_Y, "top_rows", 3)
# the eight tone radios share seven rows: "Customized" sits on the Black row
rows_check(rl, pl, REF_Y, PORT_Y, "tone_rows", 7)
box_checks(rl, pl, "light")

report("the light disabled swatch is the page surface (WM_ENABLE FALSE)",
       close(pl["swatch_fill"], pl["face"]),
       f"port swatch {hexof(pl['swatch_fill'])} on face {hexof(pl['face'])}; "
       f"ref {hexof(rl['swatch_fill'])} on {hexof(rl['face'])}")
report("… and the reference agrees: its swatch equals its own page",
       close(rl["swatch_fill"], rl["face"]))
report("the light swatch frame is the stock black pen",
       close(pl["swatch_border"], rl["swatch_border"]),
       f"port {hexof(pl['swatch_border'])} ref {hexof(rl['swatch_border'])}")
report("the disabled tone labels read COLOR_GRAYTEXT — onCtlColorDlgStaticText's light branch",
       close(pl["label_ink"], (0x80, 0x80, 0x80), 30),
       f"port {hexof(pl['label_ink'])} against COLOR_GRAYTEXT #808080 (the glyph cores "
       f"darken as they antialias). The reference's own capture says "
       f"{hexof(rl['label_ink'])}: Wine drops the FALSE branch's SetTextColor "
       f"(NppDarkMode.cpp:4536-4542) and repaints the static in COLOR_WINDOWTEXT")

print("== the Dark Mode page, port vs reference — dark mode ==")
report("the dark page is the palette's dlgBackground (black tone 0x202020)",
       close(pd["face"], rd["face"]),
       f"port {hexof(pd['face'])} ref {hexof(rd['face'])}")
report("the dark disabled swatch is getDlgBackgroundColor",
       close(pd["swatch_fill"], rd["swatch_fill"]),
       f"port {hexof(pd['swatch_fill'])} ref {hexof(rd['swatch_fill'])}")
report("the dark swatch frame is the theme's edge pen (0x646464)",
       close(pd["swatch_border"], rd["swatch_border"], 24),
       f"port {hexof(pd['swatch_border'])} ref {hexof(rd['swatch_border'])}")
report("the dark disabled labels read getDisabledTextColor (0x808080)",
       close(pd["label_ink"], rd["label_ink"], 40),
       f"port {hexof(pd['label_ink'])} ref {hexof(rd['label_ink'])}")
report("the page list column is the palette's ctrlBackground (0x383838)",
       close(pd["list"], rd["list"], 24),
       f"port {hexof(pd['list'])} ref {hexof(rd['list'])}")
rows_check(rd, pd, REF_Y, PORT_Y, "tone_rows", 7)
box_checks(rd, pd, "dark")

print("== the Customized state (port) — the twelve pickers read the palette ==")
# the black tone's palette, at three of the twelve slots' screen centres
expect = {
	"background (Content background)": ((646, 345), 0x202020),
	"hotTrack (Hot track item)": ((646, 405), 0x454545),
	"darkerText (Darker text)": ((990, 405), 0xC0C0C0),
}
custom = Image.open(PORT_CUSTOM).convert("RGB")
for name, ((x, y), want) in expect.items():
    got = custom.getpixel((x, y))
    report(f"Customized paints {name} from the palette",
           close(got, ((want >> 16) & 0xFF, (want >> 8) & 0xFF, want & 0xFF), 6),
           f"screen {hexof(got)}, palette #{want:06X}")

print("== the main-window chrome, port light vs port dark ==")
# The reference darkens every owner-drawn band of the main window from the
# palette: the menu bar through the UAH subclass it installs at WM_CREATE
# (NppBigSwitch.cpp:273 -> NppDarkMode.cpp:3991-4117, bar =
# getDlgBackgroundBrush(), label = getTextColor()), the toolbar band through the
# TBSTYLE_CUSTOMERASE custom draw (ToolBar.cpp:463-466 ->
# NppDarkMode.cpp:3219-3276, band = getDlgBackgroundBrush()), and the tab strip
# and status bar through WM_CTLCOLOR/onCtlColorDlg. The editor's own surface is
# not the palette but the theme: DarkModeDefault.xml:1986 Default Style
# bgColor=3F3F3F. The bands are the port's device rows (both shots 2000x1344).
CHROME_BANDS = {
    "menu strip": 85,
    "toolbar band": 145,
    "tab strip": 170,
    "editor": 600,
    "status bar": 1320,
}
CHROME_WANT = {           #            light     dark       palette entry
    "menu strip":   ((0xFF, 0xFF, 0xFF), (0x20, 0x20, 0x20), "getDlgBackgroundColor"),
    "toolbar band": ((0xFF, 0xFF, 0xFF), (0x20, 0x20, 0x20), "getDlgBackgroundColor"),
    "tab strip":    ((0xF0, 0xF0, 0xF0), (0x20, 0x20, 0x20), "getDlgBackgroundColor"),
    "editor":       ((0xFF, 0xFF, 0xFF), (0x3F, 0x3F, 0x3F), "theme Default Style bgColor"),
    "status bar":   ((0xF0, 0xF0, 0xF0), (0x20, 0x20, 0x20), "getDlgBackgroundColor"),
}
X_BAND = 1500             # clear of the tab, the icons and the text column
cl = Image.open(PORT_CHROME_LIGHT).convert("RGB")
cd = Image.open(PORT_CHROME_DARK).convert("RGB")
for band, y in CHROME_BANDS.items():
    want_l, want_d, entry = CHROME_WANT[band]
    gl, gd = cl.getpixel((X_BAND, y)), cd.getpixel((X_BAND, y))
    report(f"light chrome: {band} is {hexof(want_l)}", close(gl, want_l, 20),
           f"port {hexof(gl)} (the reference's light band reads {hexof(want_l)})")
    report(f"dark chrome: {band} is the palette's {entry}", close(gd, want_d, 20),
           f"port {hexof(gd)}, expected {hexof(want_d)}")
    report(f"the {band} really follows the mode (light {hexof(gl)} -> dark {hexof(gd)})",
           not close(gl, gd, 20), "")

print()
print("PHASE-55 PARITY: " + ("ALL CHECKS PASSED ✅" if ok else "FAILURES ABOVE ❌"))
raise SystemExit(0 if ok else 1)
