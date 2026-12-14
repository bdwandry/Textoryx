# Phase 93 — File ▸ Open came back; the popup that had carried the row did not

## The report

> "The app just hard crashed when I click on "File" --> Clicked "Open". So
> please fix this. I'm worred other menu items in the app bar will break."
> — user report, 2026-12-13 18:37, with a screenshot of Xcode's debugger paused
> inside `-[NppCommandDispatcher fileOpen]`.

The Open panel was innocent. It was measured first, on its own, from the same
build, and it opens and closes. What killed the process was the popup that had
carried the row.

## What actually died

Four things, each of them right on its own:

1. `-[NppMenuPopupController _trackMenu:…]` ends. Its teardown is correct: order
   out every level window, then `[_levels removeAllObjects]` — the menu is over.
2. It then sends the chosen row's action. Deliberately *after* the teardown, so a
   dialog the command opens is not buried by the parent's restore (Phase 89).
3. `-[NppCommandDispatcher fileOpen]` enters `-[NSOpenPanel runModal]`
   (`NppCommandDispatcher.mm:6936`).
4. That modal loop services the display the ordered-out popup still carries:
   `-[NppMenuPopupHostView drawRect:]` (`NppMenuPopupController.mm:177`) →
   `-[NppMenuPopupController drawLevel:0]` → `_levels[0]` on an empty array →
   `-[__NSArrayM objectAtIndexedSubscript:]` raises `NSRangeException` →
   uncaught through AppKit's draw pass → the process dies. Measured on a build
   without the guard: gone within a second of the click, launcher status **133**,
   and no `.ips` written.

`orderOut:` does not clear a display flag a window already has, and the level's
host view keeps its `levelIndex`. So AppKit may ask a dead level to repaint at any
later moment it wants that window recomposed — and the panel's modal loop is the
moment. The window server's own list is the proof that the window outlives the
menu: after a successful File ▸ Open, the popup's **layer-101** window
(`364,167 279x371`) is still listed on screen beside the panel
(`424,173 880x448`, layer 8) and the frame (layer 0).

## The fix

One guard, at the one paint entry (`NppMenuPopupController.mm:1083`):

```objc
if (i < 0 || (NSUInteger)i >= _levels.count)
	return;
```

A painter asked to draw level *i* of a menu that no longer exists has nothing to
draw. That is the whole change — 27 lines of this file are the comment above it.

It belongs here and nowhere else, and that is measurable rather than asserted:

* `drawLevel:` has exactly **one** caller, `NppMenuPopupHostView -drawRect:`
  (`grep -rn "drawLevel:" Sources/`), so this is the only paint door.
* The controller is the one object behind every owner-drawn popup in the app —
  `NppMenuBarView.mm`, `NppToolbarView.mm`, `NppContextMenuBuilder.mm` — so the
  thirteen menu-bar titles, the toolbar's two menus, the tab-strip and tray popups
  and the context menus all take this path. Every row of every menu shared the
  defect, which is the answer to the report's second sentence.
* The other two `_levels[(NSUInteger)i]` sites (`:691`, `:776`) are bounded: `:776`
  indexes only what `_levelIndexAt:` just returned from `count-1 … 0`, and `:691` is
  reached only from the tracking loop, which runs while the levels are live.
* Nothing in `fileOpen` needed changing. The panel was never the defect.

## Every span, measured

| the span | how it was driven | with the guard removed | with the fix |
|---|---|---|---|
| the panel alone (`+openPanel`, the five properties, the presentation) | `panel` | **passes** | passes |
| the row's action, no popup in front of it (`nppInvoke:`, the toolbar's and the key-equivalent's path) | `command` | **passes** | passes |
| the whole road, **by keyboard** (type-ahead `O`) | `menu` | **passes** | passes |
| the whole road, **by pointer** (real click on the row) | `click` | **dies** | passes |
| four rows, four menus, one shared paint path | `rows` | passes | passes |

The third row is the finding of this phase, and it is the reason the harness has
four modes instead of one: **the keyboard road does not reproduce the defect.** It
passes with the guard removed. What the pointer adds is a hover, and a hover marks
the level's view dirty — the tracking loop queues a repaint of the level, and the
teardown then empties that level out from under the queued repaint. Type-ahead
closes the popup without queueing one.

A harness that had stopped at the keyboard road would have printed four green rows
and declared the bug fixed while it was still there. `click` is the step that
holds the claim, and it is the reason the harness posts a real pointer event.

## Why the report named `fileOpen`, and why there was no crash report

The throw happens with the panel's modal loop on the stack — below it in the
frames, above everything else. That is where a debugger stops and where a crash
report would have pointed. The panel is where the screenshot was, and the panel
was innocent: the popup is the frame further down.

There was no crash report to read, and that is not an oversight: a process paused
in a debugger has not died, and macOS wrote nothing for the runs that did die.
The newest `Notepad++-*.ips` on this machine is from 12:22 the same day and belongs
to a different defect (Phase 71's QA seam). That absence is why this phase's
deliverable is a gate rather than an essay: the road is now driven on every run.

## The three boxes, and whose crash they were

The owner's screenshots from the evening also showed three dialogs:

| box | the text | where it comes from |
|---|---|---|
| 1 | "Unknown Exception" / "An exception that we did not yet found its name is just caught" | `NppCrashRecovery.mm:188`, `:213` — the port's `catch (...)`, the reference's wording verbatim |
| 2 | "Recovery initiating" / "Notepad++ will attempt to save any unsaved data…" | `NppCrashRecovery.mm:93` |
| 3 | "Recovery success" / "…you can find the results at …" | `NppCrashRecovery.mm:104` |

Those are the product's real crash recovery, faithful to `winmain.cpp` (Phase 71),
and they were **not** scripted by me. They were the port reacting to a crash — and
the crash was mine, not the user's: the first version of this phase's seam asked
the shared `NSOpenPanel` for a favour from a detached thread. AppKit does not
allow that, the throw reached the crash handler, and the handler did exactly what
it is written to do. The code was wrong, the boxes were correct, and the seam was
rewritten: its observer thread now asks the WindowServer (CoreGraphics) and never
touches AppKit. Nothing was left on the owner's screen.

## What this phase taught the harness about itself

Each of these made a gate lie, or nearly, and all are recorded where the code is:

* **A seam must not touch AppKit from a detached thread.** Above. The rule is now
  in the seam's own comment, with the three dismissed attempts.
* **A main-queue block does not run while `-runModal` owns the thread, and a
  synthetic key with `windowNumber:0` does not reach a panel's modal loop.** Both
  were tried as ways of dismissing the panel; the first left it sitting on the
  owner's screen, the second did nothing. So the panel is left open on purpose and
  the harness ends the instance once it has read the markers.
* **The window server keeps an ordered-out window in its on-screen list** (the
  layer-101 popup above) **and keeps windows of processes that have exited.**
  Counting "every window of this pid" says "a panel appeared" the moment a menu
  opens. The probe counts layer 0 and 8, for this pid only.
* **`kCGWindowBounds` is a dictionary of CFNumbers, not a `CGRect`.** Reading the
  value's bytes as a struct yields pointer bits that look like `7.29e-304`. That
  bug made `popup_frame.py` report "no popup window" for a popup that was plainly
  on screen; the first draft of this harness blamed the app for it.
* **A process that has died but not been reaped is a zombie, and a zombie answers
  `kill -0`.** Here the difference between "died" and "hung" *is* the measurement,
  so `proc_alive` reads the process state and calls a zombie dead.
* **A step must wait for the last marker, not the first.** The rows step ended its
  instance at `row=File`, killed the run before the observer's two markers could
  print, and then compared the three rows it happened to catch.
* **Every token of `expected.txt` is a `key=value` pair.** The comparison drops
  anything that is not one, so a bare word like `app-alive` in the table was a
  claim nothing checked. The seam now prints `app-alive=1`.
* **The modal row goes last in the list.** Its action never hands the main thread
  back, so a modal row placed earlier silently stops every row after it — and a
  gate that reports one row and calls it four tells you nothing.

## How this gate was validated

`qa/phase93` is only worth having if it fails on the code that had the defect. It
was run against a build in which the guard was replaced by `if (NO)`, and only
that:

| run | result |
|---|---|
| 2026-12-13 20:38 — `run.sh click open spans`, guard removed | `click` **FAILS**: "the app never came back from the click … the exception reaches the port's crash handler, which shows the recovery boxes on the main thread and waits there (the three boxes the report describes)". `open` and all of `spans` **pass** — the finding above. |
| 2026-12-13 20:42 — the same build, the real click, watched at 1 s granularity | the instance is **gone within 1 s**, launcher exit status **133**, the log's last line `p93: begin mode=click active=1`, no windows left, no `.ips` written |
| 2026-12-13 20:42 — the same build with the guard restored, same probe | the Open panel is up (`424,173 880x448`) and the app is still there 14 s later, `click-panel-was-up=1`, `click-app-still-alive=1 panel-still-up=1` |

What that 20:42 run left in the log is four lines — the version banner, the plugin
count, the instance socket, and the seam's begin marker — and nothing after them.
That is what the defect looked like from the inside, and it is why the alive marker
is the row the gate compares: the road either comes back and says so, or it does not
and says nothing. A build that fails this way leaves the log as `click-died.log` in
this folder; `*.log` is ignored repository-wide, as every harness run's records are,
so on the fixed tree the file is simply never written.

Under `lldb` with `breakpoint set -n __exceptionPreprocess`, the guardless build
stops at the throw itself and names the frames this phase describes:
`-[NppMenuPopupController drawLevel:]` (`NppMenuPopupController.mm:1059` before
the fix, `:1086` now) under `-[NppCommandDispatcher fileOpen]` (`:6936`) under
`-[NSOpenPanel runModal]`.

## Measured, with the fix in place

`./qa/phase93/run.sh`, 2026-12-13 20:40, Debug bundle:

| step | rows compared | claim |
|---|---|---|
| `click` | 3 | the pointer on the row, the teardown, and the panel's modal loop leave the app alive |
| `open` | 4 | the same road by keyboard, and the row it chose (`file=0 key=O`) |
| `spans` | 3 + 2 + 7 | the panel alone; the action alone; four rows through the popup — Settings ▸ Preferences, Search ▸ Find, ? ▸ About, and File ▸ Open last |
| `suite` | — | 199 core, 159 buffer, 3457 editor checks, all passing, totals pinned |

Dock 23 before and after; the owner's `config.xml`
(`7743828794cf52c2b1e5b61210e66b46`) and `session.xml`
(`63f46d83773162719eaeb61f6d168808`) byte-identical; no instance of this build
tree left running. Every launch is a sandbox — its own `-settingsDir`, its own
`NPP_QA_INSTANCE_DIR`, `-nosession`, `NPP_QA_NO_DOCK=1`, started from
`/private/tmp` for the reason `qa/phase92` records.

## The steps

```
./qa/phase93/run.sh            all four (~4 min)
./qa/phase93/run.sh click      the pointer repro alone
./qa/phase93/expected.txt      the tables, every field a claim
```

`click` posts a real pointer event, which means the shell running it must be
trusted for Accessibility. If it is not, the step says so and fails — it does not
report a pass it did not measure. The other three steps need no grant: they drive
the popup with the loop's own type-ahead, the way Phase 89 does.
