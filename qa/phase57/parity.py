#!/usr/bin/env python3
"""Phase-57 pixel parity: the port's Print, Backup, Auto-Completion and Delimiter
pages against the reference's own captures (Settings > Preferences, category
rows 14, 16, 17 and 19).

The geometry convention is Phase 56's, unchanged: the reference runs at its own
150 % DPI (1.5 pt/DLU horizontally, 1.621 pt/DLU vertically) while the port keeps
1.5 pt/DLU on both axes, so X is compared exactly (3 px @2x) and every Y is
converted with each side's own vertical factor and measured from the page's own
topmost border. Nothing above the page is comparable — CrossOver draws the
reference a Mac title bar of its own, and the port's window is 25 pt shorter.

Four things are compared.

1. The VERTICAL border lines of the page's GROUPBOXes (the rc templates are
   preference.rc:376-430 Print, :455-480 Backup, :482-523 Auto-Completion and
   :557-577 Delimiter). Each page's outermost box doubles as the width check.
   A line's bottom is compared tightly; its top gets 5 DLU of slack on the
   Backup page only, because the reference's "Custom Backup Directory" checkbox
   is an opaque Win32 control sitting on the untitled group box's top-left corner
   (rc: the cbox 85,156,200,10 over the box 89,156,269,37) and its BTNFACE
   background erases that corner of the frame, while the port's NSButton is
   transparent and leaves the frame intact. The line's bottom and x are
   untouched by that, and they match.

2. Every checkbox and radio button's state, read from its glyph. The reference
   capture is the ground truth, so this is what proves the Print chapter
   (lineNumber=yes, printOption=3), the Backup chapter (action=0, useCustumDir=
   no, isSnapshotMode=yes, RememberLastSession=yes, KeepSessionAbsentFileEntries
   =no), the auto-completion factory flags (autoc_both, brief no, funcParams
   yes, ignoreNumbers yes, useEnter/useTab yes, all six auto-insert pairs off)
   and the wordCharList/delimiterSelection chapters were ported, not merely
   displayed.

3. The states a factory capture cannot show, as the difference they make to the
   port's own page — the reference's EnableWindow calls as enabled ink (#000000)
   versus disabled ink (#808080), and its WM_CTLCOLORSTATIC ink pairs. Three
   gated states are pixel-invisible on macOS and are asserted by the self-test
   suite instead, because AppKit draws the control identically either way: an
   empty bezelled edit's frame (the Backup directory edit and the Delimiter
   word-character edit) and the disabled msctls_trackbar32 (see
   docs/PLATFORM_MAPPING.md).

4. The two pieces of the reference's own drawing that are not a control state at
   all: the Print page's live preview pair (IDC_WHICHPART_STATIC +
   IDC_EDIT_VIEWPANEL, EN_SETFOCUS + EN_CHANGE) and the Delimiter page's
   setCtrlsPos repositioning of the Close edit + caption.

Colours are compared with a 20/channel tolerance.
"""
import sys
from collections import Counter
from PIL import Image

PORT = "/private/var/folders/65/xyhbx3_n6nd_hs7j3p9nfwv80000gn/T/opencode/p57/qa/phase57/"
REF = "/private/var/folders/65/xyhbx3_n6nd_hs7j3p9nfwv80000gn/T/opencode/p57/ref/"
REF_OXY = (346, 102)			# the page's DLU origin, device px, reference
PORT_OXY = (345, 102)			# ... and port
REF_FY = 3.242				# device px per DLU, vertical (1.621 pt @2x)
PORT_FY = 3.0
X_TOL = 3.0					# px @2x
BOTTOM_TOL = 1.5				# DLU
TOP_TOL = 1.5					# DLU, per page (see the docstring)
C_TOL = 20					# per channel

PAGE_X0, PAGE_X1 = 350, 1706
MIN_RUN = 60					# px, the shortest border worth reporting

# The four pages: (label, reference capture, port capture, the vertical borders
# the rc template dictates, the top tolerance, and the checkboxes and radios as
# (label, rc x, rc y)).
PAGES = [
	("print", "1-p57-print.png", "1-p57-print.png", 6, TOP_TOL, [
		("Print line number", 11, 170), ("Print formfeed as page break", 11, 185),
		("WYSIWYG", 12, 16), ("Invert", 12, 31), ("Black on white", 12, 46),
		("No background color", 12, 61), ("Header Bold", 338, 69),
		("Header Italic", 388, 69), ("Footer Bold", 338, 129),
		("Footer Italic", 388, 129)]),
	("backup", "2-p57-backup.png", "3-p57-backup.png", 4, 5.0, [
		("Remember current session", 85, 14),
		("Enable session snapshot", 85, 29),
		("Remember inaccessible files", 85, 83), ("None", 85, 115),
		("Simple backup", 85, 128), ("Verbose backup", 85, 141),
		("Custom Backup Directory", 85, 156)]),
	("autoc", "3-p57-autoc.png", "5-p57-autoc.png", 4, TOP_TOL, [
		("Enable auto-completion", 87, 16), ("Function completion", 99, 31),
		("Word completion", 99, 46), ("Function and word completion", 99, 61),
		("Make list brief", 87, 76), ("Function parameters hint", 87, 93),
		("TAB", 272, 57), ("ENTER", 272, 72), ("Ignore numbers", 266, 93),
		(" (", 98, 140), (" [", 98, 160), (" {", 98, 180),
		(' "', 142, 140), (" '", 142, 160), ("html/xml close tag", 142, 180)]),
	("delim", "4-p57-delim.png", "7-p57-delim.png", 2, TOP_TOL, [
		("Use default word characters", 100, 18),
		("Add your character as part of word", 100, 32),
		("Allow on several lines", 118, 166)]),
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
	PixelAccess whose Image has been collected reads a recycled buffer."""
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
	"""Each line as (x, DLU tops below the page's topmost border, bottom)."""
	return [(x, (top - y0) / fy, (bot - y0) / fy) for x, top, bot in lines]


def rect(path, oxy, fy, x, y, w, h, pad=0):
	"""One rc rect, in device px."""
	return (oxy[0] + x * 3 - pad, round(oxy[1] + y * fy) - pad,
	        oxy[0] + (x + w) * 3 + pad, round(oxy[1] + (y + h) * fy) + pad)


def ink(path, oxy, fy, x, y, w, h):
	"""(dark, grey, blue) pixel counts over one rc rect. dark is the enabled ink
	(#000000), grey the disabled ink (#808080), blue the accent fill a checked
	cbox or radio carries on macOS."""
	px, _ = load(path)
	x0, y0, x1, y1 = rect(path, oxy, fy, x, y, w, h)
	dark = grey = blue = 0
	for yy in range(y0, y1):
		for xx in range(x0, x1):
			r, g, b = px[xx, yy]
			if b > r + 40 and b > 120:
				blue += 1
			elif (r + g + b) // 3 < 110:
				dark += 1
			elif 120 <= (r + g + b) // 3 <= 200:
				grey += 1
	return dark, grey, blue


def changed(a, b, oxy, fy, x, y, w, h, pad=8):
	"""Pixels that differ between two captures over one rc rect, padded: the
	way to see a control whose enabled and disabled drawings are not two ink
	colours — a bezelled edit's frame, a group box's title, a moved control."""
	pa, _ = load(a)
	pb, _ = load(b)
	x0, y0, x1, y1 = rect(a, oxy, fy, x, y, w, h, pad)
	return sum(1 for yy in range(y0, y1) for xx in range(x0, x1)
	           if sum(abs(u - v) for u, v in zip(pa[xx, yy], pb[xx, yy])) > 60)


def ink_columns(path, oxy, fy, x, y, w, h, thr=120):
	"""The device columns inside one rc rect that carry ink."""
	px, _ = load(path)
	x0, y0, x1, y1 = rect(path, oxy, fy, x, y, w, h)
	out = []
	for xx in range(x0, x1):
		if any(sum(abs(u - 245) for u in px[xx, yy][:3]) > thr
		       for yy in range(y0, y1)):
			out.append(xx)
	return out


def glyph_checked(path, oxy, fy, x, y, ref_side):
	"""Is the cbox/radio at rc (x, y) checked? Wine draws its 13-px box 2 DLU
	above the control's top and inks it black; AppKit draws its 14-pt box flush
	with the control's left edge and fills it with the accent colour. The sample
	window is the one both boxes cover."""
	if ref_side:
		d, _, _ = ink(path, oxy, fy, x + 1, y - 1, 6, 5)
		return d >= 1, d
	_, _, b = ink(path, oxy, fy, x + 3, y + 2, 4, 5)
	return b >= 20, b


def compare(label, ref_name, port_name, min_lines, top_tol, boxes):
	ref, port = REF + ref_name, PORT + port_name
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
		used, matched = set(), 0
		worst = (0.0, 0.0, 0.0)
		for (rx, rt, rb) in rd:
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
			         max(worst[2], abs(rb - pd[i][2])))
		report(f"{label}: every reference border is in the port at the same x",
		       matched == len(rd) and matched == len(pd),
		       f"{matched}/{len(rd)} lines, worst dx {worst[0]:.1f} px")
		report(f"{label}: the borders reach the same depth",
		       worst[2] <= BOTTOM_TOL,
		       f"worst bottom {worst[2]:.2f} DLU (tol {BOTTOM_TOL})")
		report(f"{label}: the borders start at the same height",
		       worst[1] <= top_tol,
		       f"worst top {worst[1]:.2f} DLU (tol {top_tol})")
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


D, G, B = 0, 1, 2

print("Phase 57 — Preferences > Print + Backup + Auto-Completion + Delimiter")
print("")
print("-- the four pages against the reference's own captures --")
for page in PAGES:
	compare(*page)

print("")
print("-- the gated states a factory capture cannot show --")

# updateBackupSessionGUI (cpp:5825-5836): EnableWindow on the timing edit and the
# path edit, plus redrawDlgItem x3 — the three captions' ink pair
# (WM_CTLCOLORSTATIC, cpp:5660-5668). The factory flags are snapshot on and
# remember on, so clicking the snapshot box off is what takes the ink away.
bk, bkoff = PORT + "3-p57-backup.png", PORT + "4-p57-backupoff.png"
on = ink(bk, PORT_OXY, PORT_FY, 82, 46, 190, 8)
off = ink(bkoff, PORT_OXY, PORT_FY, 82, 46, 190, 8)
report("backupoff: the snapshot box off moves the timing caption to the "
       "disabled ink", on[D] > 100 and off[D] == 0 and off[G] > 100,
       f"on dark={on[D]} grey={on[G]}, off dark={off[D]} grey={off[G]}")
for name, x, y, w, h in (("seconds", 302, 46, 66, 8), ("Backup path:", 85, 64, 61, 8)):
	on = ink(bk, PORT_OXY, PORT_FY, x, y, w, h)
	off = ink(bkoff, PORT_OXY, PORT_FY, x, y, w, h)
	report(f"backupoff: the {name} caption follows the same ink pair",
	       on[D] > 40 and off[D] == 0 and off[G] > 40,
	       f"on dark={on[D]} grey={on[G]}, off dark={off[D]} grey={off[G]}")
on = ink(bk, PORT_OXY, PORT_FY, 276, 44, 21, 12)
off = ink(bkoff, PORT_OXY, PORT_FY, 276, 44, 21, 12)
report("backupoff: the timing edit's digits go with it",
       on[D] > 20 and off[D] == 0, f"on dark={on[D]}, off dark={off[D]}")

# updateBackupOnSaveGUI (cpp:5838-5861). None is the only radio that gates, and
# it gates two levels: leaving it wakes IDC_BACKUPDIR_CHECK alone
# (isEnableGlobableCheck), while the directory edit, the "..." button and the
# "Directory:" caption (WM_CTLCOLORSTATIC, cpp:5670-5674) sit behind the
# checkbox too (isEnableLocalCheck).
bs = PORT + "10-p57-backupsimple.png"
g = ink(bk, PORT_OXY, PORT_FY, 93, 156, 100, 10)
s = ink(bs, PORT_OXY, PORT_FY, 93, 156, 100, 10)
report("backupsimple: leaving None wakes the Custom Backup Directory checkbox",
       g[D] == 0 and g[G] > 300 and s[D] > 300,
       f"None dark={g[D]} grey={g[G]}, Simple dark={s[D]} grey={s[G]}")
d = ink(bs, PORT_OXY, PORT_FY, 95, 173, 40, 8)
report("backupsimple: the directory edit and caption stay behind the checkbox",
       d[D] == 0 and d[G] > 100, f"dark={d[D]} grey={d[G]}")
bd = PORT + "12-p57-backupdir.png"
g = ink(bk, PORT_OXY, PORT_FY, 95, 173, 40, 8)
d = ink(bd, PORT_OXY, PORT_FY, 95, 173, 40, 8)
report("backupdir: checking the box wakes the Directory: caption",
       g[D] == 0 and d[D] > 100, f"None dark={g[D]} grey={g[G]}, dark={d[D]}")
g = ink(bk, PORT_OXY, PORT_FY, 333, 170, 16, 14)
d = ink(bd, PORT_OXY, PORT_FY, 333, 170, 16, 14)
report("backupdir: the ... button goes from the disabled ink to the live one",
       g[D] == 0 and g[G] > 5 and d[D] > 5, f"None dark={g[D]} grey={g[G]}, "
       f"dark={d[D]} grey={d[G]}")
g = ink(bk, PORT_OXY, PORT_FY, 85, 156, 8, 10)
d = ink(bd, PORT_OXY, PORT_FY, 85, 156, 8, 10)
report("backupdir: the checkbox itself reads checked",
       g[B] < 20 and d[B] > 100, f"None blue={g[B]}, now blue={d[B]}")
# The edit's own frame is pixel-identical enabled and disabled on macOS, so the
# suite asserts _backupDirEdit.isEnabled (see -[AppDelegate _runPhase57SelfTests:]).
report("backupdir: the directory edit's frame is unchanged (the documented "
       "Tier-2 case)",
       changed(bk, bd, PORT_OXY, PORT_FY, 141, 171, 185, 12) == 0,
       f"changed={changed(bk, bd, PORT_OXY, PORT_FY, 141, 171, 185, 12)} px")

# setAutoCompletionControlsEnabled (cpp:6099-6107) + the WM_CTLCOLORSTATIC ink
# pair (cpp:6000-6010): the enable box owns nine controls and five captions.
ac, acoff = PORT + "5-p57-autoc.png", PORT + "6-p57-aucoff.png"
for name, x, y, w, h in (("From", 243, 16, 47, 8), ("1", 294, 16, 8, 8),
                         ("th character", 308, 16, 57, 8),
                         ("slider min", 271, 30, 8, 8),
                         ("slider max", 349, 30, 8, 8)):
	on = ink(ac, PORT_OXY, PORT_FY, x, y, w, h)
	off = ink(acoff, PORT_OXY, PORT_FY, x, y, w, h)
	report(f"aucoff: the enable box off moves the {name} caption to the "
	       f"disabled ink", on[D] > 20 and off[D] == 0 and off[G] > 20,
	       f"on dark={on[D]} grey={on[G]}, off dark={off[D]} grey={off[G]}")
for name, x, y, w, h in (("Function completion radio", 99, 31, 145, 10),
                         ("Make list brief", 87, 76, 160, 10),
                         ("Ignore numbers", 266, 93, 96, 10),
                         ("TAB", 272, 57, 75, 10)):
	on = ink(ac, PORT_OXY, PORT_FY, x + 12, y, w - 12, h)
	off = ink(acoff, PORT_OXY, PORT_FY, x + 12, y, w - 12, h)
	report(f"aucoff: the {name} label goes grey with the box",
	       on[D] > 40 and off[D] == 0 and off[G] > 40,
	       f"on dark={on[D]} grey={on[G]}, off dark={off[D]} grey={off[G]}")
# The trackbar's own EnableWindow is the documented Tier-2 no-op: AppKit draws a
# disabled linear NSSlider with the same pixels, so the two captions that carry
# its range are the visible half (asserted above), and the suite asserts
# _fromLenSlider.isEnabled.
report("aucoff: the slider itself is pixel-unchanged (the documented Tier-2 "
       "case)",
       changed(ac, acoff, PORT_OXY, PORT_FY, 281, 29, 66, 13) <= 20,
       f"changed={changed(ac, acoff, PORT_OXY, PORT_FY, 281, 29, 66, 13)} px")

# setAutoCompletionControlsEnabled also greys the "Insert Selection" box's title
# (EnableWindow on IDD_AUTOC_USEKEY_GRP_STATIC, cpp:6104).
on = changed(ac, acoff, PORT_OXY, PORT_FY, 266, 44, 96, 12)
report("aucoff: the Insert Selection box's title moves with it", on > 100,
       f"changed={on} px")

# The five Auto-Insert labels (cpp:6180-6215): a checked pair appends the closing
# half, so the label gains a glyph. The cbox's own 14-pt box ends at rc x + 10.3,
# so the label band starts at x + 11.
ap = PORT + "11-p57-autocpair.png"
ca = ink_columns(ac, PORT_OXY, PORT_FY, 109, 138, 31, 14)
cb = ink_columns(ap, PORT_OXY, PORT_FY, 109, 138, 31, 14)
report("autocpair: checking the ( pair draws its closing half into the label",
       len(cb) > len(ca) and max(cb) > max(ca),
       f"' (' {len(ca)} inked columns ending at {max(ca) if ca else 0}, "
       f"' (  )' {len(cb)} ending at {max(cb) if cb else 0}")
g = ink(ac, PORT_OXY, PORT_FY, 98, 140, 8, 10)
d = ink(ap, PORT_OXY, PORT_FY, 98, 140, 8, 10)
report("autocpair: the box itself reads checked", g[B] < 20 and d[B] > 100,
       f"before blue={g[B]}, after blue={d[B]}")

# The Print page's live preview pair: EN_SETFOCUS (cpp:5434-5462) names the part
# ("Header" + " " + "Middle part", purgeMenuItemString'd) and mirrors the edit's
# text; EN_CHANGE (cpp:5391-5395) keeps the mirror, and the "&Add" button's
# SetDlgItemText lands there (cpp:5587). The default caption is the rc's own
# "Here display your variable settings", 120 DLU of centred ink.
pr, pra = PORT + "1-p57-print.png", PORT + "2-p57-printadd.png"
ca = ink_columns(pr, PORT_OXY, PORT_FY, 158, 151, 280, 10)
cb = ink_columns(pra, PORT_OXY, PORT_FY, 158, 151, 280, 10)
report("printadd: focusing the header's Middle part renames the caption",
       len(ca) > 200 and len(cb) < len(ca) - 100,
       f"'Here display your variable settings' {len(ca)} inked columns, "
       f"'Header Middle part' {len(cb)}")
before = ink(pr, PORT_OXY, PORT_FY, 158, 161, 280, 12)
after = ink(pra, PORT_OXY, PORT_FY, 158, 161, 280, 12)
report("printadd: the read-only panel mirrors the spliced macro",
       before[D] == 0 and after[D] > 300,
       f"before dark={before[D]}, after dark={after[D]}")
mid = ink(pra, PORT_OXY, PORT_FY, 255, 49, 86, 12)
report("printadd: the Add button spliced into the focused edit",
       mid[D] > 30, f"dark={mid[D]}")

# setCtrlsPos (cpp:6516-6527): the Close edit + caption sit at the single-line
# caption's right (237,126,14,12 + 252,128,47,8), and "Allow on several lines"
# moves both down to the double-length caption's row (132,148,126,8), i.e. the
# edit's right edge lands at 132 + 126 + _gapEditHor.
dl, dlm = PORT + "7-p57-delim.png", PORT + "9-p57-delimmulti.png"
a = ink(dl, PORT_OXY, PORT_FY, 252, 128, 47, 8)
b = ink(dlm, PORT_OXY, PORT_FY, 252, 128, 47, 8)
report("delimmulti: the Close caption leaves its rc row", a[D] > 100 and b[D] == 0,
       f"single-line dark={a[D]}, several-lines dark={b[D]}")
n = changed(dl, dlm, PORT_OXY, PORT_FY, 237, 126, 14, 12)
report("delimmulti: the Close edit leaves its rc row too", n > 60,
       f"changed={n} px")
a = ink(dl, PORT_OXY, PORT_FY, 258, 144, 20, 14)
b = ink(dlm, PORT_OXY, PORT_FY, 258, 144, 20, 14)
report("delimmulti: the Close edit lands on the double-length caption's row",
       a[D] == 0 and b[D] > 10, f"before dark={a[D]}, after dark={b[D]}")
a = ink(dl, PORT_OXY, PORT_FY, 276, 146, 60, 10)
b = ink(dlm, PORT_OXY, PORT_FY, 276, 146, 60, 10)
report("delimmulti: the Close caption follows it, right of the edit",
       a[D] == 0 and b[D] > 100, f"before dark={a[D]}, after dark={b[D]}")
# ... and setCtrlsPos only ShowWindow/HideWindow's IDD_STATIC_BLABLA2NDLINE
# (cpp:6521): the single-line caption IDD_STATIC_BLABLA (172,128,56,8) stays on
# screen in both states, while the double-length one (132,148,126,8) appears with
# the check. The port's calcCtrlsPos + setCtrlsPos do exactly that.
a = ink(dl, PORT_OXY, PORT_FY, 172, 128, 56, 8)
b = ink(dlm, PORT_OXY, PORT_FY, 172, 128, 56, 8)
report("delimmulti: the single-line 'bla bla' caption stays on screen",
       a[D] > 200 and b[D] > 200, f"single dark={a[D]}, several dark={b[D]}")
a = ink(dl, PORT_OXY, PORT_FY, 132, 148, 126, 8)
b = ink(dlm, PORT_OXY, PORT_FY, 132, 148, 126, 8)
report("delimmulti: the double-length caption is hidden until the check",
       a[D] == 0 and b[D] > 200, f"single dark={a[D]}, several dark={b[D]}")

# detectSpace + getWarningText (cpp:6399-6497) + the two radios (cpp:6683-6701):
# only the custom list can warn, the warning static is 111,70,210,8, and the
# radio pair swaps.
dc = PORT + "8-p57-delimcustom.png"
a = ink(dl, PORT_OXY, PORT_FY, 111, 69, 210, 10)
b = ink(dc, PORT_OXY, PORT_FY, 111, 69, 210, 10)
report("delimcustom: a space and a TAB in the custom list write the warning",
       a[D] == 0 and a[G] == 0 and b[D] > 300,
       f"default dark={a[D]} grey={a[G]}, custom dark={b[D]}")
a = ink(dl, PORT_OXY, PORT_FY, 100, 18, 8, 10)
b = ink(dc, PORT_OXY, PORT_FY, 100, 18, 8, 10)
report("delimcustom: the default radio gives up its mark",
       a[B] > 100 and b[B] < 20, f"default blue={a[B]}, custom-state blue={b[B]}")
a = ink(dl, PORT_OXY, PORT_FY, 100, 32, 8, 10)
b = ink(dc, PORT_OXY, PORT_FY, 100, 32, 8, 10)
report("delimcustom: the custom radio takes it", a[B] < 20 and b[B] > 100,
       f"default-state blue={a[B]}, custom blue={b[B]}")
# The word-character edit's frame is the same documented Tier-2 case as the
# Backup directory edit; the suite asserts isEnabled.
report("delimcustom: the word-character edit's frame is unchanged (the "
       "documented Tier-2 case)",
       changed(dl, dc, PORT_OXY, PORT_FY, 111, 54, 180, 12) == 0,
       f"changed={changed(dl, dc, PORT_OXY, PORT_FY, 111, 54, 180, 12)} px")

print("")
print(f"{checks} checks — ALL PASSED" if ok else f"{checks} checks — FAILED")
sys.exit(0 if ok else 1)
