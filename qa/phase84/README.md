# Phase 84 — the docked container's caption and tab strip, on screen

Phase 84 opened because the ledger said the docked container's owner-drawn caption
"**never reaches the screen**: only its subviews reach it" (`docs/PLATFORM_MAPPING.md`
row 398, `docs/HANDOVER.md` open issue 1). Two phases carried that sentence as a known
defect. It did not reproduce: `drawRect:` runs, and its pixels land. What the sentence was
protecting was not a defect but a **gap in the instruments** — the suite's 3,457 checks
are behavioural, and every screenshot harness in the repository measures windows and
dialogs, never a docked panel's chrome. Nothing in the tree could disagree with the claim,
which is why it survived being wrong for two phases.

So the deliverable is the instrument as much as the drawing. The port now reports the
rects it paints (`NPP_QA_PHASE84`, `NppDockingManager.mm`), and this harness reads the
colour that landed there — because measuring a caption whose position the harness *guessed*
proves nothing about the program.

Five real defects were found against `DockingCont.cpp` once the pixels could be read, and
all five are fixed:

| # | what the port did | the reference | where |
|---|---|---|---|
| 1 | framed the caption in **both** states, so an active dark caption drew a gray grid around a filled rect | the grid is in the `else` branch only — an **active** caption is filled and unframed | `DockingCont.cpp:513-533` |
| 2 | framed the caption's **outermost** column and row | the polyline runs on the **shrunk** rect: rows 0 and h-2, columns 0 and w-2, leaving the last column and row to the container's own erase | `:520-530` |
| 3 | drew the dark close button as the **12×12 bitmap**, left-aligned | the dark theme draws the glyph **"✕"** with `DT_VCENTER \| DT_CENTER` over a **15pt** box (`rc.left = right - 12 - 3`) | `:556-575` |
| 4 | drew the dark tab strip as the light strip's contents | the dark theme owns the tab control's `WM_PAINT`: fill with the dialog brush, `rcItem.right -= 1`, `OffsetRect(0, +4)`, `getEdgePen` separators at `left-1` (first tab) and at `right` (every tab), item clipped to the moved rect | `:655-753` |
| 5 | sized tabs from the text with **no ceiling**, so two 119pt tabs ran past a 200pt container's right edge | `TabCtrl_SetItemSize(2 * tabDpiPadding, tabDpiPadding)` caps the item at **44pt**; `TCM_SETMINTABWIDTH` floors it at 22; `SetPadding(11)` is inert without `TCS_MULTILINE`, which the control does not have | `:1084-1087`, `DockingGUIWidget.rc:31-32` |

Defect 5 is the one the pixel harness caught that no amount of reading the source
surfaced: the tab rects were self-consistent, and only reading them back against the
container's own rect showed them leaving it.

## Usage

```
./run.sh                    every step (~4 min)
./run.sh pixels suite       only these steps
./run.sh --list             the step names
KEEP=1 ./run.sh …           leave /tmp/p84-qa in place (the sandboxes, every log, every .px read-out)
```

Steps: `geometry`, `interact`, `pixels`, `suite`.

Run from anywhere; it `cd`s to the port root because the C++ suite opens
`Resources/localization/english.xml` through a cwd-relative path.

## What it runs

**`geometry`** launches the port twice (`NPP_QA_DOCK=tabs`, once with
`NPP_QA_PHASE74=dark`) and reads `p84: container checks 34/34 ok` — the container's own
`qa84LogChecks`, asserting the caption rect, the text zone (`width - 19`), the close box
(12×12 at `y=3` light, 15×18 at `y=0` dark), the eleven `isInRect` hit zones, the strip's
24pt height at `height - 26`, the client host at `y=20`, and the tab row's tiling. The
expected numbers are **restated from the reference's constants**, not read back from the
`kCaptionH`-style constants the drawing uses: a check that quotes the formulas under test
moves with them, and a check that cannot disagree with the code is not a check.

**`interact`** launches once with `NPP_QA_PHASE84=interact` and drives the container's real
`mouseDown:`/`mouseUp:`/`mouseDragged:` with synthetic `NSEvent`s carrying the same
`locationInWindow` and `clickCount` the WindowServer would deliver, then reads
`p84: interaction checks 15/15 ok`:

* a tab click selects that tab and shows its panel (`selectTab`, `:1561-1660`);
* a caption double-click floats **all** the container's panels into one new float
  (`DMM_FLOATALL`, `:349`) and the same click on the float docks them back (`DMM_DOCKALL`,
  `:1174`) — and the container you clicked is *not* the object to assert on afterwards,
  because `toggleVisWidget` (`:836-893`) moves the widgets and empties the source, so the
  checks follow the **panel** to whichever container holds it now;
* a tab-strip double-click moves the **active** panel alone (`DMM_FLOAT`, `:779`), leaving
  its sibling docked and both containers on one tab (hence no strip);
* a drag off a tab starts the gripper with `_startMovingFromTab` set (`:821-829` →
  `initTabInformation` `:908`), then cancels it;
* the close button closes the panel under it (`:337` → `DMM_CLOSE` → `DMN_CLOSE`).

**`pixels`** captures the four states — light, dark, light-active, dark-active — through
`tools/nppshot.py` (window-id capture, nothing activated), and reads each back with
`checkpx.py` **at the rects the port reported**, 92 checks in total:

* the caption's modal colour is the brush the reference picks for that theme and state;
* the grid is on rows 0 and h-2 and columns 0 and w-2 when inactive, and absent when
  active, and never on the caption's last column or row;
* the caption's text lands in the `w-19` text zone;
* the close button's ink is a 12pt square pinned 3pt below the top (light) or centred in
  the 15×18 box (dark) — the two are tellable apart, so a port that drew the bitmap in the
  dark theme would fail;
* the tabs share one whole-point width inside the 22…44 clamp, tile the strip with no
  gaps, are 22pt tall at the strip's bottom, **stay inside the container**, and each
  carries its 16pt icon;
* dark only: an edge-pen column sits at the tab boundary (`rcItem.right` after `-= 1`).

Pairs carry what one capture cannot: the active caption's brush against the inactive
one's (`getCtrlBackgroundBrush` over `getBackgroundBrush`, `COLOR_ACTIVECAPTION` over
`COLOR_BTNFACE`), and the dark tab content starting **3pt lower** than the light one's —
the strip's `OffsetRect(0, scale(CAPTION_GAP * 2))` = +4 minus `drawTabItem`'s dark
`OffsetRect(0, -1)` = net +3. No colour is compared to a literal: a display colour space
sits between the program and the png, so every test is a sign, a contrast or a difference.

**`suite`** pins `NppCore ALL 199`, `NppBuffer 159`, `NppEditorView 3460` with no `FAIL:`
line. Phase 84 changes how the caption and the tabs **draw**, and the docking suite is
behavioural, so a total that moved would mean the phase reached further than it claims.

## What it does not check

* **the light theme's tab shapes.** `TCS_OWNERDRAWFIXED` means comctl32 still draws the
  tab *shapes* (the trapezoid outlines and the selected tab's raised edge) and the
  reference only owner-draws their contents. Those shapes are not in the reference's
  source, so they cannot be ported from it — the port's rectangles are the documented
  Tier-4 adaptation, recorded in `NppDockingContainerView.h` and `docs/PLATFORM_MAPPING.md`.
* **the tab strip's scroll arrows**, which comctl32 shows when the tabs overflow a narrow
  container. With the 44pt cap that needs five panels in a 200pt dock; the port clips
  instead, and `pixels` fails if the tabs ever leave the container again.
* **the float window's title bar as a caption.** The reference hides its internal caption
  when floating (`:98`) because the float carries a native `WS_CAPTION`; the port's
  borderless float keeps the internal strip and insets the client below it. `captionRect`
  is that strip; `captionScreenRect` follows `getCaptionWnd` and is the whole float, which
  is what the gripper hit-tests.

## Hygiene

Every launch is a sandbox (its own `-settingsDir`, its own `NPP_QA_INSTANCE_DIR`,
`NPP_QA_NO_DOCK=1`, `NPP_QA_SKIP_SELFTEST=1`, `-nosession`), captures never activate or
raise anything, and the user's settings tree, `session.xml` and Dock are witnessed before
and after: a run that moves any of them fails even if every check above passed. The one
pattern anything here kills is `^[^ ]*/Contents/MacOS/Textoryx`, anchored at `argv[0]` so
it cannot reach a process that merely names the bundle, and it cannot reach the CrossOver
reference (`winewrapper.exe`, `wineserver`, `Menu Helper`).
