# Phase 74 — the reference's icon tree, in the bundle and on screen

Phase 74 is the phase that stopped the port inventing glyphs. Before it the port carried
**the light half of the Fluent toolbar and nothing else from `icons/dark/`** — 94 icons
whose dark twins exist in the original, drawn in the wrong appearance — plus one invented
glyph (an SF Symbol on the Search Results tab) and three surfaces whose art the original
has and the port simply did not ship. So the deliverable is not "some pictures were
added": it is `tools/extract_icons.py`, which extracts **all 327 files** of
`PowerEditor/src/icons`, and a `--verify` mode that refuses to let any one of them be
unaccounted for.

That gate is strong, and it is still not the point. **An asset the UI never draws is not
ported.** This harness therefore asks the two questions a file check cannot:

* **is the art in the .app the build produced** — not in `Resources/`, which is where the
  extractor wrote it and where a mistake would go unnoticed until someone ships the bundle;
* **does the running application resolve the CURRENT theme's file** — which is the exact
  defect, and which only the process itself can answer.

## Usage

```
./run.sh              every step (~4 min)
./run.sh bundle shots only these steps
./run.sh --list       the step names
KEEP=1 ./run.sh …     leave /tmp/p74-qa in place (the sandboxes and every log)
SHOTS=0 ./run.sh …    skip the five captures
```

Steps: `verify`, `bundle`, `shots`, `suite`.

## What it runs

**`verify`** runs `python3 tools/extract_icons.py --verify` and re-reads its headline
number. The gate walks all 327 reference files, pixel-compares the 316 the port ships, and
names a disposition for the other 11 (`dead` — the reference's own `.rc` registers no such
id; `blank` — `empty.ico` is an empty 16×16 and the view draws nothing; `colour` —
`incrementalBg.bmp` is a solid band fill, not art; `app-icon` — Phase 18's `npp.ico`).
Re-reading the count is deliberate: a `--verify` that stopped comparing anything would
otherwise pass by printing nothing.

**`bundle`** looks inside `Notepad++.app/Contents/Resources` and asks four questions.
Art gets there in two shapes — a lone `foo.png` stays a png, `foo.png` + `foo@2x.png` are
merged into one multi-rep `foo.tiff` — so the walk collects *names*, not files:

1. every `reg-`/`fil-` glyph has its `-dark` twin **and vice versa**. The reference
   registers the same names in both themes (`Notepad_plus.rc:75-127` light, `:177-229`
   dark) and `ImageListSet` builds whichever list it is told to build in full
   (`ImageListSet.cpp:93-96`), so a one-sided name is a glyph the original draws and the
   port cannot. 94 names, 94 twins.
2. **no `std-*-dark` exists.** `TB_STANDARD`'s classic bitmaps have no `_DM` id
   (`Notepad_plus.rc:300-331`) because `ToolBar.cpp:531-540` hands them to `TB_ADDBITMAP`
   outside the image-list machinery the DM lists replace. A dark twin here would be art
   the Windows original does not have — the check exists to keep a future `--force` run
   from inventing one.
3. the four surfaces Phase 74 added are present: `icon-absent`, `more-on-tooltip`,
   `findresult-panel`, and both `about-chameleon`s (shipped now, wired by the
   About-dialog phase).
4. the two themes' art really is two files: the Fluent glyphs' dominant pixel *is* the
   theme's secondary colour, so `reg-copy_off.png` must be `#0078D4`
   (`g_cDefaultSecondaryLight`) and `reg-copy_off-dark.png` `#4CC2FF`
   (`g_cDefaultSecondaryDark`) — measured, not assumed.

**`shots`** captures the five states the art is for, each asserted from the app's own log
line before it is captured, and each with its own claim rather than a shared "it
launched":

| mode | the claim the log line carries |
| --- | --- |
| `light` | `first=reg-new_off` — the band resolved the **light** file |
| `dark` | `first=reg-new_off-dark` — and in the dark theme, the **dark** one |
| `strip` | a non-empty `reason=` — the condition under which the reference draws `icons/moreOnTooltip.ico` (`FindReplaceDlg.cpp:5764-5790`) |
| `finder` | `tab=findresult-panel` — the docked tab draws `IDI_FIND_RESULT_ICON`, not an SF Symbol |
| `incbar` | the incremental band is up, the surface whose light grey is `icons/incrementalBg.bmp`'s `RGB(240,240,240)` |

The two appearance shots then get a pixel verdict from `pngband.py`, which reads the
toolbar's own rectangle (the app logs it as `p74-qa-band:`) out of the png and says
whether the band is a **light band with dark glyphs** or a **dark band with light ones**.
Exact hexes are useless across a screenshot — `screencapture` writes the display's colour
space, so `#0078D4` lands near itself and a literal comparison fails for reasons that have
nothing to do with the port — but the contrast *sign* is exactly the difference between
drawing the theme's own art and drawing the other theme's art onto the wrong band.
Measured on two runs 2026-12-09: `bg-luma=255 darker-than-bg=7852`/`8360` for the light
theme and `bg-luma=32 lighter-than-bg=8701`/`8745` for the dark one — the luma is exact, the
counts move with the band's contents, which is why they are asserted as `> 200` and as a
sign rather than as literals.

**`suite`** runs the startup suite sandboxed. Its `p74` block is the per-glyph comparison
in **both** appearances inside one process — it flips the mode through the same road the
Preferences radio does (`nppGUI._darkmode._isEnabled` + `nppDarkModeRefresh(NO)`, which is
what rebuilds the band's image list), then for every button on the band compares the drawn
pixels against *both* candidate files and requires the theme's own and **not** the other
one's. That "not the other one's" clause is not decoration: all 64 light/dark `_off` pairs
differ (measured over 32 regular + 32 filled), so a pass that quietly resolved the wrong
theme would look identical if the two files could ever match. The step also refuses an
editor-suite total at or below the pre-74 3407, which is how "the block ran and checked
nothing" would show up. The delta is 19 checks: three of the block's twelve assertions sit
inside the appearance × icon-set loop, so each is answered four times.

`strip` also gets a condition, not just a file. The block drives
`setStatusStripReason:` through empty → a reason → empty again and reads the strip's own
answer back through `statusStripShowsGlyph`, because "the asset is in the bundle" and
"the strip draws it exactly when a reason exists" are different claims and only the second
one is what `StatusBarDrawItem:5764` decides.

## Three things this phase learned the hard way

**The tempting assertion was false.** "Every glyph carries the theme's secondary colour"
reads like the definition of the fix and is wrong: 2 of 32 regular and 13 of 32 filled
glyphs are single-colour art *in the reference itself* (`docMap_off`, `open_off`,
`close_off`, `print_off`, the record and the zoom glyphs). The honest per-glyph statement
is about which file the pixels came from, which is what the block now asserts.

**A factory failed Find draws no glyph at all.** Wrap-around ON + match-case OFF +
whole-word OFF is `_isTheMostLaxMode`, and the lax mode passes an *empty* reason
(`findNext` `:3362-3366`), so `_statusbarTooltipMsg` stays empty and
`StatusBarDrawItem` returns at `:5764`. The `strip` mode therefore uses the regex-error
road (`setStatusbarMessageWithRegExprErr`, `:4570-4583`), the branch that always carries a
reason. Measured, not reasoned: the first version of this shot asked for a plain failed
find and correctly drew nothing.

**A QA window has to be raised, and cannot be activated.** The first five captures were of
whatever window happened to be in front, and three of them were byte-identical to each
other. An accessory instance (no Dock tile — AGENTS.md hard constraint 8) can never become
the front application, so `activateIgnoringOtherApps:` is not available at any price:
activation is precisely what makes the Dock insert a tile per activation.
`orderFrontRegardless:` raises the window with no front-application change, which is the
only way to get the shot and keep the Dock clean. The harness sleeps 2 s after the frame
line because AppKit composites on the next run-loop pass.

## Why every launch here is sandboxed

`-settingsDir=<throwaway>` + `NPP_QA_INSTANCE_DIR=<throwaway>` + `NPP_QA_NO_DOCK=1` +
`NPP_QA_SKIP_SELFTEST=1` (except the suite step, which asks for the suite by name), and
SIGTERM to end it, SIGKILL only what ignores that. The user's settings tree, their
`session.xml` and the Dock item count are witnessed before and after, and a run that moves
any of them fails even if every check above passed. One unreproduced early exit of the
suite step (2026-12-09, one run out of six, process gone before the third summary) is the
reason the step now copies its log to `suite-died.log` and prints its tail instead of
reporting "never finished" and deleting the evidence.

## What a green run looks like

```
--- verify: tools/extract_icons.py --verify (the whole reference tree)
    verify: 328 asset(s) pixel-identical to the reference
            316 of 327 reference files shipped as PNGs
            11 carry a disposition
    the reference's icon tree is fully accounted for
    328 assets pixel-identical, exit 0
--- bundle: the art the application actually carries
    Fluent glyphs: 94 names, 94 -dark twins
    icon-absent, more-on-tooltip, findresult-panel, about-chameleon(+dark): present
    dominant pixels: light #0078D4 (g_cDefaultSecondaryLight), dark #4CC2FF (g_cDefaultSecondaryDark)
--- shots: the five states the art is for
    p74-qa: light dark=0 first=reg-new_off
      crop=364,117,1000,672 shot=light.png
      band 2000x52px bg-luma=255 darker-than-bg=7852 lighter-than-bg=0 expect=dark-glyphs -> a light band with dark glyphs
    p74-qa: dark dark=1 first=reg-new_off-dark
      band 2000x52px bg-luma=32 darker-than-bg=0 lighter-than-bg=8701 expect=light-glyphs -> a dark band with light glyphs
    p74-qa: strip text=Find: Invalid Regular Expression reason=Unmatched marking parenthesis ( or \(. …
    p74-qa: finder hits=3 panel=1 tab=findresult-panel
    p74-qa: incbar visible=1 dark=0
--- suite: the p74 checks, in both appearances, in one process
    NppCore self-test: ALL 199 checks passed ✅
    NppBuffer self-test: ALL 159 checks passed ✅
    NppEditorView self-test: ALL 3426 checks passed ✅
    editor suite: 3426 checks (the 3407 baseline + the p74 block)
user's settings tree: identical to before
user's session.xml: unchanged (…)
user's Dock: 23 items, exactly the 23 it started with
Phase 74 QA: all 4 step(s) passed, the user's tree, session and Dock are untouched
```

The five pngs land next to this file: `light.png` and `dark.png` (the band, per theme),
`strip.png` (the Find dialog's strip with its glyph), `finder.png` (the docked Search
Results tab) and `incbar.png` (the incremental band).
