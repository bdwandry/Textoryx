# Phase 75 — the port's window against the reference's, on screen

Every phase before this one asked *does the behaviour match*. Phase 75 asks *does the
window match*, and answers it by measuring both applications' pixels.

This directory holds the questions. The engine is in `tools/` — Phases 76–83 compare
screens too, and a harness that lives inside one phase's directory gets rewritten
eight times.

```
run.sh                the harness: tools · boot · fixture · diff · suite
mainwindow.py         the main-window comparison: structure, distances, colours, text
bootdoc.py            what the window opens with, in both modes (empty and fixture)
ref/main.png          the reference, as measured (refreshed from a live reference when one is up)
port/boot.png         the port, launched with nothing but the sandbox
port/demo-doc.png     the port, launched with NPP_QA_DEMO_DOC=1
```

## What the phase found, and what it changed

**One real defect, and it was the largest visual difference in the application.** Every
launch of the port opened 11 lines of the Phase-3 syntax-highlighting demo. The
reference opens an empty document: `FileManager::newEmptyDocument()` (`Buffer.cpp:1882`)
builds a title-only buffer, and `NewDocDefaultSettings::_lang` is `L_TEXT`
(`Parameters.h:501`) — which is exactly why the reference's status bar reads
`Normal text file · length: 0 · lines: 1` while the port's read
`C++ source file · length: 306 · lines: 11`.

That 306 is history, and `bootdoc.py demo` no longer prints it: the demo's first line
was `// Notepad++ for macOS — Phase 3 syntax highlighting demo`, and Phase 97's rename
made it `// Textoryx — Phase 3…`, 11 bytes shorter, so the fixture now reads
`length: 295 · lines: 11`. The count is not typed in that file either — it is measured
from `installStartupDemoDocument()`'s own literal, because a fixture check whose oracle
is a copy of one capture's reading goes stale the day the document's text moves, which
is exactly what happened here.

The boot comment here had justified that as "an empty session keeps the demo document,
like Windows with no session.xml". Windows with no session.xml keeps an *empty*
document. That is the whole delta.

The fix is not a deletion. The demo has been the boot document since Phase 3 and the
suite grew on top of it — it is the Phase-23 restore source and the text dozens of
blocks compare against — so it is what it actually is now: a **fixture**.

```objc
BOOL NppQaDemoDocumentRequested(void)   // AppDelegate.mm, next to the other two seams
{
	return [NSProcessInfo.processInfo.environment[@"NPP_QA_DEMO_DOC"] isEqualToString:@"1"]
		|| NppSelfTestRequested();
}
```

`-installStartupDemoDocument` holds the old block verbatim, called from the boot under
that predicate. A suite launch sees exactly the document, language, save point and
lexer state it always saw (3460 checks, unchanged); a launch that asks for no fixture
gets the document the reference gets. `boot` and `fixture` in `run.sh` assert both
halves of that sentence, because only the second half protects the suite.

## Why this is not a pixel diff

A pixel diff between a Win32 application rendered by CrossOver and a native AppKit
application differs at every pixel, and almost none of the difference is the port's. A
harness that reports all of it as failure teaches nobody to read it, and the deltas that
*are* the port's get lost. So every measurement in `mainwindow.py` is a **feature with a
named finder**, and every comparison carries an **adjudication** — the source-level fact
that decides whose delta it is:

| verdict | meaning |
|---|---|
| `OK` | agrees within tolerance |
| `ADJUDICATED` | differs, and the reference's own source or a documented mapping explains it; printed with the reason, so the reason can be checked |
| `FAIL` | differs and nothing explains it — the phase's work |

The current run: **0 FAILs**, 6 adjudications, everything else OK.

| delta | ref | port | adjudication |
|---|---|---|---|
| title bar | 29pt, `#303030` | 28pt, light | CrossOver draws the reference its own title bar; no macOS app draws `#303030` in light mode. Neither application draws its own title bar |
| tab strip fill | `#F5F5F5` | `#F0F0F0` | the strip's face is `COLOR_BTNFACE` = `0x00F0F0F0`. The port has the source's value; Wine renders the brush lighter |
| status bar fill | `#F5F5F5` | `#F0F0F0` | the same brush, the same reason |
| line height | 15pt | 10pt | Win32 Scintilla renders a point size at `MulDiv(pt, 96, 72)` device px, the Cocoa port at points. Same number to `SCI_STYLESETSIZE` on both sides (`ScintillaEditView.cpp:895-897` vs `NppEditorView.mm:1689`) |
| line-number margin | 32pt | 27pt | both compute `8 + nbDigits * TEXTWIDTH("8")` (`ScintillaEditView.cpp:3611`, ported verbatim as `-updateLineNumberWidth`). The shared `+8` agrees; the digit width is a text measurement, so it moves with the DPI convention |
| status bar height | 25pt | 22pt | the height is nowhere in the reference's source — the Win32 status control computes it from its font. The port's 22pt is `kBarHeight` (`NppStatusBarView.mm:24-26`), the themed Win32 value; Wine's control adds ~3pt to its rows generally |

And the checks that had to **agree**, because they are not font- or DPI-dependent:

* the structure — title bar, menu row, toolbar row, tab strip, editor, status bar, in that order, on both;
* the toolbar icons' ink — 15pt against 15pt, so neither side is drawing the small set at 18 or 24;
* the toolbar band and the tab strip heights — 22/21pt and 25/24pt;
* the gap between the menu row and the toolbar row — 6pt against 6pt, the one upper-chrome measurement free of both the title bar and the fonts;
* the **fold margin — 25pt against 25pt to the pixel**, the one horizontal measure that must agree absolutely between two windows of different sizes;
* the caret line's colour — `#E8E8FD` on both;
* the status bar's first divider from the right edge — 48.5pt against 46.5pt, the INS/OVR part being right-anchored;
* the text — the same thirteen menu labels, the same eight status parts, the same `new 1`.

Two of the adjudications were only settled *after* the measured line-height ratio
(1.50) was compared against the 96/72 convention (1.33) and the margin's `+8` was
subtracted to leave 8.00pt against 6.33pt. Adjudications are not free here: each one is
a measurement, then a trip to the source, then arithmetic that has to close.

## Measuring, not looking

No capture in this phase was ever read into the conversation as an image. Screenshots
are the most expensive thing an agent can put in its context, and the phase's budget was
30; the whole comparison ran on band models, column runs, colour histograms and Vision
text — numbers — and cost single-digit captures. That is the reason `mainwindow.py`
exists in the shape it does: **it prints conclusions with evidence, so a person can
check the reasoning without spending a screenshot.**

The finders are the part worth reading. Three of them were wrong the first way and are
commented as such, because a wrong finder is worse than no finder:

* `client_top` returned 1pt for the port's light title bar, which made the menu row look
  23pt too high. The bands are now chosen by **role, from the tab strip upward**.
* `margins` reported the row's last run — the far right of the window — and compared an
  857pt "margin block" with a 58pt one. It now stops at the text area, and stitches a
  margin back together across its own 1px divider (tolerance 2, so `#E4E4E4` and
  `#E0E0E0` stay two margins).
* `status_parts` compares **substrings**, not Vision's word boxes: Vision split the
  reference's bar into two boxes and the port's into seven, and read `Ln:` as `La:` and
  `File` as `Eile`. Comparing box sets would have compared Vision, not the application.

## Capturing without touching

`-l<window id>` asks the window server for *that window's* bits. So:

* the reference is never activated, raised, moved or clicked. It stays exactly where the
  user left it, and the harness never needs the user's permission to drive their app;
* the port never needs an activation to come to the front, and an activation is precisely
  what puts a tile on the Dock (AGENTS.md hard constraint 8). Accessory launch, capture
  by id, terminate;
* window identity is keyed on **pid, not owner name** — the CrossOver reference's owner
  name is literally `Notepad++`, the same name the port answers to, and `tools/nppshot.py`
  excludes the port's own pids when it picks the reference.

Reference states that would need the user's app *driven* (dialogs, menus, docked panels)
are not in this phase's live path: Phases 54–60 already stored 20 reference captures, and
`qa/phase5x/parity.py` compares against them. This phase compares the two main windows,
which is the state both sides reach without being touched.

## Running it

```sh
./qa/phase75/run.sh              # all five steps, ~4 min
./qa/phase75/run.sh tools boot   # or a few
./qa/phase75/run.sh --list
```

`NOLIVE=1` compares against the stored `ref/main.png` instead of refreshing it; `KEEP=1`
leaves `/tmp/p75-qa` behind. Requires screen-recording permission for the terminal (the
`tools` step fails loudly if `nppshot.py list` sees no windows) and a built
`Textoryx` scheme. The `tools` step rebuilds `cgwinlist` and `nppocr` if they are
missing, so a fresh clone can run the phase.

The harness witnesses the user's settings tree, `session.xml` and Dock before and after,
and ends every instance it starts; a run that moves any of them fails even if every
check passed. The last full run: **5/5 steps, Dock 23 throughout, user tree and session
identical, 0 instances left.**
