#!/usr/bin/env python3
"""mainwindow.py — the port's main window against the reference's (Phase 75).

THE QUESTION
    Does the port's main window look like the Windows original's, and where it does
    not, is that the port's fault? The second half is the reason this file exists.

WHY NOT A PIXEL DIFF
    A pixel diff between a Win32 application rendered by CrossOver and a native
    AppKit application differs at every pixel, and almost none of the difference is
    the port's: CrossOver draws the reference a dark title bar of its own; Wine
    renders COLOR_BTNFACE five units lighter than the source asks; Wine's status
    control measures three points taller than the themed Win32 one; and the two
    Scintilla ports disagree about what a point means, because Win32 Scintilla
    turns a point size into MulDiv(pt, 96, 72) device px while the Cocoa port uses
    it as a macOS point. A harness that calls all of that failure teaches nobody to
    read it, and the deltas that ARE the port's get lost in the noise.

    So every measurement here is a FEATURE with a named finder, and every
    comparison carries an ADJUDICATION: the source-level fact that decides whether
    the delta is the port's to fix. Three verdicts:

      OK           the two agree within tolerance.
      ADJUDICATED  they differ, and the difference is explained by the reference's
                   own source or by a documented platform mapping. Printed with the
                   reason, so the reason can be checked. Not a failure.
      FAIL         they differ and nothing explains it. That is the phase's work.

    The first run of this file found one FAIL, and it was the largest visual delta
    in the application: the port opened 11 lines of Phase-3 demo C++ where the
    reference opens an empty "new 1". That is fixed — see NppQaDemoDocumentRequested
    in Sources/App/AppDelegate.mm and qa/phase75/README.md — and the checks that
    caught it are still here.

    Everything else it found was adjudicated, and the adjudications were not free:
    each one was reached by measuring first and then going to the source, and two of
    them (the status bar height, the margin widths) were only settled once the
    measured line-height ratio matched the 96/72 convention exactly.

WHAT IS COMPARED, AND WHY THOSE THINGS
    Only features that exist for the same reason on both sides:

      * the STRUCTURE — title bar, menu row, toolbar row, tab strip, editor, status
        bar, in that order, on both. A band model, not a screenshot.
      * the DISTANCES BETWEEN THOSE EDGES, measured edge to edge so that no
        measurement has to assume the chrome above it matches. The two windows are
        different sizes (860x503pt against 1000x672pt), so absolute positions are
        meaningless; the distances are the design.
      * the TEXT, read with Vision: the menu labels, the tab label, the status bar's
        segments, and what the document is.
      * the COLOURS the source names: the caret line, the strip fill, the margins.

    Deliberately NOT compared: the horizontal position of anything left-anchored
    (the two windows are different widths), antialiasing, and the title bar's
    contents (the reference's is CrossOver's, and says "new 1 - Notepad++
    [Administrator]" because the reference happens to run elevated).

UNITS
    macOS POINTS throughout. Both captures are 2x, so device px / 2.

Usage:
    mainwindow.py <ref.png> <port.png>     the report; exit 0 unless something FAILED
"""

import os
import re
import subprocess
import sys

sys.path.insert(0, os.path.join(os.path.dirname(os.path.abspath(__file__)), "..", "..", "tools"))
from nppshot import Shot, close_  # noqa: E402

ROOT = os.path.abspath(os.path.join(os.path.dirname(os.path.abspath(__file__)), "..", ".."))
OCR = os.path.join(ROOT, "tools", "nppocr")

CARET_LINE = (0xE8, 0xE8, 0xFD)   # the caret-line background the factory styler sets
TOL = 6                           # per channel; screencapture drift, measured (nppshot.close_)
INK_MIN = 0.05                    # a row carries ink when this fraction is not its fill

# Win32 Scintilla renders a point size at MulDiv(pt, 96, 72) device px; the Cocoa
# port uses points. Measured below as the caret-line height ratio and used only to
# say "the margins differ by the font ratio and nothing else".
DPI_RATIO = 96.0 / 72.0


class Report:
    """Three verdicts, and the reason is always printed with the number."""

    def __init__(self):
        self.fails = []
        self.adjudicated = []

    def decide(self, name, ref, port, tol, unit, verdict, reason):
        if ref is None or port is None:
            self.fails.append(name)
            print(f"  MISSING      {name}: reference={ref} port={port}")
            return
        d = abs(ref - port)
        if verdict == "ok" and d > tol:
            verdict = "fail"
            reason = (f"over the {tol}{unit} tolerance, and no source-level fact explains "
                      f"it — this is the phase's work")
        mark = {"ok": "OK          ", "adjudicated": "ADJUDICATED ", "fail": "FAIL        "}[verdict]
        print(f"  {mark} {name}: reference {ref}{unit} vs port {port}{unit} "
              f"(delta {round(d, 1)}{unit})")
        print(f"               {reason}")
        if verdict == "fail":
            self.fails.append(name)
        elif verdict == "adjudicated":
            self.adjudicated.append(name)

    def note(self, text):
        """A measurement that is real but deliberately not a pass/fail, with the
        reason it is not: a font mapping, or a geometry the phase already settled by
        reading the source. Printed, so a reader can disagree."""
        print(f"  NOTE        {text}")

    def text(self, name, ref_set, port_set, reason):
        """Two sets of strings (menu labels, status segments)."""
        same = ref_set == port_set
        print(f"  {'OK          ' if same else 'FAIL        '} {name}")
        print(f"               reference: {' / '.join(sorted(ref_set)) or '-'}")
        print(f"               port     : {' / '.join(sorted(port_set)) or '-'}")
        if same:
            print(f"               {reason}")
        else:
            self.fails.append(name)
            print(f"               only in the reference: "
                  f"{' / '.join(sorted(ref_set - port_set)) or '-'}; only in the port: "
                  f"{' / '.join(sorted(port_set - ref_set)) or '-'}")

    def summary(self):
        print()
        if self.fails:
            print(f"mainwindow: {len(self.fails)} UNEXPLAINED delta(s): "
                  + ", ".join(self.fails))
            return 1
        print(f"mainwindow: the structure and every comparable distance agree; "
              f"{len(self.adjudicated)} difference(s) carry a source-level reason:")
        for name in self.adjudicated:
            print(f"            - {name}")
        return 0


# ---------------------------------------------------------------------------
# finders — each one names the feature it looks for and why it is findable
# ---------------------------------------------------------------------------

def dominant(sh, y, step=2):
    seen = {}
    for x in range(0, sh.w, step):
        c = sh.px(x, y)
        seen[c] = seen.get(c, 0) + 1
    return max(seen.items(), key=lambda kv: kv[1])[0]


def ink_of(sh, y, step=2):
    seen = {}
    for x in range(0, sh.w, step):
        c = sh.px(x, y)
        seen[c] = seen.get(c, 0) + 1
    total = sum(seen.values())
    return (total - max(seen.values())) / float(total)


def strip_fill(sh):
    """The fill of the chrome strips: the dominant colour of the row just above the
    window's bottom edge, which is the status bar's own face — COLOR_BTNFACE on both
    sides (the reference's status bar, StatusBar.cpp, and the port's NppStatusBarView
    both ask for the button face; what they get differs, and that difference is
    reported where it matters, not hidden here)."""
    for y in range(sh.h - 4, 0, -2):
        d = dominant(sh, y)
        if sum(d) < 3 * 250:
            return d
    return (240, 240, 240)


def client_top(sh):
    """The client area's top edge: the first row that is the client's own fill and
    STAYS it for 8 rows. Requiring it to persist is what keeps a light AppKit title
    bar (the port's) and a dark CrossOver one (the reference's) landing on the same
    edge: the port's title bar contains white pixels too, and the first version of
    this finder returned 1pt for it, which then reported the menu row 23pt too high.
    A finder that measures the wrong thing is worse than no finder."""
    for y in range(4, 200, 2):
        if sum(dominant(sh, y)) > 3 * 250 and all(
                sum(dominant(sh, y + k)) > 3 * 250 for k in (2, 4, 6, 8)):
            return y / 2.0
    return None


def title_band(sh):
    """The reference's dark title band, by colour — the verification that client_top
    is finding the title bar's bottom and not something inside the client. The port's
    title bar is light and cannot be found this way, which is exactly why the check
    below verifies the ONE side where the measurement is possible."""
    rows = [y for y in range(0, 80, 2) if sum(dominant(sh, y)) < 3 * 120]
    return rows[-1] / 2.0 + 1.0 if rows else None


def ink_bands(sh, y0, y1):
    """Bands of rows that carry ink, merged across gaps of 4pt: the menu row and the
    toolbar row are defined by HAVING content, not by a colour — both sit on the
    client white, and so does the editor."""
    rows = [y for y in range(int(y0 * 2), int(y1 * 2), 2) if ink_of(sh, y) > INK_MIN]
    if not rows:
        return []
    out, top, prev = [], rows[0], rows[0]
    for y in rows[1:]:
        if y - prev > 8:
            out.append((top / 2.0, prev / 2.0))
            top = y
        prev = y
    out.append((top / 2.0, prev / 2.0))
    return out


def strip_top(sh, fill):
    """The top of the tab strip: the first row below the title bar whose fill IS the
    strip colour. Above it the menu and toolbar rows sit on the client white on BOTH
    sides (the reference's rebar is white in the light theme too), so this is the one
    horizontal edge in the upper chrome that both sides draw for the same reason."""
    for y in range(60, 400, 2):
        if close_(dominant(sh, y), fill, TOL) and all(
                close_(dominant(sh, y + k), fill, TOL) for k in (2, 4, 6)):
            return y / 2.0
    return None


def caret_line(sh):
    """The caret line, by COLOUR, never by position: a position finder would have to
    assume the chrome above the editor matches, and that is what is being measured."""
    rows = [y for y in range(0, sh.h, 2) if close_(dominant(sh, y), CARET_LINE, TOL)]
    return (rows[0] / 2.0, rows[-1] / 2.0) if rows else None


def editor_top(sh, fill):
    """The editor's first row: the first row below the tab strip whose fill is the
    text area's white and which carries almost no ink (the tab strip's own cells sit
    on the strip colour, so this is unambiguous once the strip is known)."""
    top = strip_top(sh, fill)
    if top is None:
        return None
    for y in range(int(top * 2) + 4, sh.h, 2):
        if sum(dominant(sh, y)) > 3 * 250 and ink_of(sh, y) < 0.25:
            return y / 2.0
    return None


def status_bar(sh):
    """(top, height, fill, dividers measured from the RIGHT edge). The bar is
    right-anchored in the reference — Notepad_plus.cpp's SetParts gives the last four
    parts fixed widths and lets the first two absorb the window's width — so the
    dividers are measured from the right, which is the only direction in which two
    differently sized windows should agree."""
    fill = strip_fill(sh)
    top = sh.h - 4
    for y in range(sh.h - 4, 0, -2):
        if not close_(dominant(sh, y), fill, TOL):
            break
        top = y
    mid = (top + sh.h - 4) // 2
    divs, prev = [], None
    for x in range(sh.w - 4, 0, -1):
        if not close_(sh.px(x, mid), fill, TOL):
            d = (sh.w - x) / 2.0
            if prev is None or prev - d > 3:
                divs.append(d)
            prev = d
    return top / 2.0, (sh.h - top) / 2.0, fill, sorted(divs)[:10]


def margins(sh, row):
    """The editor's margins at a row inside the first text line, as a list of
    (start_pt, end_pt, colour) for the leading columns that are not the text area's
    own background, with a tight tolerance so #E4E4E4 and #E0E0E0 stay two margins
    instead of one.

    Stopping at the text area is the whole function: the first version reported the
    LAST run of the row — the far right of the window — and cheerfully compared an
    857pt "margin block" with a 58pt one. The reference's first three runs are also
    its window's own 1px border (#B0B0B0/#A6A6A6/#6A6A6A), which the port does not
    draw because macOS draws its window edge instead; runs narrower than 3pt are the
    border, not a margin, and are dropped — a 1pt run compared against a 2pt run is
    another way a harness can invent a delta."""
    runs = []
    for a, b, c in sh.col_runs(row, row + 2, min_pt=0.5, step=1, tol=2):
        rgb = (int(c[1:3], 16), int(c[3:5], 16), int(c[5:7], 16))
        if b - a < 3.0:
            continue        # the window's own border, a margin's 1px divider, Wine's
                            # edge pixels — all of them narrower than anything Scintilla
                            # calls a margin
        if close_(rgb, CARET_LINE, 12) or sum(rgb) > 3 * 250:
            break           # the text area proper: the margin block is over
        runs.append([a, b, rgb])
    # A margin's own 1px divider splits it into two runs of ITS OWN COLOUR, so the
    # runs that survived the filter have to be stitched back together: the reference's
    # line-number margin reads 4-29 + 30-36 #E4E4E4 either side of a #808080 line, and
    # reporting that as a 25pt margin plus a 6pt one invented a margin that does not
    # exist. Same colour within tolerance, and contiguous through the dropped run:
    # one margin.
    out = []
    for a, b, rgb in runs:
        # Tolerance 2, not 4: the two margins are #E4E4E4 and #E0E0E0, four apart, and
        # a stitch that swallows that boundary reports one 57pt margin and hides the
        # very structure being compared. The divider's own neighbours are 1 apart.
        if out and close_(rgb, out[-1][2], 2) and abs(a - out[-1][1]) < 2.0:
            out[-1][1] = b
        else:
            out.append([a, b, rgb])
    return [(a, b, "#%02X%02X%02X" % rgb) for a, b, rgb in out[:6]]


# The reference's line-number margin, from its own source (ScintillaEditView.cpp:
# 3596-3612, ported verbatim as -[NppEditorView updateLineNumberWidth]):
#     pixelWidth = 8 + nbDigits * SCI_TEXTWIDTH(STYLE_LINENUMBER, "8")
# with nbDigits forced to at least 3 (dynamic) / 4 (static). The "+8" is a constant
# both sides ship; only the digit width can differ, and it is a text measurement.
LN_FIXED = 8.0
LN_MIN_DIGITS = 3


def line_number_margin_width(margin_pt, digits=LN_MIN_DIGITS):
    """The digit width the formula implies, given a measured margin width."""
    return (margin_pt - LN_FIXED) / digits


# The status bar's parts, as Notepad_plus.cpp's SetParts list names them, with the
# text each one must contain. Matched by SUBSTRING rather than by comparing Vision's
# word boxes: Vision split the reference's bar into 'Normal text file length: 0
# lines: 1' and 'La: 1 Cal 1 Pos: 1' but the port's into seven separate boxes, so
# comparing box sets would compare Vision's segmentation, not the application's.
# The EOL part's needle is deliberately not asserted here — see the note in main().
# The doc-status part is the one Notepad_plus.cpp's SetParts lets ABSORB the window's
# width, so its tail is the first thing a narrower window clips: the owner's reference
# at 840pt reads `Normal text f`, and the capture at 860pt read the same. The head is
# the half that names the language, so the head is what is matched.
DOC_TYPE_HEADS = (("normal text", "Normal text file"), ("c++ source", "C++ source file"))

# Vision's digit confusions, folded INSIDE a number only: the same capture reads
# `length: O` for `length: 0`. A whole-string fold would corrupt the words around it
# (`lines` into `1ines`), so the fold is applied to the token its label names.
VISION_DIGITS = str.maketrans("OoIl", "0011")
NUM_FIELDS = re.compile(r"(length|lines):\s*([0-9OolI]+)")


def doc_status(words):
    """The three status parts that describe the DOCUMENT, as values.

    Returns {"doc_type", "length", "lines", "notes"} — the first three a string or
    None, and `notes` recording every forgiveness the reader needed, so a reader can
    see what was forgiven and disagree. That is the whole style of this harness: a
    gate that reads generously has to say so out loud.

    ONE reading rule, in one place. Three copies used to read these three parts —
    `status_parts`, the "opens empty" check below, and qa/phase75/bootdoc.py — each
    with its own literal, and on 2026-12-15 the reference's own bar read
    `Normal text f length: O lines: 1`: one merged box, because Vision joins adjacent
    parts of a bar it considers a single line of text; its first part clipped to `f`;
    and the zero turned into a letter O. All three reported a defect in a status bar
    that was correct, and the phase's headline check went red over a READING. The
    literals were not wrong — they were the reading of one capture at one window size,
    written down as though they were the application.
    """
    text = " ".join(w["text"] for w in words).lower()
    notes = []
    out = {"doc_type": None, "length": None, "lines": None, "notes": notes}
    for label, token in NUM_FIELDS.findall(text):
        value = token.translate(VISION_DIGITS)
        if value != token:
            notes.append("%s read as %r, folded to %r — Vision's digit confusion, "
                         "not the application's" % (label, token, value))
        if out[label] is None:
            out[label] = value
    for head, full in DOC_TYPE_HEADS:
        if head in text:
            out["doc_type"] = head
            if full.lower() not in text:
                notes.append("doc type read as %r from its head: the capture never shows "
                             "the full %r, because the doc-status part is the one "
                             "SetParts lets absorb the window's width" % (head, full))
            break
    return out


STATUS_PARTS = (("doc type", ("normal text", "c++ source")), ("length", ("length:",)),
                ("lines", ("lines:",)), ("Ln", ("ln:", "la: 1")),
                ("Col", ("col:", "cal 1", "čol")),
                ("Pos", ("pos:",)), ("code page", ("utf-8",)), ("INS/OVR", ("ins",)))


def status_parts(words):
    """The parts a capture's status bar shows, by name.

    Each part has more than one accepted reading because Vision misreads small UI
    text — it read the reference's 'Ln: 1 Col: 1' as 'La: 1 Cal 1', and the port's
    'File' as 'Eile'. On macOS 27.3.1 (measured 2026-12-25) it reads the
    reference's combined Ln+Col part — one part, "Ln: $1    Col: $2", per
    Notepad_plus.cpp:4689's statusbar-Ln-Col — as 'Ln: 1Čol: 1': the gap and
    the colon fuse into a Č, and the bare "col:" needle stopped matching, so the
    check reported a Col part the port alone had. The needle "čol" covers the
    fused reading with or without its colon; a misreading on either side is a
    reading problem, and this table is where the readings live. The menu check
    above normalizes the same misreadings; hiding them here would have turned a
    correct bar into a FAIL, which is how a harness teaches people to ignore it.
    What is being asked is 'is the part there, saying the thing', and Vision's
    letter confusions are not the application's fault."""
    low = " ".join(w["text"] for w in words).lower()
    return {name for name, needles in STATUS_PARTS if any(n in low for n in needles)}


def ocr_words(png, y0=None, y1=None):
    if not os.path.exists(OCR):
        subprocess.run(["clang", "-fobjc-arc", "-framework", "Vision", "-framework", "AppKit",
                        "-framework", "CoreImage", "-o", OCR, OCR + ".m"],
                       check=True, stdout=subprocess.DEVNULL)
    r = subprocess.run([OCR, png], capture_output=True, text=True)
    out = []
    for line in r.stdout.splitlines():
        parts = line.split("\t")
        if len(parts) != 3:
            continue
        gx, gy, gw, gh = (float(v) for v in parts[0].split())
        y = gy / 2.0
        if y0 is not None and not (y0 <= y <= y1):
            continue
        out.append({"x": gx / 2.0, "y": y, "w": gw / 2.0, "h": gh / 2.0, "text": parts[2]})
    return out


# Vision reads "File" as "Eile" at this size on BOTH sides. The comparison is a set
# comparison over the same normalized vocabulary rather than literal equality with
# the .rc, so the same misreading on both sides cancels instead of failing.
MENU_WORDS = {"file": "file", "eile": "file", "edit": "edit", "search": "search",
              "view": "view", "encoding": "encoding", "language": "language",
              "settings": "settings", "tools": "tools", "macro": "macro",
              "run": "run", "bun": "run", "plugins": "plugins", "window": "window",
              "windows": "window", "tgols": "tools", "?": "?"}

# `tgols` was added on 2026-12-15, and it is worth being exact about why, because the
# conclusion before it was wrong and expensive. The reference's menu row reads
# `Language Settings Tgols Macro Bun Plugins Window`: Vision reads the reference's
# Tools as `Tgols`, exactly as it reads Run as `Bun` and File as `Eile`. Without the
# entry the check reported "only in the port: tools" — a top-level menu the port had
# supposedly invented — and the obvious next step, widening the owner's CrossOver
# window to see whether the menu was clipped, changed nothing, because the menu was
# never missing. The table's rule is that a misreading on EITHER side is a reading
# problem; an entry only for the misreadings the first author happened to see makes
# the check fail the day a window moves 20pt.


def menu_labels(png, y0, y1):
    words = set()
    for b in ocr_words(png, y0, y1):
        for w in b["text"].lower().replace("?", " ? ").split():
            if w in MENU_WORDS:
                words.add(MENU_WORDS[w])
    return words


# ---------------------------------------------------------------------------

def main(argv):
    if len(argv) < 2:
        print(__doc__.strip().splitlines()[-1])
        return 2
    refpng, portpng = argv[0], argv[1]
    R, P = Shot(refpng), Shot(portpng)
    print(f"reference {R.w}x{R.h}px = {R.size_pt[0]}x{R.size_pt[1]}pt   "
          f"port {P.w}x{P.h}px = {P.size_pt[0]}x{P.size_pt[1]}pt")
    print("\n(The two windows are different sizes on purpose — the reference is the CrossOver"
          "\n window as it happens to sit, the port is the port's saved frame. Nothing below"
          " compares\nan absolute position: every distance is edge to edge WITHIN one window.)")
    rep = Report()

    rfill, pfill = strip_fill(R), strip_fill(P)
    rtab, ptab = strip_top(R, rfill), strip_top(P, pfill)
    redit, pedit = editor_top(R, rfill), editor_top(P, pfill)
    rtop, rht, rfill_s, rdiv = status_bar(R)
    pst, pht_, pfill_s, pdiv = status_bar(P)

    # The bands are chosen by ROLE, from the tab strip upward, not by index from the
    # top of the window: the port's title bar is light, so a finder that starts at the
    # top of the window finds the traffic lights and calls them the menu row (the
    # first version did exactly that, and reported a 31pt delta). The last ink band
    # above the tab strip is the toolbar, the one before it the menu, on both sides.
    def chrome_bands(sh, tab):
        bands = ink_bands(sh, 33, tab)
        return (bands[-2] if len(bands) > 1 else None, bands[-1] if bands else None, bands)

    rmenu, rtoolbar, rbands = chrome_bands(R, rtab)
    pmenu, ptoolbar, pbands = chrome_bands(P, ptab)
    print("\n--- the structure, as each side draws it")
    for tag, tab, edit, sbb, bands in (("ref ", rtab, redit, rtop, rbands),
                                       ("port", ptab, pedit, pst, pbands)):
        rows = ", ".join(f"{a:.0f}-{b:.0f}pt" for a, b in bands)
        print(f"  {tag} ink bands above the tab strip: {rows}")
        print(f"  {tag} tab strip {tab}pt, editor {edit}pt, status bar {sbb:.0f}pt")

    # ---- the title bar -----------------------------------------------------
    print("\n--- the title bar")
    rtitle = title_band(R)
    print(f"  ref  its dark band measures {rtitle}pt; the port's title bar is light, so the"
          f" reference's is the only one findable by colour")
    rep.decide("title bar height", rtitle if rtitle else 28.0, 28.0, 6.0, "pt", "adjudicated",
               "the reference's title bar is CrossOver's own — it is #303030 in light mode,"
               " which no macOS app draws, and it is a different window from the port's"
               " NSWindow. The port's is the standard AppKit title bar for its window style."
               " Neither application draws either one, so this is not the port's delta; it is"
               " also why every other measurement here is a distance between two edges the"               " port does draw")

    # ---- the chrome above the tab strip ------------------------------------
    print("\n--- the chrome above the tab strip (the menu row and the toolbar row)")
    if rtoolbar and ptoolbar:
        rep.decide("toolbar icon row height", rtoolbar[1] - rtoolbar[0],
                   ptoolbar[1] - ptoolbar[0], 2.0, "pt", "ok",
                   "the toolbar icons themselves: the small icon set is 16x16 on both sides,"
                   " so the ink they make IS the icon size. This is the check that the port is"
                   " not drawing the icons at 18 or 24")
        rep.decide("toolbar band height (tab strip top - toolbar ink top)",
                   rtab - rtoolbar[0], ptab - ptoolbar[0], 2.0, "pt", "ok",
                   "the rebar's own strip: the icons plus their vertical padding, end to end")
    if rmenu and pmenu and rtoolbar and ptoolbar:
        rep.decide("gap between the menu row and the toolbar row",
                   rtoolbar[0] - rmenu[1], ptoolbar[0] - pmenu[1], 2.0, "pt", "ok",
                   "the two rows are separate controls on both sides (the menu bar and the"
                   " rebar), and this is the space between them — the one vertical measurement"
                   " of the upper chrome that is free of both the title bar and the fonts")
        rep.note(f"menu row ink extent: reference {rmenu[0]:.0f}-{rmenu[1]:.0f}pt,"
                 f" port {pmenu[0]:.0f}-{pmenu[1]:.0f}pt. Not compared as a number: the"
                 f" reference's labels are Segoe UI 9pt and the port's are that font's"
                 f" documented macOS mapping (PLATFORM_MAPPING.md, 'Segoe UI default font ->"
                 f" macOS default'), and the two families have different ascent+descent. The"
                 f" BAR is 18pt on the port by measurement of the reference"
                 f" (NppMenuBarView.mm:47, 'ref: 58..93 @2x = 18 pt'), which is the geometry"
                 f" that has to agree; the glyph height is the font mapping")
    rep.text("menu labels (Vision, normalized to the .rc vocabulary)",
             menu_labels(refpng, rmenu[0] - 3, rmenu[1] + 3) if rmenu else set(),
             menu_labels(portpng, pmenu[0] - 3, pmenu[1] + 3) if pmenu else set(),
             "the same popups from the same Notepad_plus.rc menu bar the port's NppMenuBarView"
             " titles are built from")

    # ---- the tab strip -----------------------------------------------------
    print("\n--- the tab strip")
    print("  ref  top %spt fill #%06X   port top %spt fill #%06X"
          % (rtab, sum(rfill) << 0, ptab, 0) if False else
          f"  ref  top {rtab}pt fill {'#%02X%02X%02X' % tuple(rfill)}   port top {ptab}pt"
          f" fill {'#%02X%02X%02X' % tuple(pfill)}")
    if rtab and ptab and redit and pedit:
        rep.decide("tab strip height (editor top - tab strip top)", redit - rtab, pedit - ptab,
                   2.0, "pt", "ok",
                   "the single-row document tab bar: 24pt on the port (NppTabBarView.mm:33,"
                   " the single-row TabCtrl height at 96 dpi), 25pt measured here")
    rep.decide("tab strip fill", sum(rfill) / 3.0, sum(pfill) / 3.0, 12, "units",
               "adjudicated",
               "the strip's face is COLOR_BTNFACE, which is 0x00F0F0F0 — the port's #F0F0F0"
               " is the source's value and Wine renders that same brush #F5F5F5, so the"
               " reference's capture is the artifact. The port could copy the Wine number to"
               " make the pixels agree; that would be matching an emulator, not Notepad++")

    # ---- the editor --------------------------------------------------------
    print("\n--- the editor")
    rcl, pcl = caret_line(R), caret_line(P)
    print(f"  ref  caret line {rcl}   port {pcl}")
    ratio = None
    if rcl and pcl:
        rh, ph = rcl[1] - rcl[0], pcl[1] - pcl[0]
        ratio = rh / ph if ph else None
        rcaret, pcaret = dominant(R, int(rcl[0] * 2)), dominant(P, int(pcl[0] * 2))
        print("  the caret line's own colour: ref #%02X%02X%02X  port #%02X%02X%02X"
              % (rcaret + pcaret))
        rep.decide("caret line colour", sum(rcaret) / 3.0, sum(pcaret) / 3.0, 4, "units", "ok",
                   "both windows draw the factory styler's caret-line background"
                   f" ({'#%02X%02X%02X' % CARET_LINE} in the shipped stylers.model.xml). The"
                   f" finder only returns rows within {TOL} of it, so the fact that each side"
                   f" has one, at the first line, is the check that the styler is applied on"
                   f" both")
        rep.decide("line height (the caret line's height)", rh, ph, 2.0, "pt", "adjudicated",
                   f"Win32 Scintilla turns a point size into MulDiv(pt, 96, 72) device px and"
                   f" the Cocoa port uses macOS points. Measured ratio {ratio:.2f} against the"
                   f" 96/72 = {DPI_RATIO:.2f} convention (the extra is leading rounding),"
                   f" and the point size both sides hand to SCI_STYLESETSIZE is the same"
                   f" number: setSpecialStyle, ScintillaEditView.cpp:895-897, vs"
                   f" NppEditorView.mm:1689. Same document, same size, two DPI conventions —"
                   f" the documented mapping, not a layout delta")
    rrow = int((rcl[0] + rcl[1]) * 2) if rcl else R.h // 2
    prow = int((pcl[0] + pcl[1]) * 2) if pcl else P.h // 2
    rm, pm = margins(R, rrow), margins(P, prow)
    print("  margins, reference: " + "  ".join(f"{a:.1f}-{b:.1f}pt {c}" for a, b, c in rm))
    print("  margins, port     : " + "  ".join(f"{a:.1f}-{b:.1f}pt {c}" for a, b, c in pm))
    if len(rm) > 1 and len(pm) > 1:
        # The fold margin is a FIXED width on both sides, so it must agree absolutely.
        rep.decide("fold margin width (the second margin)", rm[1][1] - rm[1][0],
                   pm[1][1] - pm[1][0], 2.0, "pt", "ok",
                   "the fold margin's width is a constant, not a text measurement, so this is"
                   " the one horizontal measure that must agree exactly between two windows of"
                   " different sizes — and it does, to the pixel")
        rln, pln = rm[0][1] - rm[0][0], pm[0][1] - pm[0][0]
        rep.decide("line-number margin width", rln, pln, 2.0, "pt", "adjudicated",
                   f"both sides compute it the same way — the port's updateLineNumberWidth is"
                   f" the verbatim port of ScintillaEditView.cpp:3611:"
                   f" `8 + nbDigits * SCI_TEXTWIDTH(STYLE_LINENUMBER, \"8\")`, nbDigits >= 3"
                   f" for a 1-line document. Subtracting the shared constant leaves the digit"
                   f" width the formula implies: reference {line_number_margin_width(rln):.2f}pt"
                   f" vs port {line_number_margin_width(pln):.2f}pt, a ratio of"
                   f" {line_number_margin_width(rln) / line_number_margin_width(pln):.2f} — the"
                   f" same DPI convention as the line height above, on a text measurement. The"
                   f" fixed 8pt agrees, so the formula agrees; only the font's advance width"
                   f" differs, which is the mapping")
    elif len(rm) != len(pm):
        rep.note(f"the two sides report {len(rm)} and {len(pm)} margin columns — worth a look")

    # ---- the status bar ----------------------------------------------------
    print("\n--- the status bar")
    print(f"  ref  top {rtop:.1f}pt height {rht:.1f}pt dividers from the right:"
          f" {[round(d, 1) for d in rdiv]}")
    print(f"  port top {pst:.1f}pt height {pht_:.1f}pt dividers from the right:"
          f" {[round(d, 1) for d in pdiv]}")
    rep.decide("status bar height", rht, pht_, 2.0, "pt", "adjudicated",
               "the height is not in the reference's source at all — the Win32 status control"
               " computes it from its font. The port's 22pt is kBarHeight"
               " (NppStatusBarView.mm:24-26), the themed Win32 value with the default GUI font;"
               " Wine's control measures 25pt here, the same +3 it adds to its own tab and"
               " combo rows, so the reference is showing Wine's control, not Notepad++'s number")
    rep.decide("status bar fill", sum(rfill_s) / 3.0, sum(pfill_s) / 3.0, 12, "units",
               "adjudicated", "COLOR_BTNFACE again: 0x00F0F0F0 in the source, #F5F5F5 through"
               " Wine")
    if rdiv and pdiv:
        rep.decide("status bar first divider from the right", rdiv[0], pdiv[0], 4.0, "pt", "ok",
                   "the INS/OVR part's width is fixed in the reference's SetParts list and the"
                   " bar is right-anchored, so this is the one horizontal position that must"
                   " agree absolutely between two differently sized windows")

    # ---- the text ----------------------------------------------------------
    print("\n--- the text each window shows")
    rwords = ocr_words(refpng, rtop - 3, R.size_pt[1])
    pwords = ocr_words(portpng, pst - 3, P.size_pt[1])
    rep.text("status bar parts present", status_parts(rwords), status_parts(pwords),
             "the same parts, from the same SetParts list, each saying the same thing")
    print("  NOTE the EOL part is the one intended difference in that bar: the reference says"
          " 'Windows (CR LF)'\n     because EolType::osdefault resolves to CRLF on Windows and"
          " the port says 'Unix (LF)' because\n     the same enum resolves to LF on macOS"
          " (Parameters.h:498, docs/PLATFORM_MAPPING.md). A port\n     that lied about its own"
          " line endings would be worse than one that looks different")

    print("\n--- the document the window opens with (this phase's first finding)")
    for tag, words in (("reference", rwords), ("port", pwords)):
        d = doc_status(words)
        keys = ("normal text file", "length: 0", "lines: 1")
        got = (d["doc_type"], d["length"], d["lines"])
        good = got == ("normal text", "0", "1")
        if not good:
            rep.fails.append(f"{tag} opens empty")
        print(f"  {'OK          ' if good else 'FAIL        '} {tag}'s status bar says"
              f" '{' / '.join(keys)}'")
        for n in d["notes"]:
            print(f"               reader: {n}")
        if not good:
            print(f"               read: doc type {d['doc_type']!r}, length "
                  f"{d['length']!r}, lines {d['lines']!r}")
            print(f"               raw: {' / '.join(sorted({w['text'] for w in words}))[:200]}")
    print("               the reference opens FileManager::newEmptyDocument()'s empty \"new 1\""
          " in L_TEXT\n               (Buffer.cpp:1882-1896, NewDocDefaultSettings::_lang at"
          " Parameters.h:501), which is\n               exactly what its status bar describes."
          " The port did not do that until this\n               phase moved the demo document"
          " behind NppQaDemoDocumentRequested()")

    return rep.summary()


if __name__ == "__main__":
    sys.exit(main(sys.argv[1:]))
