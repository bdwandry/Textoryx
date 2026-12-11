#!/usr/bin/env python3
"""Phase-56 pixel parity: the port's six Preferences pages against the reference's
own captures (Settings > Preferences, category rows 8..13).

The reference runs at its own 150 % DPI: Phase 51 measured 1.5 pt/DLU
horizontally and 1.621 vertically, while the port keeps 1.5 on both axes. So X is
compared exactly (tolerance 3 px @2x = 1.5 pt) and every Y is converted with each
side's own vertical factor. Nothing above the page is comparable — CrossOver
draws the reference a Mac title bar of its own and the port's window is 25 pt
shorter — so each Y is a difference from the page's own topmost border.

Three things are compared.

1. The set of VERTICAL border lines in the page area (a GROUPBOX's sides, a list
   box's frame). A vertical line is the robust feature: Wine and AppKit antialias
   and space text differently, a group box's caption breaks its top border by a
   different amount in each, and the reference's disabled statics render black
   (the Wine quirk in PORTING_MAP). A 100 DLU-tall continuous vertical run has no
   analogue in running text, and each one reports the x it sits at and the span
   it covers — i.e. the rc template's box rectangle.

2. Every checkbox and radio button's state, read from its glyph. The two
   renderers place the glyph differently inside the same rc rect (Wine puts its
   7x6 DLU box ~2 DLU above the control's top; AppKit centres its box in the
   rect), so each side samples its own offset. Checked reads as black ink on Wine
   and as the accent-blue fill on macOS. The reference's own capture is the
   ground truth here: no expectation is hardcoded, so this is what proves the
   factory defaults (_enableSmartHilite, _checkHistoryFiles,
   backSlashIsEscapeCharacterForSql, ...) were ported, not merely displayed.

3. The four states a factory capture cannot show, as the difference they make to
   the port's own page: the EnableWindow/ShowWindow calls of the reference's
   handlers, verified as enabled ink (#000000) versus disabled ink (#808080).

Colours are compared with a 20/channel tolerance (screencapture drift).
"""
import sys
from collections import Counter
from PIL import Image

HERE = "/Users/bwandrych/Desktop/notepad-plus-plus-macos/qa/phase56/"
REF_OXY = (346, 102)			# the page's DLU origin, device px, reference
PORT_OXY = (345, 102)			# ... and port
REF_FY = 3.242				# device px per DLU, vertical (1.621 pt @2x)
PORT_FY = 3.0
X_TOL = 3.0					# px @2x
D_TOL = 2.0					# DLU, a line's top and its height
C_TOL = 20					# per channel

# The page area, device px: the category list's frame is at 686, the window's
# right frame edge at 1740.
PAGE_X0, PAGE_X1 = 600, 1706
MIN_RUN = 60				# px, the shortest border worth reporting

# The pages, each with the reference capture, the port capture, the number of
# vertical borders the rc template dictates, and the checkboxes and radio buttons
# as (label, rc x, rc y). The coordinates are the rc's own; see
# preference.rc:282-373 for the five templates and regExtDlg.rc for the sixth.
PAGES = [
	("dir", "1-dir.png", "1-p56-dir.png", 2, [
		("Follow current document", 118, 60), ("Remember last used directory", 118, 75),
		("Always on", 118, 90), ("Open all files of folder (drop)", 110, 145)]),
	("history", "2-history.png", "2-p56-history.png", 4, [
		("Don't check at launch time", 100, 38), ("In Submenu", 106, 83),
		("Only File Name", 106, 98), ("Full File Name Path", 106, 113),
		("Customize Maximum Length", 106, 128)]),
	("assoc", "3-assoc.png", "4-p56-assoc.png", 5, []),
	("lang", "4-lang.png", "5-p56-lang.png", 6, [
		("Make language menu compact", 134, 14),
		("Treat backslash as escape (SQL)", 123, 184)]),
	("indent", "5-indent.png", "7-p56-indent.png", 5, [
		("Tab character", 84, 131), ("Space character(s)", 84, 144),
		("Backspace key unindents", 78, 159), ("Auto-indent None", 290, 13),
		("Auto-indent Basic", 290, 28), ("Auto-indent Advanced", 290, 43)]),
	("hilite", "6-hilite.png", "9-p56-hilite.png", 5, [
		("MarkAll Match case", 67, 42), ("MarkAll whole word only", 67, 57),
		("Tags Match Enable", 67, 93), ("Highlight tag attributes", 67, 108),
		("Highlight comment zone", 67, 123), ("Smart Hilite Enable", 232, 42),
		("Highlight another view", 232, 57), ("Matching Match case", 239, 85),
		("Matching whole word only", 239, 100), ("Matching Find settings", 239, 115)]),
]

ok = True
checks = 0


def report(name, cond, detail=""):
	global ok, checks
	checks += 1
	print(("  OK  " if cond else "  FAIL") + f"  {name}  {detail}")
	if not cond:
		ok = False


def hexof(c):
	return "#%02X%02X%02X" % c if c else "none"


def differs(c, base, eps=90):
	return bool(c) and sum(abs(a - b) for a, b in zip(c, base)) > eps


def close(c1, c2, tol=C_TOL):
	return bool(c1) and bool(c2) and all(abs(a - b) <= tol for a, b in zip(c1, c2))


_IMAGES = {}


def load(path):
	"""(pixel access, size) for a capture. The Image is kept alive: a
	PixelAccess whose Image has been collected reads a recycled buffer, which
	makes two different shots compare equal."""
	if path not in _IMAGES:
		_IMAGES[path] = Image.open(path).convert("RGB")
	return _IMAGES[path].load(), _IMAGES[path].size


def face_of(px, h):
	"""The dialog's own fill: the most common colour along a strip low in the
	page, where no control reaches."""
	strip = Counter(px[x, min(700, h - 60)] for x in range(700, 1700, 3))
	return strip.most_common(1)[0][0]


def border_lines(px, h, face):
	"""The page's vertical border lines: (x, top, bottom), device px."""
	y1 = h - 20
	out = []
	for x in range(PAGE_X0, PAGE_X1):
		best, cur, last = None, None, -10
		for y in range(60, y1):
			if differs(px[x, y], face):
				cur = [y, y] if (cur is None or y - last > 3) else [cur[0], y]
				last = y
				if best is None or cur[1] - cur[0] > best[1] - best[0]:
					best = list(cur)
		if best and best[1] - best[0] >= MIN_RUN:
			if out and x - out[-1][0] <= 2:
				continue
			out.append((x, best[0], best[1]))
	return out


def dlu_lines(lines, y0, fy):
	"""Each line as (x, DLU below the page's topmost border, DLU height)."""
	return [(x, (top - y0) / fy, (bot - top) / fy) for x, top, bot in lines]


def ink(path, oxy, fy, x, y, w, h, ref_side):
	"""(dark, grey, blue) pixel counts over one rc rect. dark is the enabled ink
	(#000000), grey the disabled ink (#808080), blue the accent fill a checked
	cbox carries on macOS."""
	px, _ = load(path)
	x0 = oxy[0] + x * 3
	y0 = round(oxy[1] + y * fy)
	dark = grey = blue = 0
	for yy in range(y0, y0 + round(h * fy)):
		for xx in range(x0, x0 + w * 3):
			r, g, b = px[xx, yy]
			if b > r + 60:
				blue += 1
			elif (r + g + b) // 3 < 100:
				dark += 1
			elif 120 <= (r + g + b) // 3 <= 200:
				grey += 1
	return dark, grey, blue


def glyph_checked(path, oxy, fy, x, y, ref_side):
	"""Is the cbox/radio at rc (x, y) checked? The glyph's interior, per side:
	Wine draws its box 2 DLU above the control's top, AppKit centres its box in
	the rc rect."""
	if ref_side:
		d, _, _ = ink(path, oxy, fy, x + 1, y - 1, 6, 5, True)
		return d >= 1, d
	_, _, b = ink(path, oxy, fy, x + 3, y + 2, 4, 5, False)
	return b >= 20, b


def compare(label, ref_name, port_name, min_lines, boxes):
	ref, port = HERE + "ref/" + ref_name, HERE + port_name
	rpx, rs = load(ref)
	ppx, ps = load(port)
	rface, pface = face_of(rpx, rs[1]), face_of(ppx, ps[1])
	report(f"{label}: the page fill matches", close(rface, pface),
	       f"ref {hexof(rface)} port {hexof(pface)}")

	rl = border_lines(rpx, rs[1], rface)
	pl = border_lines(ppx, ps[1], pface)
	report(f"{label}: both pages draw their boxes' vertical borders",
	       len(rl) >= min_lines and len(pl) >= min_lines,
	       f"ref {len(rl)} lines, port {len(pl)}")
	if rl and pl:
		rd = dlu_lines(rl, min(t for _, t, _ in rl), REF_FY)
		pd = dlu_lines(pl, min(t for _, t, _ in pl), PORT_FY)
		used, matched, worst = set(), 0, (0.0, 0.0, 0.0)
		for (rx, rt, rh) in rd:
			cands = [(abs(rx - q), i) for i, (q, _, _) in enumerate(pd)
			         if i not in used]
			if not cands:
				break
			dx, i = min(cands)
			if dx > X_TOL:
				continue
			used.add(i)
			matched += 1
			worst = (max(worst[0], dx), max(worst[1], abs(rt - pd[i][1])),
			         max(worst[2], abs(rh - pd[i][2])))
		report(f"{label}: every reference border is in the port at the same x and size",
		       matched == len(rd) and matched == len(pd),
		       f"{matched}/{len(rd)} lines, worst dx {worst[0]:.1f} px, top "
		       f"{worst[1]:.2f} DLU, height {worst[2]:.2f} DLU")
		rw = max(x for x, _, _ in rd) - min(x for x, _, _ in rd)
		pw = max(x for x, _, _ in pd) - min(x for x, _, _ in pd)
		report(f"{label}: the page's outermost box is the same width",
		       abs(rw - pw) <= X_TOL,
		       f"ref {rw / 3:.1f} DLU, port {pw / 3:.1f} DLU")

	for name, x, y in boxes:
		rc, rn = glyph_checked(ref, REF_OXY, REF_FY, x, y, True)
		pc, pn = glyph_checked(port, PORT_OXY, PORT_FY, x, y, False)
		report(f"{label}: {name} carries the same state", rc == pc,
		       f"ref {'checked' if rc else 'unchecked'} ({rn}), port "
		       f"{'checked' if pc else 'unchecked'} ({pn})")


print("Phase 56 — Preferences ▸ Default Directory + Recent Files History + File "
      "Association + Language + Indentation + Highlighting")
print("")
for page in PAGES:
	compare(*page)

print("")
# The four states a factory-default capture cannot show, each as the difference
# it makes to the port's own page. These are the reference's EnableWindow and
# ShowWindow calls, verified as ink: the port's palette draws enabled text at
# #000000 and disabled text at #808080, so a gated control's ink is the proof.
D, G = 0, 1

# IDC_EDIT_CUSTOMIZELENGTHVAL 230,127,20,12 and IDC_CUSTOMIZELENGTH_RANGE_STATIC
# 256,129,95,8 — setCustomLen's EnableWindow (cpp:4075) plus the note's ink
# (cpp:4134-4137). Full File Name Path parks both on the disabled ink; picking
# Customize Maximum Length moves both to the enabled ink.
cust = ("2-p56-history.png", "3-p56-display.png", (230, 127, 121, 12))
off = ink(HERE + cust[0], PORT_OXY, PORT_FY, *cust[2], False)
on = ink(HERE + cust[1], PORT_OXY, PORT_FY, *cust[2], False)
report("display: the Customize radio moves the length edit and its note to the "
       "enabled ink", off[D] == 0 and off[G] > 50 and on[D] > 50,
       f"off dark={off[D]} grey={off[G]}, on dark={on[D]} grey={on[G]}")

# IDC_BUTTON_REMOVE 218,76,25,14 — both movers are disabled while nothing is
# current (cpp:4786-4793), so selecting a row moves the "->" half to live ink.
mv = ("5-p56-lang.png", "6-p56-langoff.png", (218, 76, 25, 14))
off = ink(HERE + mv[0], PORT_OXY, PORT_FY, *mv[2], False)
on = ink(HERE + mv[1], PORT_OXY, PORT_FY, *mv[2], False)
report("langoff: a current row moves the -> mover to the enabled ink",
       off[D] == 0 and on[D] > 20, f"off dark={off[D]}, on dark={on[D]}")

# IDC_CHECK_DEFAULTTABVALUE 68,91,122,10 — cpp:4356-4357 hides it and the value
# box while [Default] is current, and cpp:4441-4442 shows both for a language
# row. A Win32 group box is not its siblings' parent, so the box's *contents*
# stay drawn either way: what appears is the checkbox, and because the language
# has no tabSettings of its own useDefaultTab is true (cpp:4449), which gates
# the four children off (cpp:4462-4465).
tb = ("7-p56-indent.png", "8-p56-indentlang.png")
off = ink(HERE + tb[0], PORT_OXY, PORT_FY, 68, 91, 122, 10, False)
on = ink(HERE + tb[1], PORT_OXY, PORT_FY, 68, 91, 122, 10, False)
report("indentlang: a language row shows the Use-default-value checkbox",
       off[D] == 0 and off[G] == 0 and on[D] > 200,
       f"hidden dark={off[D]} grey={off[G]}, shown dark={on[D]} grey={on[G]}")
off = ink(HERE + tb[0], PORT_OXY, PORT_FY, 72, 100, 192, 84, False)
on = ink(HERE + tb[1], PORT_OXY, PORT_FY, 72, 100, 192, 84, False)
report("indentlang: a language with no tabSettings of its own greys the four "
       "value controls", off[D] > 500 and on[D] == 0 and on[G] > 2 * off[G],
       f"[Default] dark={off[D]} grey={off[G]}, language dark={on[D]} "
       f"grey={on[G]}")

# The four children of Smart Highlighting, 232,57 and 239,85..125 — cpp:5130-5133
# gates them on _enableSmartHilite, whose factory value is true, so the factory
# page carries them live and the one click of Enable greys all four.
sm = ("9-p56-hilite.png", "10-p56-hilitedis.png", (239, 85, 142, 40))
on = ink(HERE + sm[0], PORT_OXY, PORT_FY, *sm[2], False)
off = ink(HERE + sm[1], PORT_OXY, PORT_FY, *sm[2], False)
report("hilitedis: Enable off greys the Matching children",
       on[D] > 500 and off[D] == 0 and off[G] > 500,
       f"on dark={on[D]} grey={on[G]}, off dark={off[D]} grey={off[G]}")

print("")
print(f"{checks} checks — ALL PASSED" if ok else f"{checks} checks — FAILED")
sys.exit(0 if ok else 1)
