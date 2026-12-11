# Phase 85 — docking-geometry persistence (`qa/phase85`)

The `DockingManager` chapter of `config.xml` (`<GUIConfig name="DockingManager">`
with its `<FloatingWindow>`, `<PluginDlg>` and `<ActiveTabs>` children): the four
docked sizes, one rect per floating container, one row per dockable panel and one
active tab per container. The reference reads it at boot
(`NppParameters::feedDockingManager`, `Parameters.cpp:7363-7488`), collects the
live layout into it at exit (`Notepad_plus::saveDockingParams`,
`Notepad_plus.cpp:1061-1165`) and writes it from there
(`insertDockingParamNode`, `Parameters.cpp:8391-8430`).

Nothing about this feature is visible in a screenshot. The proof is a file on disk
and the window layout the next launch builds out of it, so this harness measures
both and never picks up the shutter.

## What the port does

| reference | port |
|---|---|
| `feedDockingManager` (reader) | `NppParameters::feedDockingManager`, `NppCore/src/Parameters.cpp` |
| `insertDockingParamNode` (writer) | `NppParameters::writeDockingManagerConfig`, same file |
| `saveDockingParams` (exit collector) | `-nppDockSaveParams`, `Sources/App/NppDockingManager.mm` |
| `saveGUIParams` → the exit tail | the `NSApplicationWillTerminateNotification` observer the manager installs |
| `Notepad_plus::init` :884-941 (applier) | `-nppDockRestoreSavedPanels`, run from a main-queue hop out of the manager's init |
| the `WM_COMMAND` replay, `Notepad_plus_Window.cpp:311-319` | `nppDockRunPanelCommand` → the dispatcher's `-command:` |
| `runPluginCommand(name, id)` | the same seam's other branch → `NppPluginsManager::runPluginCommand` |
| `GetSystemMetrics(SM_CXSCREEN/SM_CYSCREEN)` | `nppPrimaryScreenSize` → `NSScreen.screens.firstObject.frame` |
| `isWindowVisibleOnAnyMonitor` (`Common.cpp:2274-2317`) | `nppRectVisibleOnAnyScreen` → the screens' `visibleFrame` (the work area) |

The seam is `NPP_QA_PHASE85=build|report` (`Sources/App/NppDockingManager.mm`).
`build` opens three internal panels through their real commands, sets the four
sizes, moves two into the BOTTOM container and floats the third; `report` only
reports. Both print the same three views of the layout:

    p85: live cont 3 float 0 tabs 2 active 1      the containers, as they stand
    p85: loaded sizes left 260 ...                what config.xml left (the reader)
    p85: collected sizes left 260 ...             what the windows are (the collector)

`loaded` is printed before the collector runs, because the collector overwrites the
struct it reads. The two are what make the clamp and the off-screen reset checkable:
the file can say 99999 and the screen can be 1728 wide, and only `loaded` says what
the reader made of it.

## The steps

    roundtrip  build a layout → quit → the chapter says exactly that → relaunch with
               no seam → the same layout, from the file alone
    clamp      a hand-written leftWidth/topHeight of 99999 and rightWidth of 5 →
               99999 becomes screen-18, 5 becomes 18, and the TOP height is clamped
               against the WIDTH, which is the reference's quirk, not a bug here
    offscreen  a float rect at 9000,9000 (a monitor that is not there) → reset to
               x=0 y=0 width=108 height=118, the reader's adjusted factory defaults
    nosession  -nosession leaves the chapter byte-identical and opens nothing; with
               documentList="yes" (the multiInst chapter's keep-state flag) exactly
               the Document List comes back
    hidden     an isVisible="no" row stays closed and is carried forward to the next
               chapter, so reopening that panel still finds its old container
    suite      the three suites, totals pinned at 199 / 159 / 3457

## Usage

    ./run.sh                  every step (~2.5 min)
    ./run.sh roundtrip suite  only these
    ./run.sh --list
    KEEP=1 ./run.sh           leave /tmp/p85-qa (sandboxes, logs, the config files)

Every launch is sandboxed (`-settingsDir`, `NPP_QA_INSTANCE_DIR`,
`NPP_QA_NO_DOCK=1`) and ends with `SIGTERM`, which is what makes the exit collector
run; the user's settings tree, `session.xml` and Dock are witnessed before and
after, and no instance of the build tree is left running.
