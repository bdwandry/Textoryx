#!/usr/bin/env python3
"""checkpx.py — read the caption and the tab strip back out of a screenshot (Phase 84).

Why this file exists: the ledger claimed for two phases that the docked container's
owner-drawn caption "never reaches the screen", and nothing in the repository could
disagree with it. The suite's 3,800-odd assertions test behaviour, not pixels, and the
screenshot harnesses so far measure windows and dialogs, not a docked panel's chrome. A
claim about what draws is answerable only by a screenshot — and a screenshot is answerable
only if you know WHERE the program believes it painted. Measuring a caption whose position
the harness guessed proves nothing about the program.

So the port reports the rects it draws (NppDockingManager's NPP_QA_PHASE84 seam: the
caption, the tab strip and every tab, in window points, y-down from the top of the whole
window — the space `screencapture -l<id>` writes). This script then asks only the
questions that reported geometry makes precise:

    fill        the caption's modal colour is the brush the reference picks for that
                theme and state — COLOR_ACTIVECAPTION / COLOR_BTNFACE light,
                getCtrlBackgroundBrush / getBackgroundBrush dark (DockingCont.cpp:496-508)
    grid        the four grid lines exist when the container is INACTIVE and do not exist
                when it is active (:513-533 — the polyline is in the else-branch, and it
                runs on the SHRUNK rect, so it lands on rows 0 and h-2 and columns 0 and
                w-2, never on the caption's last column or row)
    text        something is drawn in the text zone, whose width is w-19 (the close
                button's 16pt reserve + the 2pt inset + the 1pt shrink, :538-541)
    close box   ink in the close box — the 12x12 CloseUp bitmap at (w-15, 3) in the light
                theme (:595-596) versus the "✕" glyph centred in the 15pt box at (w-15, 0)
                in the dark one (:565-575, DT_VCENTER|DT_CENTER). The two are tellable
                apart: the bitmap is a 12pt square pinned 3pt below the top, the glyph is
                centred in the full height and width of its box.
    tabs        the reported tab rects all share one whole-point width inside the
                reference's own clamp (TCM_SETMINTABWIDTH 22 … TabCtrl_SetItemSize 44,
                :1084-1087), tile the strip with no gaps, are 22pt tall at the strip's
                bottom, and each carries the 16pt icon every tab draws (:992-1010)
    inside      no tab paints outside the container — the check the 44pt cap exists for
    separators  dark only: a getEdgePen column at the tab boundary spanning the moved
                item rect (:715-729, the Polyline over rcItem after right -= 1)

Pairs add the claims that need two states of the same container:

    light ↔ dark        the tab content starts 3pt lower in the dark capture — the strip's
                        OffsetRect(0, scale(CAPTION_GAP * 2)) = +4 (:714) minus
                        drawTabItem's dark OffsetRect(0, -1) = net +3
    dark ↔ dark active  the active caption is a step LIGHTER than the inactive one
                        (getCtrlBackgroundBrush over getBackgroundBrush, :497-502)
    light ↔ light active and the active one is blue where the inactive one is neutral
                        (COLOR_ACTIVECAPTION over COLOR_BTNFACE, :503-510)

Colours are never compared to a literal: a display colour space sits between the program
and the png, so every test is a sign, a contrast or a difference, with thresholds far
larger than that excursion.

Usage:
    checkpx.py <png> <log> <mode> [--pair <png> <log> <mode>]...

<mode> is light | active | dark | darkactive. Exit 0 with one line per check.
"""

import os
import re
import sys
from collections import Counter

try:
    from PIL import Image
except ImportError:
    print("FAIL needs Pillow (the dependency qa/phase75 and qa/phase82 already require)")
    sys.exit(2)


# ---------------------------------------------------------------------------
# the port's own report
# ---------------------------------------------------------------------------

def parse_report(path):
    """The NPP_QA_PHASE84 lines: the rects the port painted and the checks it ran."""
    txt = open(path, encoding="utf-8", errors="replace").read()
    rep = {"containers": [], "geometry": None, "interaction": None}

    m = re.search(r"p84: window (\d+) titlebar (\d+) content \{\{(\d+), (\d+)\}, \{(\d+), (\d+)\}\}", txt)
    if not m:
        raise ValueError("no 'p84: window …' line — the QA seam never ran (is NPP_QA_PHASE84 set?)")
    rep["window_h"], rep["titlebar"], rep["content_w"] = int(m.group(1)), int(m.group(2)), int(m.group(5))

    cur = None
    for line in txt.splitlines():
        line = line[line.index("p84:"):] if "p84:" in line else ""
        if (m := re.match(r"p84: cont\[(\d+)\] float=(\d) hidden=(\d) tabs=(\d) strip=(\d) "
                          r"win=(-?\d+),(-?\d+),(\d+),(\d+)", line)):
            cur = {"index": int(m.group(1)), "float": m.group(2) == "1", "hidden": m.group(3) == "1",
                   "tabs": int(m.group(4)), "strip": m.group(5) == "1",
                   "win": rect(m.group(6, 7, 8, 9)), "caption": None, "active": None,
                   "strip_rect": None, "tab_rects": []}
            rep["containers"].append(cur)
        elif cur is not None and (m := re.match(r"p84:   caption (-?\d+),(-?\d+),(\d+),(\d+) active=(\d)", line)):
            cur["caption"], cur["active"] = rect(m.group(1, 2, 3, 4)), m.group(5) == "1"
        elif cur is not None and (m := re.match(r"p84:   strip (-?\d+),(-?\d+),(\d+),(\d+)", line)):
            cur["strip_rect"] = rect(m.group(1, 2, 3, 4))
        elif cur is not None and (m := re.match(r"p84:   tab\[(\d+)\] (-?\d+),(-?\d+),(\d+),(\d+) selected=(\d)", line)):
            cur["tab_rects"].append((rect(m.group(2, 3, 4, 5)), m.group(6) == "1"))

    if (m := re.search(r"p84: container checks (\d+)/(\d+) (\w+)", txt)):
        rep["geometry"] = (int(m.group(1)), int(m.group(2)), m.group(3))
    if (m := re.search(r"p84: interaction checks (\d+)/(\d+) (\w+)", txt)):
        rep["interaction"] = (int(m.group(1)), int(m.group(2)), m.group(3))
    return rep


def rect(groups):
    a = list(groups)
    return (int(a[0]), int(a[1]), int(a[2]), int(a[3]))


def clip(r, inner):
    """The part of rect `r` that lies inside rect `inner` (window points)."""
    x0, y0 = max(r[0], inner[0]), max(r[1], inner[1])
    x1, y1 = min(r[0] + r[2], inner[0] + inner[2]), min(r[1] + r[3], inner[1] + inner[3])
    return (x0, y0, max(0, x1 - x0), max(0, y1 - y0))


# ---------------------------------------------------------------------------
# reading a capture
# ---------------------------------------------------------------------------

def lum(c):
    return 0.299 * c[0] + 0.587 * c[1] + 0.114 * c[2]


def hx(c):
    return "#%02X%02X%02X" % c


class Shot:
    """A window capture, addressed in the same window points the report uses."""

    def __init__(self, path, report):
        self.path = path
        self.im = Image.open(path).convert("RGB")
        self.px = self.im.load()
        s = self.im.width / float(report["content_w"])
        if abs(s - round(s)) > 0.02:
            raise ValueError("%s is %d px wide against a %d pt window — not a whole-number "
                             "device scale, so the reported rects cannot be located in it"
                             % (os.path.basename(path), self.im.width, report["content_w"]))
        self.s = int(round(s))

    def rect(self, r, inside=None):
        """Every pixel in a window-point rect, as (x_pt, y_pt, rgb)."""
        s = self.s
        r = clip(r, inside) if inside else r
        x, y, w, h = r
        for yy in range(y, y + h):
            for xx in range(x, x + w):
                yield xx, yy, self.px[int(round(xx * s)), int(round(yy * s))]

    def colours(self, r, inside=None):
        return Counter(c for _, _, c in self.rect(r, inside))

    def top_colour(self, r, inside=None):
        c = self.colours(r, inside)
        return c.most_common(1)[0][0] if c else (0, 0, 0)

    def ink(self, r, fill, over=60, inside=None, skip_cols=()):
        return [(x, y) for x, y, c in self.rect(r, inside)
                if abs(lum(c) - lum(fill)) > over and x not in skip_cols]

    def ink_rows(self, r, fill, inside=None, skip_cols=()):
        return sorted({y for _, y in self.ink(r, fill, inside=inside, skip_cols=skip_cols)})

    def separator_cols(self, strip, fill, inside=None):
        """The strip's getEdgePen separator columns (:715-729) — chrome, not tab
        content. They are a single point wide and run the whole height of the moved
        item rect (18 of the row's 22 points), while an icon fills 12 and a title 8,
        so "contrasts on at least 16 of the strip's 24 rows" is what separates the
        separators from everything drawn on top of them. The content's own first ink
        row has to be measured with them left out, or the separator's top is reported
        as the icon's."""
        sx, sy, sw, sh = strip
        out = set()
        for xx in range(sx, sx + sw):
            if sum(1 for _, _, c in self.rect((xx, sy, 1, sh), inside)
                   if abs(lum(c) - lum(fill)) > 30) >= 16:
                out.add(xx)
        return out


# ---------------------------------------------------------------------------
# the checks
# ---------------------------------------------------------------------------

class Report:
    def __init__(self):
        self.failed = 0
        self.n = 0

    def check(self, name, ok, detail):
        self.n += 1
        if not ok:
            self.failed += 1
        print("%-4s %-27s %s" % ("ok" if ok else "FAIL", name, detail))


DARK = ("dark", "darkactive")
ACTIVE_SUFFIX = "active"


def is_dark_mode(mode):
    return mode in DARK


def is_active_mode(mode):
    return mode.endswith(ACTIVE_SUFFIX)


def check_caption(rep, shot, mode, r):
    """One container's caption, in one appearance and one active state."""
    c = [k for k in rep["containers"] if k["caption"] and not k["hidden"]][0]
    x, y, w, h = cap = c["caption"]
    dark, active = is_dark_mode(mode), is_active_mode(mode)

    r.check("caption on screen",
            w > 0 and h > 0 and x >= 0 and y >= 0
            and x + w <= shot.im.width / shot.s and y + h <= shot.im.height / shot.s,
            "rect=%s in a %dx%d px capture" % ((x, y, w, h), shot.im.width, shot.im.height))
    r.check("caption is HIGH_CAPTION", h == 18, "%d pt (DockingCont.h:43 HIGH_CAPTION is 18)" % h)
    r.check("caption state matches the mode", c["active"] == active,
            "the port reports active=%d for a '%s' capture" % (int(c["active"]), mode))

    fill = shot.top_colour(cap)
    n_fill = shot.colours(cap)[fill]
    if dark:
        # getBackgroundBrush (inactive) and getCtrlBackgroundBrush (active) are both
        # dark neutrals; WHICH of the two it is belongs to the pair check below,
        # because "a step lighter" is a relation between two captures, not a colour.
        r.check("caption fill is a dark neutral", lum(fill) < 140 and max(fill) - min(fill) <= 12,
                "%s over %d of %d px" % (hx(fill), n_fill, w * h))
    elif active:
        r.check("caption fill is COLOR_ACTIVECAPTION",
                fill[2] > fill[0] + 40 and fill[2] > fill[1] + 40, "%s" % hx(fill))
    else:
        r.check("caption fill is COLOR_BTNFACE", lum(fill) > 190 and max(fill) - min(fill) <= 12,
                "%s" % hx(fill))
    r.check("caption draws (not blank)", n_fill < w * h,
            "%d of %d px are the fill, so something else landed on it" % (n_fill, w * h))

    # the grid, and where it is NOT
    def edgeish(px):
        return abs(lum(px) - lum(fill)) > 40

    rows = {ry: sum(1 for _, _, cc in shot.rect((x, y + ry, w, 1)) if edgeish(cc))
            for ry in (0, 1, h - 2, h - 1)}
    cols = {cx: sum(1 for _, _, cc in shot.rect((x + cx, y, 1, h)) if edgeish(cc))
            for cx in (0, 1, w - 2, w - 1)}
    if not active:
        r.check("grid on row 0", rows[0] >= w - 2, "%d/%d px contrast the fill" % (rows[0], w))
        r.check("grid on row h-2", rows[h - 2] >= w - 2, "%d/%d px" % (rows[h - 2], w))
        r.check("grid on col 0", cols[0] >= h - 1, "%d/%d px" % (cols[0], h))
        r.check("grid on col w-2", cols[w - 2] >= h - 1, "%d/%d px" % (cols[w - 2], h))
        r.check("grid not on the last col/row",
                max(rows[1], rows[h - 1], cols[1], cols[w - 1]) <= 2,
                "row 1=%d row h-1=%d col 1=%d col w-1=%d — the polyline runs on the shrunk "
                "rect, leaving the outermost column and row to the container's own erase"
                % (rows[1], rows[h - 1], cols[1], cols[w - 1]))
    else:
        r.check("no grid when active",
                max(rows[0], rows[h - 2], cols[0], cols[w - 2]) == 0,
                "row 0=%d row h-2=%d col 0=%d col w-2=%d contrast px — :513-517 fills the "
                "whole rcItem and draws no polyline" % (rows[0], rows[h - 2], cols[0], cols[w - 2]))

    # the caption text, in the text zone the reference's three insets define
    zone = (x + 2, y + 1, w - 19, h - 1)
    ink = shot.ink(zone, fill)
    r.check("caption text drawn", len(ink) >= 20,
            "%d ink px in the text zone %s — width w-19 is the close button's 16pt reserve, "
            "the 2pt inset and the 1pt shrink (:538-541)" % (len(ink), zone))

    # the close button: a 12x12 bitmap top-left-anchored, or a glyph centred in 15x18
    box = (x + w - 15, y, 15, h) if dark else (x + w - 15, y + 3, 12, 12)
    # the caption's own grid line sits at column w-2 and in the dark theme's 15pt box;
    # it is chrome, not the button, so the button's ink is measured on the box minus
    # that column.
    cink = [(xx, yy) for xx, yy in shot.ink(box, fill) if xx != x + w - 2]
    r.check("close button drawn", len(cink) >= 8,
            "%d ink px in the %s box %s" % (len(cink), "15pt glyph" if dark else "12x12 bitmap", box))
    if cink:
        cxs = sum(p[0] for p in cink) / float(len(cink))
        cys = sum(p[1] for p in cink) / float(len(cink))
        bx, by, bw, bh = box
        if dark:
            r.check("glyph centred in its box",
                    abs(cxs - (bx + bw / 2.0)) <= 2.0 and abs(cys - (by + bh / 2.0)) <= 2.0,
                    "ink centre %.1f,%.1f vs box centre %.1f,%.1f — :575 is DT_VCENTER|DT_CENTER, "
                    "not the light theme's bitmap pinned at (w-15, 3)"
                    % (cxs, cys, bx + bw / 2.0, by + bh / 2.0))
        else:
            bbox = (min(p[0] for p in cink), min(p[1] for p in cink),
                    max(p[0] for p in cink) - min(p[0] for p in cink) + 1,
                    max(p[1] for p in cink) - min(p[1] for p in cink) + 1)
            r.check("bitmap is the 12pt CloseUp",
                    bbox[2] <= 13 and bbox[3] <= 13 and abs(bbox[1] - by) <= 2,
                    "ink bbox %s in the 12x12 box at y=%d (g_dockingContCloseBtnSize is 12)"
                    % (bbox, by))
    return c


def check_strip(rep, shot, mode, c, r):
    """The tab strip of one container."""
    dark = is_dark_mode(mode)
    if not c["strip"] or not c["strip_rect"]:
        r.check("tab strip reported", False,
                "the container has %d tab(s), so no strip is drawn (DockingCont.cpp:1272 "
                "shows the strip only from the second panel on)" % c["tabs"])
        return None
    sx, sy, sw, sh = c["strip_rect"]
    body = c["win"]           # nothing of the strip may fall outside the container
    r.check("strip is 24pt", sh == 24, "%d pt (16 + 3*2 + 2, DockingCont.cpp:1266)" % sh)

    tabs = c["tab_rects"]
    widths = sorted({t[0][2] for t in tabs})
    r.check("tabs are one fixed width", len(widths) == 1,
            "widths %s — TCS_OWNERDRAWFIXED gives every tab the same width" % widths)
    r.check("tab width is whole points", all(float(t[0][2]).is_integer() for t in tabs),
            "%s — GDI answers TabCtrl_GetItemRect in whole pixels" % widths)
    r.check("tab width within the 22…44 clamp", 22 <= widths[0] <= 44,
            "%d pt (TCM_SETMINTABWIDTH 22 … TabCtrl_SetItemSize 2*(16+3*2) = 44, "
            ":1084-1087)" % widths[0])
    r.check("tabs tile the strip",
            tabs[0][0][0] == sx and all(tabs[i][0][0] == tabs[i - 1][0][0] + tabs[i - 1][0][2]
                                        for i in range(1, len(tabs))),
            "tab x %s from the strip's left edge %d, no gaps" % ([t[0][0] for t in tabs], sx))
    r.check("tab row is the strip's bottom 22pt",
            all(t[0][3] == 22 and t[0][1] + 22 == sy + sh for t in tabs),
            "row y %d..%d in the strip y %d..%d (TCS_BOTTOM puts the row at the bottom, the "
            "2pt display gap above it)" % (tabs[0][0][1], tabs[0][0][1] + 22, sy, sy + sh))
    tiled = sum(t[0][2] for t in tabs)
    r.check("tabs stay inside the container", tiled <= sw,
            "%d pt of tabs in a %d pt strip — past the container's edge the reference would "
            "have reached for the control's scroll arrows" % (tiled, sw))

    strip_fill = shot.top_colour(c["strip_rect"], inside=body)
    seps = shot.separator_cols(c["strip_rect"], strip_fill, inside=body)
    first_ink = None
    for i, (tr, sel) in enumerate(tabs):
        n = len(shot.ink(tr, strip_fill, inside=body))
        r.check("tab %d draws its icon%s" % (i, " (selected)" if sel else ""), n >= 8,
                "%d ink px in %s" % (n, tr))
        rows_ink = shot.ink_rows(tr, strip_fill, inside=body, skip_cols=seps)
        if rows_ink:
            top = rows_ink[0] - tr[1]
            first_ink = top if first_ink is None else min(first_ink, top)
    if first_ink is not None:
        r.check("tab ink starts inside the row", 0 <= first_ink <= 8,
                "first ink row is %d pt below the row's top" % first_ink)

    if dark:
        boundary = tabs[1][0][0] - 1 if len(tabs) > 1 else None
        r.check("dark separator at the tab boundary", boundary in seps,
                "boundary x=%s %s; the strip's separator columns are %s (:722-729 draws the "
                "Polyline at rcItem.right, after rcItem.right -= 1, so the line between two "
                "tabs is one point to the left of the next tab's edge)"
                % (boundary, "carries one" if boundary in seps else "carries none",
                   sorted(seps)))
    return first_ink


def check_pair(r, mode, rep, shot, mode2, rep2, shot2):
    """The claims that need two states of the same container."""
    c1 = [k for k in rep["containers"] if k["caption"] and not k["hidden"]][0]
    c2 = [k for k in rep2["containers"] if k["caption"] and not k["hidden"]][0]
    f1 = shot.top_colour(c1["caption"])
    f2 = shot2.top_colour(c2["caption"])
    pair = {mode, mode2}

    if pair == {"dark", "darkactive"}:
        r.check("active caption is the lighter brush",
                abs(lum(f1) - lum(f2)) > 10 and (lum(f1) > lum(f2)) == (mode == "darkactive"),
                "%s (%s) vs %s (%s) — getCtrlBackgroundBrush over getBackgroundBrush, :497-502"
                % (hx(f1), mode, hx(f2), mode2))
    if pair == {"light", "active"}:
        act, inval = (f1, f2) if mode == "active" else (f2, f1)
        r.check("active caption is the blue brush",
                act[2] > act[0] + 40 and max(inval) - min(inval) <= 12 and lum(inval) > 190,
                "active %s is blue-dominant, inactive %s is the light neutral" % (hx(act), hx(inval)))
    if pair == {"light", "dark"}:
        body1, body2 = c1["win"], c2["win"]
        t1 = shot.top_colour(c1["strip_rect"], inside=body1)
        t2 = shot2.top_colour(c2["strip_rect"], inside=body2)

        def first(shot_, c):
            fill = shot_.top_colour(c["strip_rect"], inside=c["win"])
            seps = shot_.separator_cols(c["strip_rect"], fill, inside=c["win"])
            tops = []
            for tr, sel in c["tab_rects"]:
                rows = shot_.ink_rows(tr, fill, inside=c["win"], skip_cols=seps)
                if rows:
                    tops.append(rows[0] - tr[1])
            return min(tops) if tops else None

        d, l = ((first(shot, c1), first(shot2, c2)) if mode == "dark"
                else (first(shot2, c2), first(shot, c1)))
        # :714 moves the item DOWN by scale(CAPTION_GAP * 2) = 4 and drawTabItem's dark
        # branch lifts the icon and text by 1; the net, for identical content, is +3.
        r.check("dark tab content is shifted down",
                d is not None and l is not None and abs((d - l) - 3) <= 1,
                "first ink row: dark %s pt, light %s pt, delta %s (the reference's +4 strip "
                "OffsetRect minus the item's -1 is +3)" % (d, l, None if None in (d, l) else d - l))


def main(argv):
    if len(argv) < 4:
        print(__doc__)
        return 2
    png, log, mode = argv[1], argv[2], argv[3]
    pairs = []
    if "--pair" in argv:
        i = 0
        while "--pair" in argv[i:]:
            i = argv.index("--pair", i)
            pairs.append((argv[i + 1], argv[i + 2], argv[i + 3]))
            i += 4

    r = Report()
    try:
        rep = parse_report(log)
        shot = Shot(png, rep)
    except (ValueError, OSError) as e:
        print("FAIL cannot judge %s: %s" % (png, e))
        return 2

    print("# %s — %s (%dx%d px, %d px/pt)" % (os.path.basename(png), mode, shot.im.width,
                                              shot.im.height, shot.s))
    if not [k for k in rep["containers"] if k["caption"] and not k["hidden"]]:
        r.check("container reported", False, "no visible container reported a caption")
        return 1
    c = check_caption(rep, shot, mode, r)
    check_strip(rep, shot, mode, c, r)

    for p_png, p_log, p_mode in pairs:
        try:
            p_rep, p_shot = parse_report(p_log), Shot(p_png, parse_report(p_log))
        except (ValueError, OSError) as e:
            r.check("pair %s" % p_mode, False, "cannot read %s: %s" % (p_png, e))
            continue
        check_pair(r, mode, rep, shot, p_mode, p_rep, p_shot)

    print("# %d/%d checks ok" % (r.n - r.failed, r.n))
    return 1 if r.failed else 0


if __name__ == "__main__":
    sys.exit(main(sys.argv))
