# Phase 70 QA — the menu-bar (tray) icon, and the Services verb

Phase 70's suite (84 checks, `-runPhase70SelfTests:`) proves the tray's **logic** inside
one process: `trayIconControler`'s state machine, the `SC_MINIMIZE` / `WM_CLOSE` truth
table across all four `MinimizeToTray` states and `-systemtray`, what a hide does to the
window and the Dock tile, what a restore undoes, the popup's rows, `minimizeDialogs`'
ordered list, and `doOpen`'s two unhides. What a suite inside the process cannot prove is
the half that only exists **under a finger and across processes**: whether a real click on
the menu-bar item does anything at all, whether the yellow and red buttons land on the two
messages the tray is built around, whether a second instance wakes an instance nobody can
see, and whether the Services menu knows the verb.

That is this harness.

## Nothing is taken on the app's word

Every assertion is read from outside the process, through the window server and the
accessibility API:

    $ ./run.sh traymin
        menubars=1 bgOnly=true trayItems=0 windows=1 minimized=false title=/private/tmp/p70-qa/p70 tray.txt - Notepad++
        yellow: clicked=min
        menubars=2 bgOnly=true trayItems=1 trayTitles=missing value windows=0   <- hidden: menu bar 2 exists, no window
        pos=1049,4 size=36,24 -> left click at 1067,16                          <- a real CGEventPost click at the centre
        menubars=1 bgOnly=true trayItems=0 windows=1 ...                        <- restored, and the icon came off the bar

* `menu bar 2` of the process **is** the status item — a plain app has one menu bar;
* `count of windows` is the tray's `SW_HIDE` / `SW_SHOW`: an ordered-out window is not a
  window, while a minimized one still counts (which is why `minimized=` travels with it);
* `bgOnly` is the *live* activation policy, and since Phase 73 it reads `true` on every
  line of every mode: these launches carry `NPP_QA_NO_DOCK=1` (AGENTS.md hard constraint 8),
  so the instance is Accessory from the first line of `main()` and there is never a Dock
  tile for the flag to describe. What the tray asked for is asserted instead, off the log —
  `p70-qa: hideMainWindowToTray wanted=accessory` and `… showMainWindowFromTray
  wanted=regular` — which is the same value the Phase-70 suite checks read, and for the
  user's own instance (no seam) it *is* the live policy. The Dock itself, the thing
  `bgOnly` used to stand for, is measured by the `tile` mode below: real counts of the
  user's Dock, taken with the app's own eyes, and it is the one mode that boots without the
  seam — on purpose, and with the residue designed out of it.

The app logs, but only as the tie-breaker that explains *which* branch ran — and every
line is behind `NPP_QA_PHASE70` (any value), so an ordinary launch logs nothing:

    p70-qa: -systemtray boot — the icon is on the bar and the window is off screen (:203-208)
    p70-qa: right mouse down on the status bar's window
    p70-qa: the tray popup tracking ended with no row chosen (policy=1)
    p70-qa: left mouse up on the status item
    p70-qa: hideMainWindowToTray / showMainWindowFromTray
    p70-qa: applicationShouldTerminate: called from 0  Notepad++  ... -[AppDelegate applicationShouldTerminate:]

`p68-qa-frame:` (from Phase 68's flag, which is why both flags are set) is the main
window's rectangle in screencapture's top-left space, and every shot is cropped to it.

## The probes

| file | what it does |
| --- | --- |
| `state.applescript` | menu bars, activation policy, tray item count, window count/`AXMinimized`/title; `frame` → the window's rectangle |
| `item.applescript` | the status item's position and size (where `tray_clicker` has to aim); `menu` → the popup that is up: rows, names, rectangle |
| `row.applescript` | press one row of the popup that is up, by name |
| `clickbtn.applescript` | press the yellow (`min`) or the red (`close`) button of the main window — the port's `SC_MINIMIZE` and `WM_CLOSE` |
| `tray_clicker.m` | one real mouse click at a screen position (`CGEventPost`), or one real Escape |
| `service_caller.m` | invoke the Services verb by title, the way the Finder's submenu does |

Why the clicks are posted rather than pressed: `NSStatusBarButton` fires its action for the
**left** button only, and the accessibility API has no verb for a right or a middle click.
`CGEventPost` puts a genuine event at a screen position, and the item, the button, the
action and the app all see exactly what a hand produces.

## The modes

| mode | what it proves |
| --- | --- |
| `selftest` | the 84 p70 checks run in a real launch (this mode is the suite itself) |
| `trayno` | `TrayIcon=no` — yellow minimizes (199-era Windows default), red quits. No icon ever appears |
| `traymin` | `TrayIcon=1` (`sta_minimize`) — yellow hides, the item appears, a real left click restores and removes it, red quits |
| `trayclose` | `TrayIcon=2` (`sta_close`) — yellow minimizes, red hides, left click restores |
| `trayboth` | `TrayIcon=3` (`sta_minimize_close`) — both buttons hide |
| `prelaunch` | `-systemtray` boots invisible with only the icon; the popup opens on it; "Close Tray Icon" quits it (the only quit that row has). Second launch: `-systemtray` **with** a file shows the file and keeps the icon — `if (!isPrelaunch())` (`NppIO.cpp:496`) |
| `premenushow` | the popup put up while the window is off screen comes down without taking the instance with it — the `applicationShouldTerminateAfterLastWindowClosed:` regression |
| `menu` | the popup as a finger opens it: right mouse down → the rc's eight rows → Escape → "Activate" shows the window and keeps the icon → "Close Tray Icon" on a visible window removes the icon and does NOT quit (`NppCommands.cpp:4278`) |
| `handoff` | a file handed to a hidden `-systemtray` instance comes back as a visible window with that document, icon still on the bar (`NppIO.cpp:491-500`) |
| `services` | the Services menu knows "Edit with Notepad++" once, and the built bundle is what declared it (`NSMessage`, `NSPortName`, `public.file-url`, and the selector in the binary) — performed against a live sandboxed instance, and followed by an instance count that must still be 1 |
| `tile` | the Dock, counted from the user's side: `23` before → `24` with the window up → `23` once the instance hides itself to the tray (process alive: that is `SW_HIDE`'s twin) → `23` after it is killed **while hidden**. The only mode that runs without `NPP_QA_NO_DOCK=1`, and the only one that ends its instance in the no-tile state, so it leaves nothing behind |

## What measuring this taught the port

These are all measured, not assumed — each one cost a run:

* **`NSStatusBarButton` answers the left button only.** Right and middle come from a local
  event monitor scoped to the item's own window (`+[NSEvent addLocalMonitorForEventsMatchingMask:]`),
  installed on add and removed on remove. `-sendActionOn:` takes an `NSEventMask`, not an
  `NSEventType` — getting that wrong made the left click fire on mouse-down.
* **macOS opens menus on mouse-down**, the reference on `WM_RBUTTONUP` (Tier-2).
* **The popup is never attached to the item.** Attaching a menu to an `NSStatusItem` eats
  the left and middle actions, so the tray would stop working; `showTrayMenu` uses
  `-[NSMenu popUpMenuPositioningItem:atLocation:inView:]` at the button's bottom-left — the
  `TrackPopupMenu` + `TPM_LEFTALIGN` twin, modal, anchored to the item rather than the
  cursor. It also has to run the menu builder first, or the menu is empty.
* **A timer-shown popup is invisible to `menus of menu bar item 1 of menu bar 2`.** That
  attribute only vends a menu while the item is in its mouse-down state, so `premenushow`
  proves the popup from the log and the shot, and the rows are asserted in `prelaunch` and
  `menu`, where a real right click opens them.
* **Escape must be posted, not typed at the frontmost app.** A tracked menu belongs to an
  accessory whose window is off screen, so AppleScript's `key code` goes elsewhere and the
  menu just sits there — measured: open for 14 s while the harness waited on it.
* **A minimized window of this app exposes exactly one accessibility action: `AXRaise`.**
  There is no deminiaturize action and `set minimized … to false` does not work, so the two
  rows whose yellow button minimizes press the red button on a fresh launch instead
  (one instance at a time anyway).
* **The middle click cannot be injected on this machine.** `tray_clicker` knows the button
  (`kCGEventOtherMouse*`), and neither `kCGSessionEventTap` nor `kCGHIDEventTap` delivers
  it — there is no middle button to borrow. The reference's `WM_MBUTTONUP` ("New and
  Paste") is covered by the suite's row check instead.
* **Quitting is a road the harness has to walk, not assume.** The reference's `WM_CLOSE`
  tail (`quitSessionTail` → `fileCloseAll` → `activateBuffer:`) walks the tab list on its way
  out, and every activation refreshed the chrome — `updateWindowTitleFromBuffer:` then loaded
  `self.mainWindow` from a pointer that was in no mapped region and died in `objc_retain`.
  Eight reports today, four of them from this harness quitting instances for real instead of
  being `kill`ed. The refresh is now skipped while `_isTerminating` is set: the reference does
  refresh there, but its frame is an `HWND` that outlives the close loop, whereas here nothing
  can observe the title a leaving process would set. The harness's red-button and
  "Close Tray Icon" modes are the checks, and no report has appeared since.
* **`config.xml`'s root element must be `<NotepadPlus>`.** A file with another root is read
  without a word of complaint and every preference falls back to its default — which is how
  a "the tray does not work" reading turned out to be a typo in a fixture.
* **zsh does not treat a `*` that arrives through a parameter as a wildcard** (`GLOB_SUBST`
  is off). The state patterns join fields with `*`, so `${~want}` is what makes them match.

## One instance at a time

Hard constraint 6 of `AGENTS.md`: at most one port instance is ever alive, and zero when
the harness is done. `launch()` calls `one_at_a_time` before every launch, and a
`trap ... EXIT INT TERM HUP` kills on every exit path — including an interrupted run, which
is how a review once left a fleet of windows on the desktop. The kill pattern is always the
build tree's output path (`DerivedData/Build/Products.*MacOS/Notepad`): it matches a
relative `./build/...` launch too, and it cannot match the CrossOver / Windows Notepad++.

## Usage

    ./run.sh                          every mode, in the order above
    ./run.sh traymin prelaunch        only these modes
    KEEP=1 ./run.sh menu              leave /tmp/p70-qa (logs, config dirs, seeded files) in place

It refuses to start while a port instance is running. Every launch gets its own
`-settingsDir` (its `config.xml` carries the one `GUIConfig name="TrayIcon"` value the mode
is about), its own `NPP_QA_INSTANCE_DIR`, `NPP_QA_SKIP_SELFTEST=1` (except `selftest`,
which passes `NPP_QA_SELFTEST=1` — the suite is opt-in since Phase 73), and
`-nosession`. Nothing is printed to a printer, and nothing here touches the Windows
reference: every shot is the port's.

The script needs the shell that runs it to be trusted for Accessibility — the same
permission that lets it send AppleEvents, and the only way `CGEventPost` reaches the window
server.

## The shots

`traymin-restored.png`, `trayclose-restored.png`, `trayboth-restored.png` — the window
after a real left click on the item brought it back.
`port-tray-menu.png`, `port-prelaunch-menu.png` — the eight rows, cropped to the popup's own
rectangle (`1059,34,183,176` on this display).
`port-premenushow.png` — the same popup put up by the app itself on an instance with no
window at all.
`port-activate-keeps-icon.png`, `port-prelaunch-file.png`, `port-handoff-hidden.png` — the
three roads that show a hidden instance's window again.

## Not covered here, and why

* **The middle click** — see above; no button to inject.
* **Services delivery.** `NSPerformService` answers `YES` and the paths are handed over,
  and the running instance never logs `road=services` — measured both ways on 2026-12-09:
  with the app's Services port never opened (the pasteboard server says so outright:
  *"Application org.notepadpp.macos never opened its Services port before the timeout"*,
  for this bundle **and** for a control app built by hand) and with it open (the helper says
  nothing, and still nothing arrives). The boundary is the environment, not the port, so the
  mode asserts the registration and the suite (section 10) asserts the in-process half: the
  selector, the pasteboard reading, and the road it ends on
  (`openFileNamesViaCmdLinePath:road:@"services"`, which is the shell extension's
  `"<exe>" "%1"` contract). What the mode also asserts, since Phase 73 found what an
  unguarded attempt did to the user's own files, is that **no second instance of the build
  tree appears**: `NSPerformService` asks Launch Services to run the registered bundle, and
  with none of ours alive it starts the built `.app` bare — no `-settingsDir`, no seam, no
  pid to end — which is how the user's `config.xml` acquired a `<History />` and the Dock
  acquired a tile nobody could account for. Hence: launch first, perform second, count
  afterwards.
* **Quick Look and a Finder Sync extension** — Tier-4: the reference's `NppShell` was
  deleted in `2bcc32cb9`, so there is nothing to port. See `docs/PLATFORM_MAPPING.md`.
