# Phase 90 — the menu bar draws one highlight box, on the title the user is on

## The report

> "After I click on any of the menus, **File** stays highlighted blue."
> — user report, 2026-12-13, with a screenshot: the frame, the pointer over
> Search, and File wearing the system-highlight box.

The screenshot showed the box in the state the reference can never be in. Windows
has one menu-active item at a time: the one under the pointer while a dropdown is
open, the one the keyboard had moved to after F10. A bar that wears two boxes is
drawing a box on a menu nobody touched — and in the screenshot the dropdown was
already closed, so the stray box had survived it.

## The cause, in one line

`-[NppMenuBarView becomeFirstResponder]` said:

```objc
if (_focusIndex == NSNotFound)
    _focusIndex = 0;                 // ref: F10 lands on the first title
```

The comment describes a real reference behaviour — F10 puts the keyboard on the
first menu — but it was attached to the wrong event. AppKit hands first-responder
status to whatever view a click lands on, and this bar accepts first responder on
purpose: Windows' menu bar keeps the keyboard after a click, which is what
`-releaseFocus` hands back. So **every click on the bar ran that line**. The click
had already set the *active* title to the one actually pressed, and the line added
a *focused* title of 0.

Phase 79 had made the two states look identical, correctly — Windows draws its
keyboard-active menu-bar item with the same system-highlight box, so `drawRect:`
bands a title for either state. That is exactly what turned a stale index into a
visible defect: **active 6 + focused 0 = two blue boxes**, one of them on File, and
nothing ever cleared the focus when the dropdown closed.

The right of the bar was never involved by accident, not by care: a shortcut's
focus index is `_titles.count + which`, never 0, so the stray default could only
ever light File. That is why the report always said File.

## The fix

`Sources/App/NppMenuBarView.mm` — the default is gone from `-becomeFirstResponder`.
Becoming the first responder invents no box. The keyboard route is the one that
asks for a box and it says so directly: `-focusFromKeyboard` (the port's Ctrl+F2
for the reference's Alt and F10) sets index 0, and the arrow keys reach it through
`-_clampedFocus`.

The same file gained the rule the painter uses, as one method:

```objc
- (NSArray<NSNumber *> *)highlightedTitleIndexes;   // active title, or focused one
```

`-drawRect:` asks it instead of re-deriving the pair, so the picture and the answer
a harness reads cannot drift apart. Its sibling
`-highlightedTitleIndexesWhileOpen` records the same value for every title the
tracking loop opened. That second one exists only because the loop is **modal**: a
harness that clicks a title cannot run a line of code while the dropdown is up, and
"exactly one box, on the title I clicked" is a claim about the open state. The list
is cleared when a session starts, so a record is that session and nothing older.

## What the harness does

`run.sh` has two steps.

**`bands`** runs the seam (`NPP_QA_PHASE90`, `-[AppDelegate _qa90Act]`) and compares
every row of `expected.txt`. The seam:

1. reports the idle bar — nothing banded, and the bar is not yet the responder;
2. drives the keyboard route — Ctrl+F2 bands File, Right **moves** the one box to
   Edit rather than adding a second, Escape clears it. This is the row that keeps
   the fix from being "no box ever";
3. presses the bar at three titles — Search (6), File (0) and Settings (12, the
   last of 13) — and reports, for each, how many dropdowns the loop opened, the
   most boxes any record taken while it was open held, which titles those boxes
   were on, and what is banded after it closes.

The press goes in through `-[NSWindow sendEvent:]` with a synthesized
`NSEventTypeLeftMouseDown`, **not** by calling `-mouseDown:` directly: the hit test
and the first-responder change that cause this defect are AppKit's own, and a direct
call would have skipped both — that is how the first attempt at this harness missed
the defect entirely while the user's screenshot showed it plainly. It also does not
use `CGEventPost`: measured 2026-12-13, an in-process post is dropped, the app has
no Accessibility grant, and a harness that needed one would be asking the user to
grant it. The press does not return until the dropdown closes, so the release and
the Escape are queued from a second thread first, the way a real click's are.

**`suite`** runs the three suites with the totals pinned at 199 / 159 / 3460.

## The pre-fix run — the harness catches it

The same `run.sh`, against a build with the removed line put back (2026-12-13):

```
--- bands: the bar bands one title, the one the user is on
    7 row(s) reported against 7 expected
FAIL: open-bands-max: expected 1, got 2
FAIL: open-union: expected 6, got 0,6
FAIL: after: expected none, got 0
FAIL: after: expected none, got 0
FAIL: open-bands-max: expected 1, got 2
FAIL: open-union: expected 12, got 0,12
FAIL: after: expected none, got 0
FAIL: bands: the report does not match expected.txt (see above)

Phase 90 QA: 1 problem(s) — see above
```

The seam's own rows say it more plainly:

```
p90: click6  ... open-bands-max=2 open-union=0,6  after=0
p90: click0  ... open-bands-max=1 open-union=0    after=0
p90: click12 ... open-bands-max=2 open-union=0,12 after=0
```

Click Search and the bar wears two boxes, on Search and on File. Click Settings and
it wears two, on Settings and on File. Click File and the count is one — which is
why nobody reported this as "two boxes": with File the stray box hides inside the
correct one. And `after=0` in all three rows: the box on File is still there once
the dropdown has closed, which is the picture the user sent.

## After the fix

```
--- bands: the bar bands one title, the one the user is on
    7 row(s) reported against 7 expected
all 7 rows say the bar bands one title, the one the user is on
    (Dock after bands: 23, started at 23 · user's config.xml 7743828794cf52c2b1e5b61210e66b46)
--- suite: the three suites, unchanged totals
    NppCore self-test: ALL 199 checks passed ✅
    NppBuffer self-test: ALL 159 checks passed ✅
    NppEditorView self-test: ALL 3460 checks passed ✅
    totals pinned: 199 / 159 / 3460

Phase 90 QA: all 2 step(s) passed, the user's tree, session and Dock are untouched
```

Measured 2026-12-13, `Debug` build. Every launch is a sandbox (`-settingsDir`,
`NPP_QA_INSTANCE_DIR`, `NPP_QA_NO_DOCK=1`, `NPP_QA_SKIP_SELFTEST=1`), and the run
witnesses the user's settings tree, `session.xml` and the 23-item Dock before and
after. Nothing here touches the CrossOver reference; the only processes any step may
kill are ones whose executable path is this build tree's own.
