# Phase 89 — a dialog the menu bar opens is in front (`qa/phase89`)

The user's report of 2026-12-12: *"when I launch the app, press anything on the
top bar — all of the windows spawn behind the main application window"*, with a
screenshot of the About panel behind the frame and a demand that states what
"fixed" has to mean: the dialog appears **in front of the application** and
stays **locked in front of it**.

Two separate mechanisms produced that one symptom, and a third appeared while
the second was being fixed.

## 1. The command ran inside the tracking loop

`NppMenuPopupController`'s teardown hands key status back to the main window
with `-[NSWindow makeKeyAndOrderFront:]`, which **raises** it. The chosen row's
action used to be sent inside the tracking loop — so the dialog was spawned,
and then the very next statement raised the frame above it. Every dialog opened
from the bar was ordered and buried in the same call sequence, which is why the
toolbar and the key equivalents never showed the bug: they do not pass through
that teardown.

The action is now stored (`_pendingExecItem`) and sent **after** the restore, in
`-_trackMenu:...:atScreenTop:...`. Escape still executes nothing, because
dismissal never sets the pending item.

## 2. A port dialog was not owned by anything

`StaticDialog::create` passes `_hParent` to `::CreateDialogParam`
(`StaticDialog.cpp:500`), and for a top-level dialog that parent is its **owner**
— so Win32 keeps it above the frame always, and clicking the frame cannot bury
it. Cocoa's counterpart is `-[NSWindow addChildWindow:ordered:]`. Without it a
modeless dialog is an ordinary same-level window, and the first click on the main
window puts the frame on top of it.

`NppOwnedDialog.{h,mm}` is that rule: `NppOwnDialogToMainWindow()` attaches a
dialog as a child of the frame, and it is called from the 15 modeless dialogs'
show paths and from `IDM_ABOUT`. This is what "locked in front" means, and step 5
of the seam tests exactly that — it raises the frame under an open Preferences,
which is the ordering a click on the frame performs.

## 3. The two roads off screen

Owning the dialogs moved a Phase-70 suite check, because the frame leaves the
screen two ways and AppKit answers each one differently:

| road | what AppKit does | what the port does |
|---|---|---|
| the tray (`ShowWindow(SW_HIDE)`, `NppBigSwitch.cpp:3138`) | `-orderOut:` hides the children with the parent, which the reference does not: an owned window survives its owner's hiding — that is why `minimizeDialogs()` (`Notepad_plus.cpp:8688`) has to name the dialogs it wants hidden, and why the two it forgets stay visible (the p70 check pins that upstream bug) | `NppDetachVisibleOwnedDialogs()` on the way out, `NppReattachOwnedDialogsToFrame()` in `showWindowFromTray` and `showWindowFromOpen` |
| the yellow button (`MinimizeToTray` is off, so this is the default) | the tile takes the children with it and brings them back **below** the frame | the same detach in `-windowWillMiniaturize:`, and the re-attach on the way back |

The re-attach is **deferred one pass of the main queue**, and that is the only
place in the whole phase where AppKit's child-above rule does not simply hold:
the restore raises the owner, and `-windowDidDeminiaturize:` fires before the
raise is over. An attach made from that notification is in the parent's child
list and still reads under the frame in the WindowServer's list; the same attach
on the next pass of the queue reads above it.

Because the detach is what removes the dialogs from `childWindows`, the frame
cannot walk its own state to find them on the way back. `NppOwnedDialog.mm`
therefore keeps a weak registry of everything it ever attached, and
`NppReattachOwnedDialogsToFrame()` re-places the visible ones — visible only, in
keeping with the reference's `restoreMinimizeDialogs` gate (`Notepad_plus.cpp:
8708`): a dialog the tray hid, or one the user closed while the frame was away,
stays away.

## The seam

`NPP_QA_PHASE89` runs `-[AppDelegate _qa89Act]`, which drives the user's flow and
nothing shorter: `-[NppMenuBarView openMenuAtIndex:]` opens the real owner-drawn
popup, the row is chosen by a **type-ahead character computed from the live menu**
the same way `-_keyDown:` matches it (so a change to the generated mnemonic table
shows up as `about-key=`/`pref-key=` moving), posted from a background thread into
the queue the loop drains, and the real command opens the real dialog.

Then the answer is read from `CGWindowListCopyWindowInfo` — the WindowServer's own
front-to-back list. Not `-[NSWindow childWindows]`, not `windowLevel`: those say
what the app believes, and the whole complaint is about what the screen shows.

Three things the seam had to learn the hard way:

- **It starts from an `NSTimer`, not a `dispatch_async`.** libdispatch will not
  drain a block submitted from inside a running main-queue block, and the phase's
  own restore fix *is* such a block — a seam that ran inside one could never
  observe the fix it is testing.
- **It drains the event queue to become active.** The popup loop dismisses while
  the app is not active, and a bare `runMode:` pump never sees AppKit's
  did-become-active: measured with a 30-line probe app, the WindowServer and
  `NSRunningApplication` both reported the app frontmost while `NSApp.isActive`
  stayed `NO` through 10 s of pumping, and turned `YES` on the first pass of
  `nextEventMatchingMask:`.
- **The restore's notification is 542 ms late.** `-deminiaturize:` returns, and
  `-windowDidDeminiaturize:` arrives over half a second later, so the seam settles
  past the notification *and* the deferred pass it schedules.

## The pre-fix run — the checks can fail

Both fixes disabled (the action sent inside the loop, `NppOwnDialogToMainWindow()`
returning early), same seam, same build:

```
p89: active=1 wait=0.0 frame-key=1 titles=13 help=12 settings=6
p89: about-key=A pref-key=P
p89: about-spawned=1 about-in-front=0 about-owned=0
p89: about-closed=1
p89: esc-spawned-nothing=1 frame-key-after-close=1
p89: debug-spawned=1 debug-in-front=1 debug-owned=0
p89: pref-spawned=1 pref-in-front=0 pref-owned=0
p89: pref-still-in-front=0 pref-still-owned=0
p89: min-frame-gone=1 min-dialog-stayed=1 min-back-above=0 min-reattached=0
```

`about-in-front=0` is the screenshot. `pref-still-in-front=0` is the "locked" half
of the demand. `debug-in-front=1` is the diagnosis confirming itself: the direct
command path was already fine, only the menu path buried its dialogs. And the
fixed run's `min-back-above=0` at the pre-fix line is the tile putting the frame
back on top of a dialog the reference would have left in front.

## The steps

| step | what it runs |
|---|---|
| `zorder` | the seam, 9 rows against `expected.txt`. `wait=` is the only field the comparison skips — seconds spent becoming active are a timing, every other field is a claim |
| `suite` | the three suites, totals pinned at 199 / 159 / 3460. The p70 check (`the SHA-1 window stays on screen`) lives in there, and it is the check the ownership change came closest to breaking |

```
./run.sh            zorder + suite
./run.sh zorder     the seam only
./run.sh suite      the three suites
```

## Hygiene

Every launch is a sandbox: its own `-settingsDir`, its own `NPP_QA_INSTANCE_DIR`,
`NPP_QA_NO_DOCK=1` and `NPP_QA_SKIP_SELFTEST=1`. The seam activates the app from
inside itself, which measures fine under the accessory policy — no Dock tile is
involved and none is created. The user's settings tree, `session.xml` and Dock are
witnessed before and after, and a run that moves any of them fails even if every
row compared. Nothing here reaches the network, and the only processes any step
kills are ones whose executable path is this build tree's own
(`^[^ ]*/Contents/MacOS/Textoryx`), so the CrossOver reference is out of reach.
`KEEP=1` leaves `/tmp/p89-qa` behind.
