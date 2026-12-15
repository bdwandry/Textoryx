#!/usr/bin/env python3
"""shots.py — every screenshot the port has ever been compared against, re-measured (Phase 82).

Phase 82's row says "side-by-side screenshot report". The word that decides the design
is **side-by-side**: a report of what the port looks like next to the Windows original
needs both halves of every comparison, and this repository already owns 21 reference
captures and 300-odd port captures taken by Phases 54 through 75. So the first job is a
catalogue: which reference image was ever compared against which port image, by which
phase, with what adjudication. The second job is to re-measure every one of those pairs
with the current tools, because a pair nobody re-measures is a pair whose numbers have
 quietly become folklore. The third job is to prove the **current build** still draws
what the archived port side drew — the archived halves are the record of a build from
Phases 54-75, and a report that only reprints them would be a report about history.

THE THREE MEASUREMENTS PER PAIR
    device px    both sides are 2x captures of the same display, so the pixel width of
                 a window IS comparable across the two applications even though the
                 window positions are not. For a dialog drawn from the same template
                 this is the number that has to be identical, and it is identical for
                 all eleven directly comparable pairs (the `comparable` flag says which
                 ones, and the rest are region crops of different extents, where a width
                 delta means nothing). It follows that the eight non-comparable pairs
                 assert no reference-side extent: their own adjudication says the
                 delta means nothing, and the one live reference capture among them is
                 the owner's window at whatever size they left it. See REF_REPORTED.
    client area  the top of the client area, found the way Phase 75 finds it (the first
                 row that is the client's own fill and stays it). This is what makes a
                 410pt reference capture and a 385pt port capture the same dialog: the
                 difference is the title bar, and neither application draws its own
                 (CrossOver draws the reference's, AppKit draws the port's).
    text         `tools/nppocr` (Vision) reads both halves. Two windows that agree about
                 their words are doing the same job; the words unique to either side are
                 printed, because every one of them is either a state difference or a
                 delta somebody has to own.

WHAT THE GATES ARE
    `measure`     the numbers above must reproduce `golden/pairs.tsv`. The images are
                  committed, so this is a cheap gate with a sharp edge: it fails when a
                  capture is replaced, cropped or regenerated without anybody blessing
                  the new numbers, which is how a screenshot report quietly becomes a
                  screenshot legend.
    `reshoot` +
    `compare`     the current build is launched in each state the archived port sides
                  came from, captured by window id (never activated — AGENTS.md
                  constraint 8), and compared two ways: its device width against the
                  Windows reference (must be equal: the template is the same) and its
                  OCR word set against the archived port capture (must be equal: the
                  build that was adjudicated and the build that ships say the same
                  words). A dialog that lost a label, gained one, or grew a pixel shows
                  up here, on the final sources.
    `fresh`       the live CrossOver reference and the current build's main window, both
                  photographed now, run through `qa/phase75/mainwindow.py` — the one
                  pair in this report where both halves are current.

Nothing here ever activates, raises, moves or clicks either application. The reference is
photographed by window id, which photographs an occluded window exactly as it draws.

Usage:
    python3 qa/phase82/shots.py catalogue    the pairs, and whether both halves exist
    python3 qa/phase82/shots.py measure      the three measurements per pair (or --bless)
    python3 qa/phase82/shots.py reshoot      re-capture the current build's dialog states
    python3 qa/phase82/shots.py compare      those captures against the reference and the
                                             archived port side (or --bless)
    python3 qa/phase82/shots.py fresh        the live reference vs the current build, now
    python3 qa/phase82/shots.py compose      the side-by-side PNGs into evidence/
    python3 qa/phase82/shots.py report       the markdown tables for docs/REGRESSION.md
"""

import argparse
import datetime
import os
import re
import shutil
import struct
import subprocess
import sys
import time
import zlib

HERE = os.path.dirname(os.path.abspath(__file__))
PORT = os.path.dirname(os.path.dirname(HERE))
GOLDEN = os.path.join(HERE, "golden")
EVIDENCE = os.path.join(HERE, "evidence")
CURRENT = os.path.join(EVIDENCE, "current")
PAIRS_TSV = os.path.join(GOLDEN, "pairs.tsv")
CURRENT_TSV = os.path.join(GOLDEN, "reshoot.tsv")

sys.path.insert(0, os.path.join(PORT, "tools"))
from nppshot import Shot, close_  # noqa: E402

OCR = os.path.join(PORT, "tools", "nppocr")
NPPSHOT = os.path.join(PORT, "tools", "nppshot.py")
MAINWINDOW = os.path.join(PORT, "qa", "phase75", "mainwindow.py")

# A word is compared lowercased and stripped of punctuation: the two sides write an
# ellipsis differently on purpose (Windows writes "..." in its resources, the port writes
# the "…" macOS uses — see docs/PLATFORM_MAPPING.md), and Vision reads a 2x glyph as
# "Save…." more often than not. The set of WORDS is the claim; the punctuation is not.
WORD = re.compile(r"[a-z0-9]+")

# Vision's own error rate, measured on these images rather than assumed: at 2x of a 9pt
# UI font it reads `Performance` as `pertormance`, `java` as `lava`, `cyan` as `cyani`,
# `Tools` as `tgols`. Those are not deltas between the applications, they are two readings
# of one rendering, so `fold` takes them out of the comparison — and counts them, because
# a report that quietly dropped words would be hiding evidence.
#
# The rule is a *matching*, not a threshold. A word is noise only if it is within
# `distance` of one word the other side does show, where `distance` is allowed to grow
# with the word (`max(1, len//2)`: three letters get one edit, eight get four), and only
# if that word is not itself the best partner of a closer candidate. A loose threshold
# cannot work here: the File Association page is a list of `.css`, `.asp`, `.htm`, `.js`,
# and every one of them is within two edits of every other, so a plain "distance <= 2"
# read the whole list as misreads of one token. One-to-one matching is what makes the
# exception above the rule: `shtm` and `shtmi` are one row of a list, not one rendering.
FOLD_MIN_DIV = 2

# How far apart two words may sit and still be the same ink, in device px. The two
# halves of a pair are photographed in their own windows, and the two windows' layouts
# are not identical: the reference's client area is 19 pt taller than the port's, because
# its vertical dialog unit is 8% taller, and its checkbox and radio labels start half a
# glyph further right than the port's. So the slack is the measured difference, not a
# guess: 48 px is the whole page's vertical drift, 32 px the widest horizontal offset
# between one control's two renderings. It is deliberately asymmetric, because the columns
# are the axis on which two different controls never collide, and the one case where the
# window could bite is the one that matters most: `characters` in the reference's Editing 2
# group title at (723,314) and `character` in the "Find in Files" checkbox under it at
# (398,617) are one edit apart and 325 px apart in x, which no window of 32 px reaches.
POS_TOL_X = 32
POS_TOL_Y = 48


def distance(a, b):
    """Levenshtein, two rows, stdlib: the smallest corpus in the world, and the only
    place this file needs it."""
    if len(a) < len(b):
        a, b = b, a
    prev = list(range(len(b) + 1))
    for i, ca in enumerate(a, 1):
        cur = [i]
        for j, cb in enumerate(b, 1):
            cur.append(min(prev[j] + 1, cur[j - 1] + 1, prev[j - 1] + (ca != cb)))
        prev = cur
    return prev[-1]


def near(a, b):
    """Is one word plausibly the other one, misread? A third of a word's own length is
    the most an edit can be and still be the same word."""
    return distance(a, b) <= max(1, min(len(a), len(b)) // FOLD_MIN_DIV)




def fold(unique, other):
    """Split the words unique to one side into (noise, leftover).

    A word is noise when the other side shows a word that could be the *same ink* — a
    near-miss of it, read within `POS_TOL_X` and `POS_TOL_Y` of it, which is the two
    windows' measured layout drift. Position is what makes the claim sound: a rule that
    looked only at the letters called the port's missing Editing 2 group title a Vision
    misread, because `characters` and `character` are one edit apart. Each partner is
    claimed by at most one candidate, the closest claim first, so a list of near-identical
    rows cannot fold into one another either.

    The return is `(noise, leftover_words, leftover_entries)`: the words are what the
    report prints, the entries are what `attested` needs, because asking whether the
    Windows original shows a word is the same question as whether it shows it *there*.
    `leftover` is everything else, and every leftover is a fact about the two windows that
    the report has to account for by name.
    """
    claims = []
    for w, x, y in unique:
        best = None
        for o, ox, oy in other:
            if abs(ox - x) > POS_TOL_X or abs(oy - y) > POS_TOL_Y or not near(w, o):
                continue
            if best is None or (distance(w, o), o) < (best[0], best[1]):
                best = (distance(w, o), o, ox, oy)
        if best:
            claims.append((best[0], w, best[1], best[2], best[3]))
    taken, noise = set(), set()
    for _d, w, o, ox, oy in sorted(claims):
        if (o, ox, oy) in taken:
            continue
        taken.add((o, ox, oy))
        noise.add(w)
    left = sorted({w for w, _x, _y in unique} - noise)
    return sorted(noise), left, [e for e in unique if e[0] in left]


# A tolerance for "the same window at the same scale on the same display". 2 device px
# is 1 pt: Phase 56 measured a wine button's border ~1 pt inside its logical rect, and
# that is the largest honest reason two widths of the same template can differ here.
WIDTH_TOL_PX = 2


class Pair(object):
    """One reference capture, the port capture it was compared against, and the reason."""

    def __init__(self, pid, subject, phase, ref, port, state, comparable, why, evidence,
                 wordnote="", list_box=None):
        self.id = pid
        self.subject = subject
        self.phase = phase
        self.ref = ref
        self.port = port
        self.state = state              # how the port half was produced
        self.comparable = comparable    # are the two halves the same window at the same scale
        self.why = why                  # the adjudication, or why the widths are not comparable
        self.evidence = evidence        # where the phase wrote it down
        self.wordnote = wordnote        # what the leftover words, if any, are made of
        self.list_box = list_box        # device px, and the words inside it are rows

    def path(self, side):
        return os.path.join(PORT, getattr(self, side))

    def words(self, side):
        """The half's words and its list-row count, `side` being `ref` or `port`."""
        return words(self.path(side), self.list_box)


# The catalogue. Every entry is a reference image that exists in this repository and the
# port image its own phase compared it against; `phase` is the phase that captured both
# and wrote the adjudication. `reshoot` is the NPP_QA_PHASExx state that reproduces the
# port half from the current build, and is empty where the state cannot be reproduced
# (a menu-tracking loop, or a crop of a window that is not the whole story).
PAIRS = [
	Pair("main", "the main window, an empty 'new 1'", "75",
	     "qa/phase75/ref/main.png", "qa/phase75/port/boot.png",
	     "NPP_QA_PHASE75=boot",
	     False,
	     "the two windows are different sizes on purpose: the reference is the CrossOver "
	     "window as it happens to sit (860x503pt), the port is its own saved frame "
	     "(1000x672pt). Phase 75 compares no absolute position at all — every distance "
	     "is edge to edge within one window",
	     "qa/phase75/README.md; the comparison is qa/phase75/mainwindow.py"),

	Pair("editing1", "Preferences > Editing 1", "54",
	     "qa/phase54/ref-editing1.png", "qa/phase54/01-edit1.png",
	     "",
	     True,
	     "same dialog, same 2x scale: the reference runs at its own 150% DPI, which "
	     "Phase 51 measured as 1.5 pt per dialog unit, and the port draws the template at "
	     "that same 1.5. The 50px of height is the title bar (see `client`)",
	     "qa/phase54/parity.py"),
	Pair("editing2", "Preferences > Editing 2", "54",
	     "qa/phase54/ref-editing2.png", "qa/phase54/04-edit2.png",
	     "", True,
	     "as `editing1`: the same template at the same 1.5 pt/DLU, so the widths are "
	     "comparable and the heights are not, because the title bars are different windows",
	     "qa/phase54/parity.py"),

	Pair("pref-light", "Preferences > Dark Mode, the light appearance", "55",
	     "qa/phase55/ref/p55-light.png", "qa/phase55/01-p55-light.png",
	     "NPP_QA_PHASE55=light", True,
	     "the category list and the page, both at 1.5 pt/DLU. Phase 55 compared the rows "
	     "as dialog units, not points, and reported the worst pitch delta as 0.x DLU",
	     "qa/phase55/parity.py"),
	Pair("pref-dark", "Preferences > Dark Mode, the dark appearance", "55",
	     "qa/phase55/ref/p55-dark.png", "qa/phase55/02-p55-dark.png",
	     "NPP_QA_PHASE55=dark", True,
	     "the same page in the other appearance. The reference's dark page is what Wine "
	     "draws for COLOR_3DFACE in a dark manifest; the port's is NSAppearance dark "
	     "(docs/PLATFORM_MAPPING.md, 'Dark Mode')",
	     "qa/phase55/parity.py"),
	Pair("pref-light-restore", "the reference, back in the light appearance", "55",
	     "qa/phase55/ref/p55-light-restore.png", "qa/phase55/01-p55-light.png",
	     "", True,
	     "a control shot, not a pair: Phase 55 re-captured the reference after its own "
	     "dark-mode excursion to prove the reference had really returned to light, so "
	     "that the light numbers above were not read off a stale capture. The port half "
	     "is the same `pref-light` image",
	     "qa/phase55/parity.py, which loads only p55-light and p55-dark"),

	Pair("page-dir", "Preferences > Default Directory", "56",
	     "qa/phase56/ref/1-dir.png", "qa/phase56/1-p56-dir.png",
	     "NPP_QA_PHASE56=dir", True,
	     "the six pages Phase 56 measured are compared as dialog units against "
	     "preference.rc and against these captures: vertical borders, checkbox and radio "
	     "glyphs, group boxes. The widths agree because the templates agree",
	     "qa/phase56/parity.py, PAGES; preference.rc:282-373"),
	Pair("page-history", "Preferences > Recent Files History", "56",
	     "qa/phase56/ref/2-history.png", "qa/phase56/2-p56-history.png",
	     "NPP_QA_PHASE56=history", True, "as `page-dir`",
	     "qa/phase56/parity.py, PAGES"),
	Pair("page-assoc", "Preferences > File Association", "56",
	     "qa/phase56/ref/3-assoc.png", "qa/phase56/4-p56-assoc.png",
	     "NPP_QA_PHASE56=assoc", True, "as `page-dir`; this page's template is "
	     "regExtDlg.rc, not preference.rc", "qa/phase56/parity.py, PAGES",
	     "the reference's capture is the elevated page, whose three lists are empty and "
	     "disabled; the port's is the non-elevated page with a category selected, so its "
	     "Registered-extensions list is full. What is compared is everything outside that "
	     "list plus the row count the list box holds",
	     list_box=(866, 180, 622, 382)),
	Pair("page-lang", "Preferences > Language", "56",
	     "qa/phase56/ref/4-lang.png", "qa/phase56/5-p56-lang.png",
	     "NPP_QA_PHASE56=lang", True, "as `page-dir`", "qa/phase56/parity.py, PAGES",
	     "the two halves' language lists are scrolled to different ends of the same 96 "
	     "languages, so *which* rows either one shows is not a fact about the "
	     "applications; how many rows the box holds is, and the box holds 13 in both",
	     list_box=(740, 220, 245, 410)),
	Pair("page-indent", "Preferences > Indentation", "56",
	     "qa/phase56/ref/5-indent.png", "qa/phase56/7-p56-indent.png",
	     "NPP_QA_PHASE56=indent", True, "as `page-dir`", "qa/phase56/parity.py, PAGES"),
	Pair("page-hilite", "Preferences > Highlighting", "56",
	     "qa/phase56/ref/6-hilite.png", "qa/phase56/9-p56-hilite.png",
	     "NPP_QA_PHASE56=hilite", True, "as `page-dir`", "qa/phase56/parity.py, PAGES"),

	Pair("run-dlg", "the Run dialog, as IDM_EXECUTE opens it", "60",
	     "qa/phase60/ref-rundlg.png", "qa/phase60/1-dlg.png",
	     "NPP_QA_PHASE60=dlg", True,
	     "the dialog's x edges (group box, combo, three buttons) measured from the "
	     "reference's 2x pixels agree with the port's logged rects within the 2 pt "
	     "border-inset drift, because a wine button draws its border ~1 pt inside its "
	     "logical rect and the port's button draws its at it",
	     "qa/phase60/parity.py, REF_EDGES; RunDlg.rc:27-39"),
	Pair("run-dlg-1x", "the same dialog, kept at 1x beside the 2x original", "60",
	     "qa/phase60/ref-rundlg-1x.png", "qa/phase60/1-dlg.png",
	     "", False,
	     "the same capture at half scale. `parity.py` reads the 2x `ref-rundlg.png` and "
	     "never this twin, so the twin is a witness rather than an input — and it is "
	     "catalogued because a reference capture belonging to no pair is a reference "
	     "capture no report shows. Its extents are half the port half's, so only the "
	     "words are compared",
	     "qa/phase60/parity.py reads ref-rundlg.png, not this file"),
	Pair("run-menu", "the Run menu with one saved user command", "60",
	     "qa/phase60/ref-runmenu.png", "qa/phase60/4-menu.png",
	     "", False,
	     "the reference's half is a 1x crop with the popup open over the menu bar, and "
	     "Vision reads only the bar along its top edge: the popup's rows are 1x glyphs it "
	     "makes no words of, so the port's 2x rows have no counterpart in this capture and "
	     "the two extents are not the same window. What Phase 60 compared was the port's "
	     "logged rows against `Notepad_plus.rc`, and the popup's geometry is macOS' — the "
	     "same decision as every other menu in the port",
	     "qa/phase60/README.md; docs/PLATFORM_MAPPING.md §Menus"),
	Pair("run-var", "the Variables popup, one variable inserted", "60",
	     "qa/phase60/ref-varinserted-1x.png", "qa/phase60/3-var.png",
	     "", False,
	     "the reference half is stored at 1x and the port half is a padded 2x region, so "
	     "their extents are not comparable. What Phase 60 measured was the port's "
	     "capture and its log: eleven rows, their text column at the `+` button's right "
	     "edge, where `TrackPopupMenu` puts it (RunDlg.cpp:491). The reference half is "
	     "the dialog with a variable inserted, 603x158 at 1x — the popup itself has no "
	     "reference capture at all — so it witnesses the dialog's state and is no input "
	     "to the row checks",
	     "qa/phase60/parity.py, the Variables popup section"),
	Pair("run-err", "the ShellExecute failure box", "60",
	     "qa/phase60/ref-err-fnf-1x.png", "qa/phase60/5-err.png",
	     "", False,
	     "the box is its own modal window: the reference's is a wine task dialog stored "
	     "at 1x, the port's an NSAlert captured as a padded 2x region, so the extents are "
	     "not comparable. Phase 60's checks on the box are that it is narrower than the "
	     "dialog that opened it and that it carries text in its middle third; the words "
	     "below are what this report adds",
	     "qa/phase60/parity.py, the failure-box section"),
	Pair("run-err-empty", "the same box for an empty command line", "60",
	     "qa/phase60/ref-err-empty-1x.png", "qa/phase60/5-err.png",
	     "", False,
	     "the reference's second box, kept beside the first: Windows answers an empty "
	     "command line and a missing one with the same window and different text. The port "
	     "has one capture of its own, so the two reference texts are compared against the "
	     "one box here — the second row of words is the extra pair of eyes, not a second "
	     "measurement",
	     "qa/phase60/parity.py, the failure-box section"),

	Pair("idle-band", "the top of the window — title, menu, toolbar, tab band", "interlude",
	     "qa/interlude-light-menu/ref-idle.png", "qa/interlude-light-menu/idle-strip.png",
	     "", False,
	     "both halves are crops of the top of their own window, taken for the light-chrome "
	     "interlude, and they are different extents of it, so no edge is comparable. What "
	     "the crops were for is the popup's appearance: the interlude's deliverable is "
	     "`NppMenuPopupController`, which draws the Windows-light popup scheme "
	     "(`#FFFFFF`/`#4F94F3`, 17px rows) the reference shows, because an NSMenu in a "
	     "light window on a dark system would otherwise draw dark. The menu's own geometry "
	     "is Phase 78's 566-row golden, not these crops",
	     "docs/PORTING_MAP.md:116; Sources/App/NppMenuPopupController.mm"),
	Pair("file-menu", "the File menu, open", "interlude",
	     "qa/interlude-light-menu/ref-file-menu.png", "qa/interlude-light-menu/file-menu.png",
	     "", False,
	     "the same popup as Windows draws it (with its accelerator gutter and icon margin) "
	     "against the same popup as the port draws it. The widths are not comparable — "
	     "that gutter is Win32's, and the port's popup is `NppMenuPopupController`'s "
	     "answer to it — and the CONTENT is what was compared: Phase 78's golden table "
	     "walks the File popup row by row against `Notepad_plus.rc`",
	     "qa/phase78/golden/checklist.tsv; docs/PORTING_MAP.md:116"),
	Pair("tab-band", "the tab band with a hovered tab", "interlude",
	     "qa/interlude-light-menu/ref-tab-band.png", "qa/interlude-light-menu/hover-band.png",
	     "", False,
	     "the hover itself: the reference's band is the Win32 tab control's hot-tracking, "
	     "the port's is `NppTabView`'s own hover fill. Crops of different extents, so the "
	     "report compares the colours it can name and leaves the edges to Phase 75's band "
	     "model, which measures the strip on whole windows",
	     "docs/PLATFORM_MAPPING.md, the tab strip rows; qa/phase75/mainwindow.py"),
]

# What the leftover words of each pair are made of. `fold` is deliberately strict — it
# folds a word only when the other side shows a near-miss of it at the same place, so a
# real missing label can never be folded away — which means these columns are longer than
# Vision's true error rate. Every word left in them is therefore named here, and what it
# is was read out of the two captures, not inferred: the crops this table quotes are the
# ones `shots.py` was run over while the notes were written. Pairs whose two halves show
# exactly the same words carry no note, and the two whose leftovers are a matter of where
# a list is scrolled carry theirs inline, beside the list box they describe.
WORD_NOTES = {
	"main": "the two windows are different sizes — the reference's is 860x503 pt, the "
	        "port's 1000x672 — so the two read different fields of the same status bar and "
	        "menu bar. The reference's title bar carries `[Administrator]`, which a "
	        "non-elevated macOS process cannot have, its document is `Windows (CR LF)` and "
	        "its narrower bar stops before `Col`/`Ln`; the port's document is `Unix (LF)` "
	        "and its bar reaches its `Run` menu. Phase 75 compared the bands' geometry, not "
	        "their text",
	"editing1": "Vision's fragments, not the port's: the reference's line at (867,332) "
	            "reads `Enable CooviCut Line w…` and the ones at (890,235) and (890,478) "
	            "`Make current level Fold…`, where the port's rendering of the same lines "
	            "made no separate token",
	"editing2": "two facts at two places. `non`, `printing` and `characters` all sit at "
	            "(723,314): the group title `preference.rc:166` gives the box and the "
	            "port's archived capture did not draw it — the one delta this phase found, "
	            "and the `reshoot` table below shows it gone. `ctri`, `vi` and "
	            "`clickyselection` all sit at (402,147), one line the two renderings garble "
	            "differently: the reference reads `Enable multi-Editino OCtr +vouse "
	            "cickiseleci`, the port `Enable Multi Faitina ctriMonce clicki`",
	"pref-light": "one label, `Cyan`, read twice: the reference's capture reads it as "
	              "`cyani`, which the fold takes for the port's `cyan` at the same place, "
	              "and what is left is a single `o` — the reference's own radio-button "
	              "circle read as a letter, which is what the crop at (370,524) says "
	              "(`O Cyan`) and what the port's NSButton radio does not produce",
	"pref-dark": "the same page's two colour labels: the reference's `ired` at (402,337) "
	             "is `Red` with the mnemonic underline Windows draws and macOS does not "
	             "(`docs/PLATFORM_MAPPING.md:220`), which the fold takes for the port's "
	             "`red`; what is left is the reference's radio circle again, and the "
	             "port's `cyan`, which the reference's dark rendering does not let Vision "
	             "read",
	"pref-light-restore": "one `o`, the same radio circle the light pair already shows: "
	                      "this capture is the reference photographed again to prove it had "
	                      "really come back from its dark-mode excursion",
	"page-dir": "one `o`, the page's own radio-button circle read as a letter; the "
	            "`perrormance` on the same line the fold did fold against the port's "
	            "`performance`",
	"page-history": "one `10`: the reference's factory `config.xml` holds 10 in the "
	                "Max-number edit and the port's QA fixture seeds 20, which is what the "
	                "hook's own comment says it seeds. The number is the fixture's, not the "
	                "port's",
	"page-assoc": "the reference's header line `Supported extensions:` is read as two "
	              "garbled words (`Sunnorten extencinne!`) and the port's as one "
	              "(`Sunnorted`), so the second word is the reference's alone; the two "
	              "lists are the page's scrollable and selection-driven content, which is "
	              "what `list_box` is for",
	"page-indent": "the page's language list is on another row in the two halves — the "
	               "port's reads `AutoIt` at (728,334) where the reference's glyphs broke "
	               "into `a` and `ll` — and the port's Tab size edit reads `4` at "
	               "(902,417) where the reference's capture has nothing at that height",
	"page-hilite": "one line, `Highlighting comment/php/asp`: the reference's glyph run "
	               "merged the two names into `phplasp` at (561,494) and the port's reads "
	               "`php` and `asp` at (587,470); `y` is a fragment of the line above",
	"run-dlg": "`command`, `npp`, `phase60`, `saved` are the port's own QA fixture: the "
	           "combo holds the saved user command `npp-phase60-saved-command` the hook "
	           "seeds (`AppDelegate.mm:30081`), which the reference's session has no "
	           "reason to contain",
	"run-dlg-1x": "as `run-dlg`: the same fixture, read out of the same port capture at "
	              "half scale",
	"run-menu": "the reference's half is 1x and Vision reads only its menu bar (`Run` at "
	            "(90,11), `Plugins`, `Window`); the popup's own rows are 1x glyphs it makes "
	            "no words of. The port's 2x half reads its rows and their accelerators "
	            "(`F5`, `Alt+F1`, `Alt+F3`, `Alt+F6`) and the two user commands the fixture "
	            "seeded (`Validate shortcuts.xml`, `Get PHP help`, `Wikipedia Search`, "
	            "`Open selected file path in new instance`, `Word Count`)",
	"run-var": "the reference's half is the dialog with a variable inserted and has no "
	            "popup in it at all, so the port's eleven rows and their descriptions "
	            "(`FULL_CURRENT_PATH` / `Full path to active file`, `CURRENT_LINE` / `Line "
	            "number of caret`, …) are leftovers by construction; `bun` is the "
	            "reference's own 1x fragment. Phase 60's check is the port's rows and their "
	            "text column against `RunDlg.cpp:491`",
	"run-err": "the box quotes the command that failed, and the two fixtures differ: the "
	           "reference's says `abcmd`, the port's `npp-phase60-no-such-command`. Every "
	           "other word of the two boxes — `ShellExecute - ERROR`, `General failure.`, "
	           "`An attempt was made to execute the below command.`, `Command:`, "
	           "`Arguments:`, `Error Code: 31`, `OK` — is common to both",
	"run-err-empty": "the reference's second box is the *empty command line*, which the "
	               "port has no capture of: its one box is the missing-file case. Windows "
	               "answers an empty line with `Bad format.` and `Error Code: 11`, the port "
	               "answers the missing file with `General failure.` and `31`, and the pair "
	               "compares that one box against both of the reference's texts",
	"idle-band": "the reference's crop is the top of its 860 pt window, so it stops before "
	             "the port's reaches its `Run` menu, and its dark chrome is what Vision "
	             "reads as fragments (`bun`, `ta`, `e`, and `tgols` for `Tools` at "
	             "(610,69)); its title bar carries `[Administrator]`",
	"file-menu": "the reference's crop is 1728x1400 of its whole window top — the menu bar, "
	             "the Recent Files list with its dates and sizes (`2026`, `kb`, `txt`, "
	             "`markdown`), the status bar (`UTF-8`, `Col`, `Ln`, `Windows (CR LF)`) — "
	             "and the port's crop is the popup alone, so the 40 words are the "
	             "reference's window, not its menu. The popup's rows are Phase 78's 566-row "
	             "golden, which is the comparison with teeth",
	"tab-band": "the port's half has the File popup open over the band (`New`, `Open …`, "
	            "`Open Containing Folder`, `Reload from Disk`, `Save All`, …) and the "
	            "reference's is the band with a hovered tab and no popup, so the port's 35 "
	            "extra words are the popup's own rows",
}
for _p in PAIRS:
	if not _p.wordnote:
		_p.wordnote = WORD_NOTES.get(_p.id, "")

# The states `reshoot` reproduces, and the pair each one belongs to. Only states that
# reach a normal window and return to the event loop: the menu-tracking and modal modes
# of Phase 60 block, so their captures stay as they were taken.
# (pair, NPP_QA_PHASEnn, the mode, the archived port capture, the log marker to wait
#  for, and the title of the window to shoot). The title is not decoration: the port's
#  main window is bigger than its Preferences dialog, so without it every one of these
#  states photographs the main window — measured, ten byte-identical captures. The
#  Preferences hook logs `p55-qa: light …`; the Run dialog's line is
#  `p60-qa: Run... mode=dlg client=…`, so its marker is the `mode=` field.
RESHOOTS = [
	("editing1", "54", "edit1", "qa/phase54/01-edit1.png", "p54-qa: edit1 page=", "Preferences"),
	("editing2", "54", "edit2", "qa/phase54/04-edit2.png", "p54-qa: edit2 page=", "Preferences"),
	("pref-light", "55", "light", "qa/phase55/01-p55-light.png", "p55-qa: light ", "Preferences"),
	("pref-dark", "55", "dark", "qa/phase55/02-p55-dark.png", "p55-qa: dark ", "Preferences"),
	("page-dir", "56", "dir", "qa/phase56/1-p56-dir.png", "p56-qa: dir page=", "Preferences"),
	("page-history", "56", "history", "qa/phase56/2-p56-history.png", "p56-qa: history page=", "Preferences"),
	("page-assoc", "56", "assoc", "qa/phase56/4-p56-assoc.png", "p56-qa: assoc page=", "Preferences"),
	("page-lang", "56", "lang", "qa/phase56/5-p56-lang.png", "p56-qa: lang page=", "Preferences"),
	("page-indent", "56", "indent", "qa/phase56/7-p56-indent.png", "p56-qa: indent page=", "Preferences"),
	("page-hilite", "56", "hilite", "qa/phase56/9-p56-hilite.png", "p56-qa: hilite page=", "Preferences"),
	("run-dlg", "60", "dlg", "qa/phase60/1-dlg.png", "p60-qa: Run... mode=dlg ", "Run"),
]

PAIR_COLS = ["id", "phase", "comparable", "ref_w", "ref_h", "port_w", "port_h",
             "client_ref", "client_port", "words_ref", "words_port", "words_common",
             "noise_ref", "noise_port", "words_only_ref", "words_only_port",
             "list_rows_ref", "list_rows_port"]
# The columns that describe the REFERENCE half's extent, and the counts derived
# from it. They are asserted for a `comparable` pair — both halves are the same
# dialog at the same 2x scale, so a width delta there is a defect and the golden is
# the right thing to hold it against.
#
# They are reported, not asserted, for a pair marked `comparable: no`, and the
# reason is in this file's own adjudication of the `main` pair: "the reference is
# the CrossOver window as it happens to sit (860x503pt)". Pinning that number in a
# golden did not pin the port's behaviour, it pinned the owner's window — and on
# 2026-12-15 a 20 pt resize on their side failed the gate (`ref_w 1720->1680`,
# taking `words_ref` and `words_common` with it, because a narrower window shows
# fewer menu and status words). Their window is not the port's defect.
#
# What is still asserted on those pairs is everything about the port's own half
# (`port_*`, `client_port`, `words_port`, …) plus `client_ref` — the reference's
# title-bar inset in points, which is a property of the window system rather than of
# the window's size, and which is exactly the column that fails if a capture is of
# the wrong window. The file's own definition said it first: for a non-comparable
# pair "a width delta means nothing".
REF_REPORTED = ("ref_w", "ref_h", "words_ref", "words_common", "noise_ref",
                "words_only_ref", "list_rows_ref")


def asserted_cols(pair):
    """The columns `measure` fails on for this pair; the rest are reported."""
    if pair.comparable:
        return list(PAIR_COLS)
    return [c for c in PAIR_COLS if c not in REF_REPORTED]


CURRENT_COLS = ["id", "state", "width_vs_ref", "width_vs_archived", "words_lost",
                "words_gained", "words_gained_unattested", "list_rows_archived",
                "list_rows_now", "ok"]


def say(msg):
    sys.stderr.write("%s\n" % msg)


def bad(msg):
    say("FAIL: %s" % msg)


# ---------------------------------------------------------------------------
# reading a capture
# ---------------------------------------------------------------------------

def shot(path):
    return Shot(path)


def client_top(sh):
    """The client area's top, by Phase 75's rule: the first row that is the client's own
    fill and STAYS it for 8 rows. None when the capture has no near-white client (the
    dark-appearance dialogs), which is reported rather than guessed. The row is sampled
    every 37 device px rather than read whole: a finder that reads one pixel column can
    be fooled by one white column of a dark dialog, and reading every column is slower
    for no extra truth."""
    def white(y):
        return all(sum(sh.px(x, y)) > 3 * 250 for x in range(4, sh.w - 4, 37))
    for y in range(4, min(200, sh.h - 20), 2):
        if white(y) and all(white(y + k) for k in (2, 4, 6, 8)):
            return y / 2.0
    return None


def ocr_words(path):
    """Every word Vision reads out of a capture, with the box it read it at, in device
    px: `[(x, y, w, h, word)]`. The geometry is kept because a word's meaning here is
    partly where it is — the word inside a list box is one row of that list."""
    if not os.access(OCR, os.X_OK):
        raise RuntimeError("%s is not built — run `qa/phase75/run.sh tools` first" % OCR)
    out = subprocess.run([OCR, path], capture_output=True, text=True)
    if out.returncode != 0:
        raise RuntimeError("%s failed on %s: %s" % (OCR, path, out.stderr.strip()[:200]))
    got = []
    for line in out.stdout.splitlines():
        if "\t" not in line:
            continue
        box, _conf, text = line.split("\t")
        x, y, w, h = (int(v) for v in box.split())
        for word in WORD.findall(text.lower()):
            got.append((x, y, w, h, word))
    return got


def in_box(x, y, w, h, box):
    """Is the word's centre inside `box` (x, y, w, h in device px)?"""
    cx, cy = x + w // 2, y + h // 2
    return box[0] <= cx < box[0] + box[2] and box[1] <= cy < box[1] + box[3]


def words(path, box=None):
    """What a capture says, as `(entries, rows)`.

    `entries` is the capture's vocabulary with its geometry: `[(word, x, y)]` for every
    word Vision read, deduplicated, in device px — because a word's identity here is
    partly where it is (`fold` compares ink, not letters). `rows` is how many OCR lines
    fell inside `box`, the page's scrollable list: the rows a list shows depend on where
    it is scrolled and on which row of the list beside it is selected, and neither is a
    fact about the two applications. What is a fact is how many rows fit, because the box
    is the same box, so the count is kept and the words inside it are left out of the
    comparison. With no box, nothing is excluded and the count is zero.
    """
    entries, seen = [], set()
    lines_in_box = set()
    for x, y, w, h, word in ocr_words(path):
        inside = box is not None and in_box(x, y, w, h, box)
        if inside:
            lines_in_box.add((x, y, w, h))
            continue
        if (word, x, y) not in seen:
            seen.add((word, x, y))
            entries.append((word, x, y))
    return entries, len(lines_in_box)


def _uniq(entries, mine, theirs):
    """The positioned entries whose word the other side does not show."""
    return [e for e in entries if e[0] not in theirs]


def attested(entries, ref):
    """Which of `entries` the Windows original also shows, at the same place.

    The reference is the referee of a disagreement between the current build and an
    archived capture, but only if the question is asked where the word is. `saved` in the
    Run dialog's combo and `Save...` on its button are one edit apart and two controls
    apart, and a rule that read the letters alone would say the reference asks for the
    combo's text when it is the button it is showing.
    """
    out = []
    for w, x, y in entries:
        if any(near(w, o) and abs(ox - x) <= POS_TOL_X and abs(oy - y) <= POS_TOL_Y
               for o, ox, oy in ref):
            out.append(w)
    return out


def vocabulary(entries):
    """The plain set of words behind a positioned vocabulary."""
    return {w for w, _x, _y in entries}


# ---------------------------------------------------------------------------
# catalogue
# ---------------------------------------------------------------------------

def cmd_catalogue(_args):
    fails = 0
    seen = set()
    say("%-20s %-6s %-11s %s" % ("pair", "phase", "comparable", "the two halves"))
    for p in PAIRS:
        if p.id in seen:
            bad("two pairs share the id %r" % p.id)
            fails += 1
        seen.add(p.id)
        sizes = []
        for side in ("ref", "port"):
            path = p.path(side)
            if not os.path.exists(path):
                bad("%s: %s half does not exist: %s" % (p.id, side,
                                                        os.path.relpath(path, PORT)))
                fails += 1
                continue
            try:
                sh = shot(path)
            except Exception as exc:              # noqa: BLE001 — name the file that failed
                bad("%s: %s half is not a readable PNG (%s): %s"
                    % (p.id, side, os.path.relpath(path, PORT), exc))
                fails += 1
                continue
            sizes.append("%dx%d" % (sh.w, sh.h))
        say("%-20s %-6s %-11s %s vs %s" % (p.id, p.phase, "yes" if p.comparable else "no",
                                           sizes[0] if sizes else "-",
                                           sizes[1] if len(sizes) > 1 else "-"))
    refs = {}
    for p in PAIRS:
        refs.setdefault(os.path.dirname(p.path("ref")), []).append(p.id)
    say("%d pairs, %d reference captures, %d distinct reference folders"
        % (len(PAIRS), len(set(p.ref for p in PAIRS)), len(refs)))
    # The catalogue is only worth anything if it is complete, and completeness is
    # checkable: every reference capture in the repository must be catalogued.
    known = set(os.path.normpath(p.path("ref")) for p in PAIRS)
    orphans = []
    for root, _dirs, files in os.walk(os.path.join(PORT, "qa")):
        # This phase's own evidence directory is not an archive of reference captures:
        # `fresh-reference.png` and `fresh-port.png` are photographs of two windows that
        # are on the screen right now, and `compose` writes its composites beside them.
        # Requiring a pair to own them would be requiring the report to have predicted
        # its own output.
        if os.path.normpath(root) == EVIDENCE or os.path.normpath(root).startswith(
                EVIDENCE + os.sep):
            continue
        for f in sorted(files):
            if not f.endswith(".png"):
                continue
            path = os.path.normpath(os.path.join(root, f))
            base = os.path.basename(root)
            looks_reference = base == "ref" or f.startswith("ref") or "-ref" in f
            if looks_reference and path not in known:
                orphans.append(os.path.relpath(path, PORT))
    if orphans:
        bad("%d reference capture(s) in qa/ that no pair names: %s — a screenshot that "
            "belongs to no pair is a screenshot no report shows"
            % (len(orphans), ", ".join(orphans)))
        fails += 1
    say("catalogue: %s" % ("FAIL (%d)" % fails if fails else "PASS"))
    return 1 if fails else 0


# ---------------------------------------------------------------------------
# measure
# ---------------------------------------------------------------------------

def measure_pair(p):
    r, q = shot(p.path("ref")), shot(p.path("port"))
    er, nr = p.words("ref")
    ep, np_ = p.words("port")
    wr, wp = vocabulary(er), vocabulary(ep)
    cr, cp = client_top(r), client_top(q)
    return {
        "id": p.id, "phase": p.phase, "comparable": "yes" if p.comparable else "no",
        "ref_w": str(r.w), "ref_h": str(r.h), "port_w": str(q.w), "port_h": str(q.h),
        "client_ref": "%.0f" % cr if cr is not None else "-",
        "client_port": "%.0f" % cp if cp is not None else "-",
        "words_ref": str(len(wr)), "words_port": str(len(wp)),
        "words_common": str(len(wr & wp)),
        "noise_ref": ";".join(fold(_uniq(er, wr, wp), ep)[0]) or "-",
        "noise_port": ";".join(fold(_uniq(ep, wp, wr), er)[0]) or "-",
        "words_only_ref": ";".join(fold(_uniq(er, wr, wp), ep)[1]) or "-",
        "words_only_port": ";".join(fold(_uniq(ep, wp, wr), er)[1]) or "-",
        "list_rows_ref": str(nr) if p.list_box else "-",
        "list_rows_port": str(np_) if p.list_box else "-",
    }


def read_tsv(path, cols):
    rows = []
    if not os.path.exists(path):
        return rows
    for line in open(path, encoding="utf-8"):
        if line.startswith("#") or line.startswith(cols[0] + "\t"):
            continue
        fields = line.rstrip("\n").split("\t")
        if len(fields) == len(cols):
            rows.append(dict(zip(cols, fields)))
    return rows


def write_tsv(path, header, cols, rows):
    os.makedirs(os.path.dirname(path), exist_ok=True)
    with open(path, "w", encoding="utf-8") as fh:
        fh.write("# %s — written by qa/phase82/shots.py on %s. %s\n"
                 % (os.path.basename(path), datetime.date.today().isoformat(), header))
        fh.write("\t".join(cols) + "\n")
        for row in rows:
            fh.write("\t".join(row[c] for c in cols) + "\n")


def cmd_measure(args):
    rows, fails = [], 0
    golden = {r["id"]: r for r in read_tsv(PAIRS_TSV, PAIR_COLS)}
    for p in PAIRS:
        try:
            row = measure_pair(p)
        except Exception as exc:                  # noqa: BLE001 — a gate must name the pair
            bad("%s: %s" % (p.id, exc))
            fails += 1
            continue
        rows.append(row)
        g = golden.get(p.id)
        if g is None:
            if not args.bless:
                bad("%s is not in golden/pairs.tsv — bless it, or the catalogue grew "
                    "without the report" % p.id)
                fails += 1
            continue
        drift = [c for c in asserted_cols(p) if g[c] != row[c]]
        if not p.comparable:
            seen = [c for c in REF_REPORTED if g[c] != row[c]]
            if seen:
                say("  %-20s the reference half moved (%s) — reported, not asserted:"
                    " the reference's extent is the owner's window, not the port's"
                    " behaviour" % (p.id, ", ".join("%s %s->%s" % (c, g[c], row[c])
                                                    for c in seen)))
        if drift and not args.bless:
            bad("%s: %s differ(s) from the golden: %s"
                % (p.id, len(drift), ", ".join("%s %s->%s" % (c, g[c], row[c])
                                               for c in drift[:4])))
            fails += 1
            continue
        say("  %-20s %-4s ref %s x %s  port %s x %s  client %s/%s  words %s/%s"
            % (p.id, "cmp" if p.comparable else "crop",
               row["ref_w"], row["ref_h"], row["port_w"], row["port_h"],
               row["client_ref"], row["client_port"], row["words_ref"], row["words_port"]))
    say("%d pairs measured, %d problem(s)" % (len(rows), fails))
    if len(rows) == len(PAIRS) and (args.bless or not fails):
        write_tsv(PAIRS_TSV,
                  "The three measurements of every pair in qa/phase82/shots.py's "
                  "catalogue: device px of each half, each half's client-area top in "
                  "points, and the words each half shows. Re-measured from the images on "
                  "disk, so a replaced or cropped capture fails the gate.", PAIR_COLS, rows)
        say("wrote %s" % os.path.relpath(PAIRS_TSV, PORT))
    say("measure: %s" % ("FAIL (%d)" % fails if fails else "PASS"))
    return 1 if fails else 0


# ---------------------------------------------------------------------------
# reshoot — the current build, in the states the archived port halves came from
# ---------------------------------------------------------------------------

def end_instances():
    """End every instance of this build. A step that launches instances cleans up
    after itself, including on the path where a capture failed: `nppshot port` ends the
    instance it launched, but a state that never announced itself can leave the app up
    while the step moves on, and a leftover instance is not a harmless thing — it is the
    one condition that makes every later launch of this build tree behave in a way no
    harness predicts. Measured on 2026-12-10: `reshoot` said 11 states, 1 problem, and
    the witness after it found 3 instances still running.

    The pattern is anchored at argv[0] for the reason `tools/nppshot.py` gives: an
    unanchored `pkill -f Contents/MacOS/Textoryx` matches any process that merely names
    the bundle in its arguments, and killing the user's editor for making a screenshot
    is not a QA harness.
    """
    subprocess.run(["pkill", "-9", "-f", r"^[^ ]*/Contents/MacOS/Textoryx"],
                   stderr=subprocess.DEVNULL)
    time.sleep(1)


def cmd_reshoot(args):
    os.makedirs(CURRENT, exist_ok=True)
    fails = 0
    for pid, phase, state, archived, marker, title in RESHOOTS:
        out = os.path.join(CURRENT, "%s.png" % pid)
        if os.path.exists(out):
            os.remove(out)
        say("  %s <- NPP_QA_PHASE%s=%s" % (pid, phase, state))
        rc = subprocess.run([sys.executable, NPPSHOT, "port", out,
                             "--env", "NPP_QA_PHASE%s=%s" % (phase, state),
                             "--wait", marker, "--title", title],
                            cwd=PORT, capture_output=True, text=True)
        for line in (rc.stdout + rc.stderr).splitlines()[-3:]:
            say("      " + line[:170])
        if rc.returncode != 0 or not os.path.exists(out):
            bad("%s: nppshot exit %d, %s" % (pid, rc.returncode,
                                             "no capture" if not os.path.exists(out) else ""))
            fails += 1
    # The step's own teardown, run whether or not a state failed: what it leaves on the
    # machine is its own responsibility, not the next step's problem.
    left = subprocess.run(["pgrep", "-f", r"^[^ ]*/Contents/MacOS/Textoryx"],
                          capture_output=True, text=True).stdout.split()
    if left:
        say("  %d instance(s) of the build still alive after the last state (%s) — the "
            "step ends them" % (len(left), " ".join(left)))
        end_instances()
    say("reshoot: %d state(s), %d problem(s)" % (len(RESHOOTS), fails))
    say("reshoot: %s" % ("FAIL (%d)" % fails if fails else "PASS"))
    return 1 if fails else 0


def cmd_compare(args):
    """The current build against the two captures it has to agree with.

    The Windows reference is the authority on geometry: a dialog drawn from the same
    template is the same width, to within the 1 pt a wine border sits inside its rect.

    The archived port capture is the authority on **text**, and the rule is asymmetric
    on purpose. A word the archived capture showed and the current build does not is a
    regression — a label that vanished, renamed or moved out of the shot. A word the
    current build shows and the archived one did not is only a regression if the
    reference does not show it either: if it does, the port has just gained a word the
    Windows original always had, which is the whole point of the exercise. That is
    exactly how Phase 82's own fix arrives in this report — `editing2` gained
    `non`, `printing` and `characters`, because `preference.rc:166` always had them and
    the port did not.

    The reference is the referee of the disagreements in both directions, because an
    archived capture is a witness, not the standard: it records the state its own phase
    left the application in. The Language page is the case that proves the rule. The
    archived capture's language list is scrolled to `YAML`, the current build's starts at
    `ActionScript`, and the words either side shows are therefore almost disjoint — yet
    the reference's own list starts at `ActionScript` too, so the archived capture was the
    outlier and the current build agrees with the Windows original. Gating on the archived
    words alone would have called that a regression and blessed the wrong behaviour.
    """
    rows, fails = [], 0
    golden = {r["id"]: r for r in read_tsv(CURRENT_TSV, CURRENT_COLS)}
    for pid, _phase, state, archived, _marker, _title in RESHOOTS:
        now = os.path.join(CURRENT, "%s.png" % pid)
        if not os.path.exists(now):
            bad("%s: no re-shot capture at %s — run `reshoot` first"
                % (pid, os.path.relpath(now, PORT)))
            fails += 1
            continue
        pair = next(p for p in PAIRS if p.id == pid)
        r = shot(pair.path("ref"))
        old = shot(os.path.join(PORT, archived))
        new = shot(now)
        w_ref = new.w - r.w
        w_old = new.w - old.w
        # The three word sets, each with the page's list box cut out of it (`words`),
        # and the number of rows that box shows — the box's capacity is geometry, its
        # contents are whichever row of the list beside it happened to be selected.
        e_now, n_now = words(now, pair.list_box)
        e_arch, n_arch = words(os.path.join(PORT, archived), pair.list_box)
        e_ref, n_ref = words(pair.path("ref"), pair.list_box)
        v_now, v_arch, v_ref = vocabulary(e_now), vocabulary(e_arch), vocabulary(e_ref)
        _, lost, lost_e = fold(_uniq(e_arch, v_arch, v_now), e_now)
        _, gained, gained_e = fold(_uniq(e_now, v_now, v_arch), e_arch)
        # A word the archived capture showed and the build no longer does is a regression
        # only if the Windows original shows it too: if it does not, the archived capture
        # was holding a state the reference was never in — which is exactly the Run
        # dialog. Its archived half has the fixture's command in the combo, the current
        # build's is empty, and the reference's is empty as well.
        lost = attested(lost_e, e_ref)
        unattested = [g for g in gained if g not in set(attested(gained_e, e_ref))]
        rows_n = (n_arch == n_now if pair.list_box else True)
        ok = (abs(w_ref) <= WIDTH_TOL_PX and abs(w_old) <= WIDTH_TOL_PX
              and not lost and not unattested and rows_n)
        row = {"id": pid, "state": state, "width_vs_ref": "%+d" % w_ref,
               "width_vs_archived": "%+d" % w_old,
               "words_lost": ";".join(lost) or "-",
               "words_gained": ";".join(gained) or "-",
               "words_gained_unattested": ";".join(unattested) or "-",
               "list_rows_archived": str(n_arch) if pair.list_box else "-",
               "list_rows_now": str(n_now) if pair.list_box else "-",
               "ok": "1" if ok else "0"}
        rows.append(row)
        if not ok:
            bad("%s: width vs the Windows reference %+dpx (tolerance %d), width vs the "
                "archived port capture %+dpx, lost %s, gained %s of which %s is not in "
                "the reference, list rows %s then and %s now"
                % (pid, w_ref, WIDTH_TOL_PX, w_old, row["words_lost"],
                   row["words_gained"], row["words_gained_unattested"],
                   row["list_rows_archived"], row["list_rows_now"]))
            fails += 1
        else:
            say("  %-20s width %+dpx vs the reference, %+dpx vs the archived capture; "
                "lost nothing, gained %s%s%s"
                % (pid, w_ref, w_old, row["words_gained"],
                   "" if row["words_gained"] == "-" else " (all of it the reference's own)",
                   "" if not pair.list_box else ", %s rows in its list, %s before"
                   % (n_now, n_arch)))
        g = golden.get(pid)
        if g and not args.bless and any(g.get(c) != row[c] for c in CURRENT_COLS):
            bad("%s: the re-shot numbers differ from golden/reshoot.tsv: %s"
                % (pid, ", ".join("%s %s->%s" % (c, g.get(c), row[c])
                                  for c in CURRENT_COLS if g.get(c) != row[c])))
            fails += 1
    say("%d state(s) compared, %d problem(s)" % (len(rows), fails))
    if len(rows) == len(RESHOOTS) and (args.bless or not fails):
        write_tsv(CURRENT_TSV,
                  "The current build re-shot in each archived dialog state: its device "
                  "width against the Windows reference and against the archived port "
                  "capture, the words it lost against the archived capture (only those "
                  "the reference also shows count), the words it gained, which of those "
                  "the reference does not show, and the rows its list box shows against "
                  "the archived capture's. Written by `shots.py compare --bless`.",
                  CURRENT_COLS, rows)
        say("wrote %s" % os.path.relpath(CURRENT_TSV, PORT))
    say("compare: %s" % ("FAIL (%d)" % fails if fails else "PASS"))
    return 1 if fails else 0


# ---------------------------------------------------------------------------
# fresh — the live reference and the current build, both photographed now
# ---------------------------------------------------------------------------

def cmd_fresh(_args):
    os.makedirs(EVIDENCE, exist_ok=True)
    ref = os.path.join(EVIDENCE, "fresh-reference.png")
    port = os.path.join(EVIDENCE, "fresh-port.png")
    for path in (ref, port):
        if os.path.exists(path):
            os.remove(path)
    rc = subprocess.run([sys.executable, NPPSHOT, "ref", "main", ref], cwd=PORT,
                        capture_output=True, text=True)
    say("  " + (rc.stdout + rc.stderr).strip().splitlines()[-1][:170]
        if (rc.stdout + rc.stderr).strip() else "  nppshot ref: nothing")
    if rc.returncode != 0:
        bad("the reference could not be photographed (%d) — is the CrossOver Notepad++ "
            "running? This step is the report's only pair where BOTH halves are current"
            % rc.returncode)
        return 1
    rc = subprocess.run([sys.executable, NPPSHOT, "port", "boot", port], cwd=PORT,
                        capture_output=True, text=True)
    if rc.returncode != 0:
        bad("the port could not be photographed in state `boot` (%d): %s"
            % (rc.returncode, (rc.stdout + rc.stderr).strip()[-300:]))
        return 1
    say("  " + (rc.stdout + rc.stderr).strip().splitlines()[-1][:170])
    out = subprocess.run([sys.executable, MAINWINDOW, ref, port], cwd=PORT,
                         capture_output=True, text=True)
    log = os.path.join(GOLDEN, "fresh-mainwindow.log")
    os.makedirs(GOLDEN, exist_ok=True)
    with open(log, "w", encoding="utf-8") as fh:
        fh.write(out.stdout)
        if out.returncode != 0:
            fh.write(out.stderr)
    verdicts = {"OK": 0, "ADJUDICATED": 0, "FAIL": 0, "MISSING": 0}
    for line in out.stdout.splitlines():
        for mark in verdicts:
            if line.startswith("  " + mark):
                verdicts[mark] += 1
    say("  mainwindow.py: %s" % out.stdout.strip().splitlines()[-1][:170])
    say("  %d OK, %d adjudicated, %d FAIL, %d missing — the whole report is in %s"
        % (verdicts["OK"], verdicts["ADJUDICATED"], verdicts["FAIL"], verdicts["MISSING"],
           os.path.relpath(log, PORT)))
    if out.returncode != 0:
        bad("the current build's main window has an unexplained delta against the "
            "reference — see %s" % os.path.relpath(log, PORT))
        return 1
    with open(os.path.join(GOLDEN, "fresh.tsv"), "w", encoding="utf-8") as fh:
        fh.write("# fresh.tsv — the live reference and the current build, captured by "
                 "`shots.py fresh` on %s. Verdict counts from qa/phase75/mainwindow.py.\n"
                 % datetime.date.today().isoformat())
        fh.write("ok\tadjudicated\tfail\tmissing\n")
        fh.write("%d\t%d\t%d\t%d\n" % (verdicts["OK"], verdicts["ADJUDICATED"],
                                       verdicts["FAIL"], verdicts["MISSING"]))
    say("fresh: PASS")
    return 0


# ---------------------------------------------------------------------------
# compose — the side-by-side PNGs
# ---------------------------------------------------------------------------

def write_png(path, w, h, rgb):
    """An 8-bit RGB png, filter 0 on every row, zlib level 6. Stdlib only, for the
    reason nppshot.py gives: a report generator that needs a wheel is a report that
    cannot run on a fresh clone."""
    raw = bytearray()
    stride = w * 3
    for y in range(h):
        raw.append(0)
        raw += rgb[y * stride:(y + 1) * stride]
    def chunk(kind, body):
        return (struct.pack(">I", len(body)) + kind + body
                + struct.pack(">I", zlib.crc32(kind + body) & 0xFFFFFFFF))
    with open(path, "wb") as fh:
        fh.write(b"\x89PNG\r\n\x1a\n")
        fh.write(chunk(b"IHDR", struct.pack(">IIBBBBB", w, h, 8, 2, 0, 0, 0)))
        fh.write(chunk(b"IDAT", zlib.compress(bytes(raw), 6)))
        fh.write(chunk(b"IEND", b""))


def blit(canvas, cw, ch, sh, ox, oy):
    for y in range(min(sh.h, ch)):
        src = sh.rows[y]
        row = (oy + y) * cw * 3
        for x in range(min(sh.w, cw)):
            o = (ox + x) * 3
            s = x * sh.bpp
            canvas[row + o:row + o + 3] = src[s:s + 3]


def compose_pair(p, out, gutter=8, frame=(0x60, 0x60, 0x60), back=(0xFF, 0xFF, 0xFF)):
    """The two halves side by side, top-aligned, on a neutral field, with a gutter and a
    hairline frame round each half. No caption is drawn: the report's table row names
    both files, and a caption drawn by hand would be text the reader cannot OCR."""
    r, q = shot(p.path("ref")), shot(p.path("port"))
    w = r.w + q.w + gutter * 3
    h = max(r.h, q.h) + gutter * 2
    canvas = bytearray(bytes(back) * (w * h))

    def rect(x, y, ww, hh, colour):
        """A one-pixel frame: the two horizontal edges, then the two vertical ones.
        Drawn before the halves, so what matters is only that the frame's own pixels
        are the frame colour where the picture does not cover them."""
        for row in (y, y + hh - 1):
            off = (row * w + x) * 3
            canvas[off:off + ww * 3] = bytes(colour) * ww
        for row in range(y, y + hh):
            for col in (x, x + ww - 1):
                off = (row * w + col) * 3
                canvas[off:off + 3] = bytes(colour)

    rect(gutter - 1, gutter - 1, r.w + 2, r.h + 2, frame)
    rect(gutter * 2 + r.w, gutter - 1, q.w + 2, q.h + 2, frame)
    blit(canvas, w, h, r, gutter, gutter)
    blit(canvas, w, h, q, gutter * 2 + r.w, gutter)
    write_png(out, w, h, bytes(canvas))
    return w, h


def cmd_compose(args):
    os.makedirs(EVIDENCE, exist_ok=True)
    if args.only:
        chosen = [p for p in PAIRS if p.id in args.only]
        if not chosen:
            bad("no such pair(s): %s" % " ".join(args.only))
            return 2
    else:
        chosen = PAIRS
    index = []
    for p in chosen:
        out = os.path.join(EVIDENCE, "%s--side-by-side.png" % p.id)
        w, h = compose_pair(p, out)
        index.append((p, os.path.relpath(out, PORT), w, h))
        say("  %-20s %s  %dx%dpx (%s | %s)"
            % (p.id, os.path.relpath(out, PORT), w, h,
               os.path.basename(p.ref), os.path.basename(p.port)))
    with open(os.path.join(EVIDENCE, "index.tsv"), "w", encoding="utf-8") as fh:
        fh.write("# index.tsv — the composed side-by-side images, written by "
                 "`shots.py compose` on %s. Left half is always the Windows reference, "
                 "right half always the port, both at their native 2x.\n"
                 % datetime.date.today().isoformat())
        fh.write("id\tphase\tcomposite\twidth\theight\treference\tport\n")
        for p, rel, w, h in index:
            fh.write("%s\t%s\t%s\t%d\t%d\t%s\t%s\n"
                     % (p.id, p.phase, rel, w, h, p.ref, p.port))
    say("composed %d side-by-side image(s) into %s" % (len(index),
                                                       os.path.relpath(EVIDENCE, PORT)))
    return 0


# ---------------------------------------------------------------------------
# report — the markdown for docs/REGRESSION.md
# ---------------------------------------------------------------------------

def gen_sweep():
    sys.path.insert(0, HERE)
    import sweep
    rows = sweep.read_tsv()
    if not rows:
        # Two different failures that must not be reported as each other: a missing
        # table means the sweep never ran, and a table whose rows are all the wrong
        # width means it ran under an older `sweep.py`. The second one is exactly how
        # a stale golden keeps a report looking fresh, so it gets named.
        raise RuntimeError(
            "%s%s — run `python3 qa/phase82/sweep.py run`"
            % (os.path.relpath(sweep.TSV, PORT),
               " does not exist" if not os.path.exists(sweep.TSV)
               else " holds no row of %d columns, so it predates these columns"
                    % len(sweep.COLS)))
    bad = [r for r in rows if r["ok"] != "1" or r["rc"] != "0"]
    out = ["| harness | covers | steps its summary prints | suite totals | exit | "
           "`FAIL` lines in "
           "its log | the user's settings tree | the summary the harness itself printed |",
           "|---|---|---|---|---|---|---|---|"]
    for r in rows:
        out.append("| %s | %s | %s | %s | %s | %s | %s | %s |"
                   % ("`qa/phase%s`" % r["run"], r["covers"], r["steps"],
                      r["totals"] or "—", r["rc"], r["fails"],
                      r["tree"] if r["tree"] != "unchanged" else "untouched",
                      r["headline"]))
    seen = sorted(set(int(t) for r in rows for t in r["totals"].split(",") if t))
    out.append("")
    out.append("*How long each invocation took is not a column here on purpose.* "
               "`%s` carries a `seconds` column and is rewritten by every sweep, so it "
               "describes the most recent run; the first certification sweep said "
               "`phase73` took 7 min and the second said 11 min with nothing in the port "
               "changed between them, because the duration measures how loaded the "
               "machine was, not what the port did. A table that moves every run without "
               "anything being wrong is a table nobody can diff, so this one holds only "
               "what a reader can check against a log: `%s`."
               % (os.path.relpath(sweep.TSV, PORT),
                  os.path.relpath(os.path.join(sweep.LOGS, ""), PORT)))
    out.append("**%d harnesses, %d of them green, %d failed.** The suite totals column is "
               "every `self-test: ALL <n> checks` line those harnesses printed, so the "
               "row shows the numbers rather than asserting them: %s, which are the two "
               "totals the family has always pinned — **%d** with no corpora loaded and "
               "**%d** with both. `%s` covers seven harnesses because `qa/phase73/run.sh` "
               "is itself the family's regression: it re-runs 66, 67, 68, 70, 71 and 72, "
               "so nine invocations cover fifteen without running six of them twice."
               % (len(rows), len(rows) - len(bad), len(bad), ", ".join(str(n) for n in seen),
                  sweep.WANT_VIEW_PLAIN, sweep.WANT_VIEW_CORPORA,
                  "`" + "`, `".join(r["run"] for r in rows if "," in r["covers"]) + "`"))
    return "\n".join(out) + "\n"


def gen_pairs():
    rows = read_tsv(PAIRS_TSV, PAIR_COLS)
    if not rows:
        raise RuntimeError("no golden/pairs.tsv — run `qa/phase82/shots.py measure --bless`")
    by_id = {r["id"]: r for r in rows}
    out = ["| subject | pair | phase | same window? | reference half | port half | "
           "px (ref vs port) | client top (ref vs port) |",
           "|---|---|---|---|---|---|---|---|"]
    for p in PAIRS:
        r = by_id.get(p.id)
        if not r:
            continue
        out.append("| %s | `%s` | %s | %s | `%s` | `%s` | %sx%s vs %sx%s | %spt vs %spt |"
                   % (p.subject, p.id, p.phase,
                      "yes" if p.comparable else "no — a different extent",
                      os.path.basename(p.ref), os.path.basename(p.port),
                      r["ref_w"], r["ref_h"], r["port_w"], r["port_h"],
                      r["client_ref"], r["client_port"]))
    n_cmp = sum(1 for p in PAIRS if p.comparable)
    same = sum(1 for p in PAIRS if p.comparable and p.id in by_id
               and abs(int(by_id[p.id]["ref_w"]) - int(by_id[p.id]["port_w"])) <= WIDTH_TOL_PX)
    out.append("")
    out.append("%d pairs, %d of them the same window at the same scale on both sides, and "
               "of those, **%d of %d have the same device width to within %d px** — the "
               "template is the same template, so a dialog's width is not a thing the port "
               "gets to approximate. The `client top` column is the reason the heights "
               "differ: a reference capture carries CrossOver's title bar and a port "
               "capture carries AppKit's, and neither application draws the one the other "
               "is wearing. Where the client top is found on both sides the client areas "
               "are the same size; where it says `-` the capture is a dark-appearance "
               "dialog, whose client is not near-white and so is not findable by that rule."
               % (len(PAIRS), n_cmp, same, n_cmp, WIDTH_TOL_PX))
    return "\n".join(out) + "\n"


def gen_text():
    rows = read_tsv(PAIRS_TSV, PAIR_COLS)
    if not rows:
        raise RuntimeError("no golden/pairs.tsv — run `qa/phase82/shots.py measure --bless`")
    by_id = {r["id"]: r for r in rows}
    out = ["| subject | pair | words | list rows | Vision noise | only in the reference | "
           "only in the port | what the leftovers are |",
           "|---|---|---|---|---|---|---|---|"]
    for p in PAIRS:
        r = by_id.get(p.id)
        if not r:
            continue
        noise = ", ".join(x for c in ("noise_ref", "noise_port")
                          for x in r[c].split(";") if x != "-")
        rows_in = ("—" if r["list_rows_ref"] == "-"
                   else "%s / %s" % (r["list_rows_ref"], r["list_rows_port"]))
        out.append("| %s | `%s` | %s / %s | %s | %s | %s | %s | %s |"
                   % (p.subject, p.id, r["words_ref"], r["words_port"], rows_in,
                      noise or "—",
                      r["words_only_ref"].replace(";", ", ") or "—",
                      r["words_only_port"].replace(";", ", ") or "—",
                      p.wordnote or "the two halves show the same words"))
    exact = sum(1 for r in rows
                if r["words_only_ref"] == "-" and r["words_only_port"] == "-"
                and r["list_rows_ref"] == r["list_rows_port"])
    noise = sum(len([w for w in r[c].split(";") if w != "-"])
                for r in rows for c in ("noise_ref", "noise_port"))
    boxed = [r for r in rows if r["list_rows_ref"] != "-"]
    differs = [r for r in rows
               if r["words_only_ref"] != "-" or r["words_only_port"] != "-"]
    crops = [r for r in differs if r["comparable"] == "no"]
    same = [r for r in differs if r["comparable"] == "yes"]
    circles = [r["id"] for r in rows if "o" in r["words_only_ref"].split(";")]
    out.append("")
    out.append("The words are read out of both halves with `tools/nppocr` (Vision) and "
               "reduced to lowercased alphanumeric words, because the two sides punctuate "
               "an ellipsis differently on purpose — Windows writes `...` in its "
               "resources, the port writes the `…` macOS uses — and Vision reads a 2x "
               "glyph as `Save….` about as often as `Save...`. **%d words** then folded as "
               "one rendering read two ways (`pertormance` for `Performance`, `lava` for "
               "`java`, `ired` for a `Red` whose mnemonic underline Windows draws and macOS "
               "does not, `docs/PLATFORM_MAPPING.md:220`), and the fold is deliberately "
               "hard to earn: a word folds only onto a near-miss of it that the other half "
               "shows within 32 px across and 48 px down — the two dialogs' own measured "
               "layout drift — and only onto one that no closer candidate already claims. "
               "A looser rule is exactly what would hide a defect: `characters` and "
               "`character` are one edit apart, and only position keeps the reference's "
               "Editing 2 group title from folding onto the `character` in the checkbox "
               "325 px away in x." % noise)
    out.append("")
    out.append("That leaves the last two columns, and they are **not** empty: only %d of the "
               "%d pairs show exactly the same words, and %d do not, which is printed rather "
               "than tuned away, because every leftover has a reason and the last column "
               "names it. %d of the %d that differ are halves that were never the same "
               "window at the same scale — crops, 1x witnesses, title bars; the `pair` "
               "table's `same window?` column says so, and their geometry is not compared "
               "either — so one half shows words the other does not contain anywhere. Of "
               "the %d that are the same window, the leftovers are four things: the "
               "reference's own radio-button circles, which Vision reads as the letter `o` "
               "and an `NSButton` radio does not draw (%d pairs — %s); glyph runs that "
               "merged on one side and broke apart on the other (`phplasp` for `php` and "
               "`asp`); a fixture one of the two applications was left in — `page-history`'s "
               "`10` is the reference's factory `Max-number`, where the port's QA fixture "
               "seeds another value, and `run-dlg`'s combo box holds the saved user command "
               "its own hook seeds; and **one defect**, `editing2`'s `non`, `printing`, "
               "`characters`: the group title `preference.rc:166` gives that box and the "
               "port's archived capture had stopped drawing it. The `reshoot` table below "
               "is the proof that the shipping build draws it again."
               % (exact, len(rows), len(differs), len(crops), len(differs), len(same),
                  len(circles), ", ".join("`%s`" % i for i in circles)))
    out.append("")
    out.append("And on %d pairs the page holds a scrollable list whose contents are state — "
               "which rows it shows depends on where it is scrolled and on which row of the "
               "list beside it was clicked — so its words are left out of the comparison "
               "and its **row count** is compared instead, and compared between the "
               "archived capture and the current build rather than against the reference, "
               "because the current build's state is the one the harness can reproduce. "
               "Both counts are printed: the Language list holds 13 rows in the reference's "
               "capture and 13 in the port's, and the File Association list 0 in the "
               "reference's, whose three lists are empty and disabled because nothing was "
               "selected, against 14 in the port's, where a category was." % len(boxed))
    return "\n".join(out) + "\n"


def gen_reshoot():
    rows = read_tsv(CURRENT_TSV, CURRENT_COLS)
    if not rows:
        raise RuntimeError("no golden/reshoot.tsv — run `qa/phase82/shots.py compare "
                           "--bless`")
    by_id = {p.id: p for p in PAIRS}
    out = ["| subject | state | width vs the Windows reference | width vs the archived "
           "port capture | words lost | words gained | list rows then / now |",
           "|---|---|---|---|---|---|---|"]
    for r in rows:
        p = by_id[r["id"]]
        rows_in = ("—" if r["list_rows_archived"] == "-"
                   else "%s / %s" % (r["list_rows_archived"], r["list_rows_now"]))
        out.append("| %s | `NPP_QA_PHASE%s=%s` | %s px | %s px | %s | %s | %s |"
                   % (p.subject, p.phase, r["state"], r["width_vs_ref"],
                      r["width_vs_archived"],
                      r["words_lost"].replace(";", ", ") or "—",
                      r["words_gained"].replace(";", ", ") or "—", rows_in))
    good = sum(1 for r in rows if r["ok"] == "1")
    gained = [r for r in rows if r["words_gained"] != "-"]
    out.append("")
    out.append("The archived halves prove what Phases 54-60 measured; this table proves "
               "the **build that ships** still does it. Each state is launched from the "
               "current sources with the same `NPP_QA_PHASE*` hook, photographed by window "
               "id (never activated), and asked two questions: is its width still the "
               "Windows dialog's width, and does it still show the words the capture that "
               "was adjudicated showed? **%d of %d states answer both.** The rule is "
               "asymmetric on purpose: losing a word is a regression, gaining one is only "
               "a regression if the Windows original does not show it either. %d state(s) "
               "gained words — %s — and every gained word is one the reference's own "
               "capture has always shown, which is what the %s row in the table above "
               "says: the port gained `Non-Printing Characters`, the group title "
               "`preference.rc:166` gives and the port had stopped drawing. A dialog that "
               "grew a pixel, lost a label or renamed one fails here rather than in a "
               "report six months later. The last column is the same argument on the two "
               "pages whose words a list's scroll position decides: the current build's "
               "list holds the rows the archived capture's held, and that is the fact "
               "worth gating, because *which* rows they are is whichever category was "
               "clicked."
               % (good, len(rows), len(gained),
                  ", ".join("`%s`" % r["id"] for r in gained) or "none",
                  ", ".join("`%s`" % r["id"] for r in gained) or "—"))
    return "\n".join(out) + "\n"


def gen_fresh():
    path = os.path.join(GOLDEN, "fresh.tsv")
    if not os.path.exists(path):
        raise RuntimeError("no golden/fresh.tsv — run `qa/phase82/shots.py fresh`")
    rows = [l.split("\t") for l in open(path).read().splitlines()
            if l and not l.startswith("#")]
    ok, adj, fail, missing = (int(x) for x in rows[-1])
    log = os.path.join(GOLDEN, "fresh-mainwindow.log")
    first = ""
    if os.path.exists(log):
        for line in open(log):
            if line.startswith("reference "):
                first = line.strip()
                break
    return ("One pair in this report has **both halves photographed today**: the live "
            "CrossOver reference and the current build's main window, each shot by window "
            "id, then run through `qa/phase75/mainwindow.py` — the comparison that owns "
            "the three verdicts this port uses (`OK`, `ADJUDICATED` with a source-level "
            "reason, `FAIL`). It reports **%d OK, %d adjudicated, %d unexplained, %d "
            "missing** over the title bar, the menu and toolbar rows, the tab strip, the "
            "editor, the margins, the status bar and the text each window shows%s. "
            "The whole report, measurement by measurement with its reason, is "
            "`qa/phase82/golden/fresh-mainwindow.log`."
            % (ok, adj, fail, missing,
               " — the captures measured %s" % first if first else "")) + "\n"


BLOCKS = {"sweep": gen_sweep, "pairs": gen_pairs, "text": gen_text,
          "reshoot": gen_reshoot, "fresh": gen_fresh}
DOC = "docs/REGRESSION.md"


def cmd_report(args):
    sys.path.insert(0, os.path.join(PORT, "qa", "phase80"))
    import docs as d80
    # The same marker machinery Phase 80's documents use, reused rather than
    # re-implemented — `replace_block` is what makes "do not edit this table" true.
    d80.NOTICE = ("<!-- generated by qa/phase82/shots.py report — the `%s` block; do not "
                  "edit it, run `python3 qa/phase82/shots.py report --write` -->")
    if not os.path.exists(os.path.join(PORT, DOC)):
        bad("%s does not exist yet — the report's document is part of this phase" % DOC)
        return 1
    original = d80.read(DOC)
    text = original
    drift = []
    for name, gen in BLOCKS.items():
        try:
            body = gen()
        except Exception as exc:                  # noqa: BLE001 — say which block and why
            bad("generated block %s: %s" % (name, exc))
            return 1
        new = d80.replace_block(text, name, body)
        if new == text:
            continue
        if args.write:
            text = new
        else:
            drift.append(name)
    if args.write and text != original:
        with open(os.path.join(PORT, DOC), "w", encoding="utf-8") as fh:
            fh.write(text)
        say("wrote   %s" % DOC)
    for name in drift:
        bad("%s's %s block differs from the data — regenerate with "
            "`python3 qa/phase82/shots.py report --write`" % (DOC, name))
    if drift:
        return 1
    say("ok:   all %d generated blocks in %s agree with the data" % (len(BLOCKS), DOC))
    return 0


def main(argv):
    p = argparse.ArgumentParser(description=__doc__.split("\n")[0])
    p.add_argument("command", choices=["catalogue", "measure", "reshoot", "compare",
                                       "fresh", "compose", "report"])
    p.add_argument("--bless", action="store_true", help="rewrite the golden from the data")
    p.add_argument("--write", action="store_true", help="rewrite the document's blocks")
    p.add_argument("--only", nargs="*", help="just these pair ids")
    a = p.parse_args(argv)
    return {
        "catalogue": cmd_catalogue, "measure": cmd_measure, "reshoot": cmd_reshoot,
        "compare": cmd_compare, "fresh": cmd_fresh, "compose": cmd_compose,
        "report": cmd_report,
    }[a.command](a)


if __name__ == "__main__":
    sys.exit(main(sys.argv[1:]))
