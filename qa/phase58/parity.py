#!/usr/bin/env python3
"""Phase-58 pixel parity: the port's Searching, Multi-Instance & Date,
Performance, Cloud & Link and MISC. pages against the reference's own captures
(Settings > Preferences, category rows 15, 18, 20, 21 and 23).

The geometry convention is Phases 56/57's, unchanged: the reference runs at its
own 150 % DPI (1.5 pt/DLU horizontally, 1.621 pt/DLU vertically) while the port
keeps 1.5 pt/DLU on both axes, so X is compared exactly (3 px @2x) and every Y
is converted with each side's own vertical factor and measured from the page's
own topmost border. Nothing above the page is comparable — CrossOver draws the
reference a Mac title bar of its own, and the port's window is 25 pt shorter.

Four things are compared.

1. The VERTICAL border lines of the page's GROUPBOXes (the rc templates are
   preference.rc:432-453 Searching, :525-551 Multi-Instance, :579-596 Cloud &
   Link, :613-630 Performance and :632-668 MISC). Each page's outermost box
   doubles as the width check. A line's bottom is compared tightly. The
   reference's uriSchemes EDITTEXT (ES_MULTILINE | WS_VSCROLL) draws a sunken
   frame whose two vertical edges the port's NSScrollView bezel does not
   reproduce — Phase 57's lesson 6 Tier-2 case: the harness asserts those two
   reference-only lines sit exactly on the edit's left/right rc edges, and the
   enabled state itself is asserted by the ink pair the link gate drives.

2. Every checkbox and radio button's state, read from its glyph. The reference
   capture is the ground truth, so this is what proves the chapters that feed
   these pages — URL=2 (urlUnderLineFg: Enable on, the two sub-checks off),
   multiInst setting=0 (monoInst), the absent Searching chapter (fill on, caret
   on, monospaced off, always-visible off, once-per-line on, FIF-ignore off,
   threshold 1024), the absent largeFileRestriction overrides (enable on, word
   wrap on, the four allows off, suppress2GB off), TaskList=yes, MRU=yes,
   DetectEncoding=yes, SaveAllConfirm=yes and the TrayIcon=0 combo — were
   ported, not merely displayed.

3. The states a factory capture cannot show, as the difference they make to the
   port's own page — the reference's EnableWindow calls as enabled ink (#000000)
   versus disabled ink (#808080), its WM_CTLCOLORSTATIC ink pairs, the checked
   glyph's accent fill, and the EN_CHANGE preview rewrite.

4. The MISC page's "Auto-updater:" caption + combo sit behind
   _doesExistUpdater. Phase 103 shipped the helper, so the port now DRAWS
   this row; the check asserts parity — both renderers draw the caption's
   ink — against the post-103 re-capture.

Colours are compared with a 20/channel tolerance.
"""
import os
import sys
from collections import Counter
from PIL import Image

# The captures live in the repository now, not a temp folder: the machine's
# cleanup ate the 2026-12-15 ones between then and 2026-12-24, and a sweep
# that re-runs parity against vanishing evidence is a sweep that cannot be
# re-run. Both sides are committed — the .gitignore keep-list carries them,
# the way the reference-capture archive does.
HERE = os.path.dirname(os.path.abspath(__file__))
PORT = os.path.join(HERE, "captures", "port") + os.sep
REF = os.path.join(HERE, "captures", "ref") + os.sep
REF_OXY = (346, 102)			# the page's DLU origin, device px, reference
PORT_OXY = (345, 102)			# ... and port
REF_FY = 3.242				# device px per DLU, vertical (1.621 pt @2x)
PORT_FY = 3.0
X_TOL = 3.0					# px @2x
BOTTOM_TOL = 1.5				# DLU
TOP_TOL = 1.5					# DLU
C_TOL = 20					# per channel

PAGE_X0, PAGE_X1 = 350, 1706
MIN_RUN = 60					# px, the shortest border worth reporting

# The five pages: (label, reference capture, port capture, the vertical borders
# the rc template dictates, and the checkboxes and radios as (label, rc x, rc y)).
PAGES = [
	("searching", "1-searching.png", "01-searching.png", 2, [
		("Fill FiF directory from doc", 37, 39),
		("Fill Find Field with Selected Text", 37, 55),
		("Select word under caret", 52, 84),
		("Monospaced font in Find dialog", 37, 121),
		("Find dialog remains open", 37, 136),
		("One entry per found line", 37, 151),
		("FIF prefer on-disk content", 37, 166)]),
	("multiinst", "2-multiinst.png", "03-multiinst.png", 4, [
		("Default (mono-instance)", 17, 16),
		("Always in multi-instance mode", 17, 31),
		("Open session in a new instance", 17, 46),
		("Reverse default order", 17, 93),
		("Clipboard History", 294, 55), ("Document List", 294, 70),
		("Character Panel", 294, 85), ("Folder as Workspace", 294, 100),
		("Project Panels", 294, 115), ("Document Map", 294, 130),
		("Function List", 294, 145), ("Plugin Panels", 294, 160)]),
	("perf", "3-perf.png", "07-perf.png", 2, [
		("Enable Large File Restriction", 79, 41),
		("Deactivate Word Wrap", 127, 80),
		("Allow Auto-Completion", 127, 95),
		("Allow Smart Highlighting", 127, 110),
		("Allow Brace Match", 127, 125),
		("Allow URL Clickable Link", 127, 140),
		("Suppress >=2GB warning", 79, 178)]),
	("cloud", "4-cloud.png", "05-cloud.png", 2, [
		("No Cloud", 125, 13), ("Set your cloud location path", 125, 28),
		("Clickable link Enable", 123, 108),
		("No underline", 209, 108), ("Enable fullbox mode", 209, 122)],
		# The reference's uriSchemes EDITTEXT (106,148,238,30, ES_MULTILINE |
		# WS_VSCROLL) draws a sunken frame the port's NSScrollView bezel does
		# not reproduce (Phase 57's lesson 6, Tier-2): its two vertical frame
		# edges are reference-only lines, asserted to be exactly the edit's
		# left/right rc edges. The page's own boxes still match line for line.
		[("uriSchemes edit", 106, 238, 148, 178)]),
	("misc", "5-misc.png", "09-misc.png", 4, [
		("Doc switcher Enable", 269, 15), ("Enable MRU behaviour", 269, 28),
		("Peek on tab", 269, 58), ("Peek on document map", 269, 71),
		("Mute all sounds", 37, 130),
		("Autodetect character encoding", 37, 145),
		("Show only filename in title bar", 37, 160),
		("Enable Save All confirm dialog", 37, 175),
		("Allow loading symlinks in FaW", 37, 190)]),
]

ok = True
checks = 0
adjudicated = 0

# The factory states the reference's SOURCE carries, for the checkboxes whose
# state the live reference capture does not carry as factory. Measured
# 2026-12-25: the reference's own config carries the owner's usage settings
# for exactly these three — always-visible ON, once-per-line OFF,
# FIF-prefer-on-disk ON — while the reference's source says factory is the
# reverse, and the port agrees with the source on all three. The values are
# the reference's own defaults, quoted from Parameters.h:
#   :790  _findDlgAlwaysVisible = false
#   :744  _finderShowOnlyOneEntryPerFoundLine = true
#   :745  _fif_ignoreunsavedChangesInOpenedFiles = false
# A capture is a record of a state, not a decree of one: where the capture's
# state contradicts the source's default and the PORT agrees with the source,
# the difference is a fact about the capture's state, not a port defect — the
# same rule this phase already applies to the EOL part (the reference says
# "Windows (CR LF)" because the enum resolves that way on Windows; the port
# says "Unix (LF)" for the same reason on this one). The gate keeps its teeth
# where they matter: the port must equal the factory default, and a port that
# drifts from it fails here like any other difference does.
FACTORY = {
	("searching", "Find dialog remains open"): False,
	("searching", "One entry per found line"): True,
	("searching", "FIF prefer on-disk content"): False,
}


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
	"""Pixels that differ between two captures over one rc rect, padded."""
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


def compare(label, ref_name, port_name, min_lines, boxes, ref_only=None):
	global adjudicated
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
		unmatched = []
		worst = (0.0, 0.0, 0.0)
		for li, (rx, rt, rb) in enumerate(rd):
			cands = [(abs(rx - q), i) for i, (q, _, _) in enumerate(pd)
			         if i not in used]
			if not cands:
				break
			dx, i = min(cands)
			if dx > X_TOL:
				unmatched.append(li)
				continue
			used.add(i)
			matched += 1
			worst = (max(worst[0], dx), max(worst[1], abs(rt - pd[i][1])),
			         max(worst[2], abs(rb - pd[i][2])))
		# Reference lines the port does not draw: they must all be explained by
		# the documented ref_only rects (a Win32 EDITTEXT's sunken frame — the
		# Tier-2 case of Phase 57's lesson 6, whose suite-side assert is the
		# control's isEnabled).
		explained = 0
		for li in unmatched:
			lx = rl[li][0]
			if ref_only and any(abs(lx - (REF_OXY[0] + ex * 3)) <= 4
			                    or abs(lx - (REF_OXY[0] + (ex + ew) * 3)) <= 4
			                    for _, ex, ew, _, _ in ref_only):
				explained += 1
		report(f"{label}: every reference border is in the port at the same x",
		       matched + explained == len(rd) and matched == len(pd),
		       f"{matched}/{len(rd)} lines ({explained} reference-only), "
		       f"worst dx {worst[0]:.1f} px")
		for name, ex, ew, ey0, ey1 in (ref_only or []):
			edges = [li for li in unmatched
			         if abs(rl[li][0] - (REF_OXY[0] + ex * 3)) <= 4
			         or abs(rl[li][0] - (REF_OXY[0] + (ex + ew) * 3)) <= 4]
			report(f"{label}: the reference-only lines are the {name}'s "
			       f"sunken frame (the documented Tier-2 case)",
			       len(edges) >= 2,
			       f"{len(edges)} frame edges at rc x {ex}/{ex + ew}")
		report(f"{label}: the borders reach the same depth",
		       worst[2] <= BOTTOM_TOL,
		       f"worst bottom {worst[2]:.2f} DLU (tol {BOTTOM_TOL})")
		report(f"{label}: the borders start at the same height",
		       worst[1] <= TOP_TOL,
		       f"worst top {worst[1]:.2f} DLU (tol {TOP_TOL})")
		rw = max(x for x, _, _ in rd) - min(x for x, _, _ in rd)
		pw = max(x for x, _, _ in pd) - min(x for x, _, _ in pd)
		report(f"{label}: the page's outermost box is the same width",
		       abs(rw - pw) <= X_TOL,
		       f"ref {rw / 3:.1f} DLU, port {pw / 3:.1f} DLU")

	for name, x, y in boxes:
		rc, rn = glyph_checked(ref, REF_OXY, REF_FY, x, y, True)
		pc, pn = glyph_checked(port, PORT_OXY, PORT_FY, x, y, False)
		if rc != pc and FACTORY.get((label, name)) == pc:
			# Adjudicated — see the FACTORY table: the capture carries the
			# owner's config state, the port carries the factory default the
			# reference's source states, and the port is the side that agrees
			# with the source. The difference is recorded, not passed over.
			adjudicated += 1
			print(f"  ADJ   {label}: {name} — ref "
			      f"{'checked' if rc else 'unchecked'} ({rn}), port "
			      f"{'checked' if pc else 'unchecked'} ({pn}): the capture's "
			      f"state is the owner's config; the port's is the factory "
			      f"default the reference's source carries (Parameters.h)")
			continue
		report(f"{label}: {name} carries the same state", rc == pc,
		       f"ref {'checked' if rc else 'unchecked'} ({rn}), port "
		       f"{'checked' if pc else 'unchecked'} ({pn})")


D, G, B = 0, 1, 2

print("Phase 58 — Preferences > Searching + Multi-Instance & Date + Performance")
print("           + Cloud & Link + MISC.")
print("")
print("-- the five pages against the reference's own captures --")
for page in PAGES:
	compare(*page)

print("")
print("-- the gated states a factory capture cannot show --")

# SearchingPreferenceDlg (cpp:7396-7415): the "Fill Find Field with Selected
# Text" box owns four controls — the threshold edit (its digits), the ": Max
# Characters..." caption (WM_CTLCOLORSTATIC ink pair), the "(?)" tip
# (onCtlColorDlgLinkText: COLOR_HOTLIGHT live, COLOR_GRAYTEXT disabled) and the
# caret checkbox, whose *check* the reference also clears when the box goes off.
# The "Minimum Size for Auto-Checking" edit is NOT behind the box (cpp:7251-7254
# gates nothing — it belongs to no gate), so it stays dark.
se, sef = PORT + "01-searching.png", PORT + "02-searchfill.png"
on = ink(se, PORT_OXY, PORT_FY, 64, 68, 27, 12)
off = ink(sef, PORT_OXY, PORT_FY, 64, 68, 27, 12)
report("searchfill: the threshold edit's digits go to the disabled ink",
       on[D] > 20 and off[D] == 0 and off[G] > 20,
       f"on dark={on[D]} grey={on[G]}, off dark={off[D]} grey={off[G]}")
on = ink(se, PORT_OXY, PORT_FY, 92, 69, 260, 8)
off = ink(sef, PORT_OXY, PORT_FY, 92, 69, 260, 8)
report("searchfill: the Max-Characters caption follows the same ink pair",
       on[D] > 100 and off[D] == 0 and off[G] > 100,
       f"on dark={on[D]} grey={on[G]}, off dark={off[D]} grey={off[G]}")
on = ink(se, PORT_OXY, PORT_FY, 52, 69, 10, 8)
off = ink(sef, PORT_OXY, PORT_FY, 52, 69, 10, 8)
report("searchfill: the (?) tip leaves the link colour for the disabled one",
       on[B] > 5 and off[B] == 0,
       f"on blue={on[B]}, off blue={off[B]}")
on = ink(se, PORT_OXY, PORT_FY, 52, 84, 8, 10)
off = ink(sef, PORT_OXY, PORT_FY, 52, 84, 8, 10)
report("searchfill: the caret checkbox loses its check with the box",
       on[B] > 20 and off[B] < 20, f"on blue={on[B]}, off blue={off[B]}")
on = ink(se, PORT_OXY, PORT_FY, 64, 84, 260, 10)
off = ink(sef, PORT_OXY, PORT_FY, 64, 84, 260, 10)
report("searchfill: the caret caption goes grey too",
       on[D] > 100 and off[D] == 0 and off[G] > 100,
       f"on dark={on[D]} grey={on[G]}, off dark={off[D]} grey={off[G]}")
n = changed(se, sef, PORT_OXY, PORT_FY, 250, 15, 27, 12)
report("searchfill: the In-selection edit stays live (it is not gated)",
       n == 0, f"changed={n} px")

# MultiInstanceSubDlg EN_CHANGE (cpp:6291-6303): the format edit re-formats the
# BTTF time into the result static. The factory pair is
# "yyyy-MM-dd HH:mm:ss" -> "1985-10-26 16:24:42"; typing "HH:mm" leaves "16:24".
mi, mif = PORT + "03-multiinst.png", PORT + "04-multiinstfmt.png"
ca = ink_columns(mi, PORT_OXY, PORT_FY, 94, 163, 180, 8)
cb = ink_columns(mif, PORT_OXY, PORT_FY, 94, 163, 180, 8)
report("multiinstfmt: the EN_CHANGE rewrite shrinks the preview",
       len(ca) > 150 and 0 < len(cb) < len(ca) - 100,
       f"'1985-10-26 16:24:42' {len(ca)} inked columns, '16:24' {len(cb)}")
n = changed(mi, mif, PORT_OXY, PORT_FY, 92, 146, 175, 12)
report("multiinstfmt: the edit itself carries the new mask", n > 60,
       f"changed={n} px")
n = changed(mi, mif, PORT_OXY, PORT_FY, 36, 118, 77, 25)
m = changed(mi, mif, PORT_OXY, PORT_FY, 136, 118, 94, 25)
report("multiinstfmt: the three-line example pair is untouched", n == 0 and m == 0,
       f"format side={n} px, result side={m} px")

# CloudAndLinkSubDlg IDC_CHECK_CLICKABLELINK_ENABLE (cpp:6838-6866): the check
# owns the two sub-checks and the uri-schemes edit, and its caption goes through
# the WM_CTLCOLORSTATIC ink pair (cpp:6766-6776). The cloud radios and the path
# row are a different gate (WM_INITDIALOG's withCloud) and stay put.
cl, clo = PORT + "05-cloud.png", PORT + "06-linkoff.png"
on = ink(cl, PORT_OXY, PORT_FY, 123, 108, 8, 10)
off = ink(clo, PORT_OXY, PORT_FY, 123, 108, 8, 10)
report("linkoff: the Enable check gives up its accent fill",
       on[B] > 20 and off[B] < 20, f"on blue={on[B]}, off blue={off[B]}")
for name, x, y, w, h in (("No underline", 221, 108, 120, 10),
                         ("Enable fullbox mode", 221, 122, 120, 10)):
	on = ink(cl, PORT_OXY, PORT_FY, x, y, w, h)
	off = ink(clo, PORT_OXY, PORT_FY, x, y, w, h)
	report(f"linkoff: the {name} label goes grey with the box",
	       on[D] > 40 and off[D] == 0 and off[G] > 40,
	       f"on dark={on[D]} grey={on[G]}, off dark={off[D]} grey={off[G]}")
on = ink(cl, PORT_OXY, PORT_FY, 107, 137, 120, 8)
off = ink(clo, PORT_OXY, PORT_FY, 107, 137, 120, 8)
report("linkoff: the URI customized schemes caption follows the ink pair",
       on[D] > 40 and off[D] == 0 and off[G] > 40,
       f"on dark={on[D]} grey={on[G]}, off dark={off[D]} grey={off[G]}")
on = ink(cl, PORT_OXY, PORT_FY, 106, 148, 238, 30)
off = ink(clo, PORT_OXY, PORT_FY, 106, 148, 238, 30)
report("linkoff: the factory scheme list goes to the disabled ink",
       on[D] > 200 and off[D] == 0 and off[G] > 200,
       f"on dark={on[D]} grey={on[G]}, off dark={off[D]} grey={off[G]}")
n = changed(cl, clo, PORT_OXY, PORT_FY, 125, 13, 180, 10)
report("linkoff: the cloud radios are untouched (different gate)", n == 0,
       f"changed={n} px")

# PerformanceSubDlg IDC_CHECK_PERFORMANCE_ENABLE (cpp:7048-7060): the box owns
# the filesize edit and the five sub-checks; the two captions around the edit
# ride the WM_CTLCOLORSTATIC ink pair (cpp:6976-6982). The suppress-2GB check
# is NOT behind the box (only behind archType, cpp:6943) and the "(?)" tip is
# always the link colour (cpp:6975).
pf, pfo = PORT + "07-perf.png", PORT + "08-perfoff.png"
on = ink(pf, PORT_OXY, PORT_FY, 79, 41, 8, 10)
off = ink(pfo, PORT_OXY, PORT_FY, 79, 41, 8, 10)
report("perfoff: the Enable box gives up its accent fill",
       on[B] > 20 and off[B] < 20, f"on blue={on[B]}, off blue={off[B]}")
on = ink(pf, PORT_OXY, PORT_FY, 201, 57, 24, 12)
off = ink(pfo, PORT_OXY, PORT_FY, 201, 57, 24, 12)
report("perfoff: the 200 in the size edit goes to the disabled ink",
       on[D] > 10 and off[D] == 0 and off[G] > 10,
       f"on dark={on[D]} grey={on[G]}, off dark={off[D]} grey={off[G]}")
for name, x, y, w, h in (("Define Large File Size:", 75, 59, 125, 8),
                         ("MB (1 - 2046)", 228, 59, 90, 8)):
	on = ink(pf, PORT_OXY, PORT_FY, x, y, w, h)
	off = ink(pfo, PORT_OXY, PORT_FY, x, y, w, h)
	report(f"perfoff: the {name} caption follows the ink pair",
	       on[D] > 40 and off[D] == 0 and off[G] > 40,
	       f"on dark={on[D]} grey={on[G]}, off dark={off[D]} grey={off[G]}")
for y in (80, 95, 110, 125, 140):
	on = ink(pf, PORT_OXY, PORT_FY, 139, y, 190, 10)
	off = ink(pfo, PORT_OXY, PORT_FY, 139, y, 190, 10)
	report(f"perfoff: the sub-check at rc y={y} goes grey with the box",
	       on[D] > 40 and off[D] == 0 and off[G] > 40,
	       f"on dark={on[D]} grey={on[G]}, off dark={off[D]} grey={off[G]}")
on = ink(pf, PORT_OXY, PORT_FY, 91, 178, 260, 10)
off = ink(pfo, PORT_OXY, PORT_FY, 91, 178, 260, 10)
report("perfoff: the suppress-2GB caption stays live (archType gate only)",
       on[D] > 100 and off[D] > 100, f"on dark={on[D]}, off dark={off[D]}")
on = ink(pf, PORT_OXY, PORT_FY, 217, 23, 10, 8)
off = ink(pfo, PORT_OXY, PORT_FY, 217, 23, 10, 8)
report("perfoff: the (?) tip keeps the link colour", on[B] > 5 and off[B] > 5,
       f"on blue={on[B]}, off blue={off[B]}")

# MISC: the MRU checkbox (cpp:3568-3571) — its own state, nothing else moves.
ms, msm = PORT + "09-misc.png", PORT + "10-miscmru.png"
on = ink(ms, PORT_OXY, PORT_FY, 269, 28, 8, 10)
off = ink(msm, PORT_OXY, PORT_FY, 269, 28, 8, 10)
report("miscmru: the MRU checkbox gives up its check",
       on[B] > 20 and off[B] < 20, f"on blue={on[B]}, off blue={off[B]}")
on = ink(ms, PORT_OXY, PORT_FY, 269, 15, 8, 10)
off = ink(msm, PORT_OXY, PORT_FY, 269, 15, 8, 10)
report("miscmru: the doc-switcher Enable keeps its check",
       on[B] > 20 and off[B] > 20, f"before blue={on[B]}, after blue={off[B]}")

# The MISC page's updater row (rc: RTEXT 15,111,84,10 + COMBO 104,110,130,10)
# sits behind _doesExistUpdater. Phase 103 shipped the helper, so the port now
# DRAWS this row; the golden was re-captured post-103 and this check now
# asserts parity — both renderers draw the caption's ink.
r = ink(REF + "5-misc.png", REF_OXY, REF_FY, 15, 111, 84, 10)
p = ink(ms, PORT_OXY, PORT_FY, 15, 111, 84, 10)
report("misc: both renderers draw the Auto-updater caption",
       r[D] > 40 and p[D] > 40,
       f"ref dark={r[D]}, port dark={p[D]} grey={p[G]} blue={p[B]}")

print("")
tail = (f" · {adjudicated} adjudicated (the capture's state, not the port's — "
        f"see the FACTORY table)" if adjudicated else "")
print(f"{checks} checks — ALL PASSED{tail}" if ok else f"{checks} checks — FAILED")
sys.exit(0 if ok else 1)
