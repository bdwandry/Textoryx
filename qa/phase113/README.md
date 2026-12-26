# Phase 113 — dialog islands: a plugin's windows stay with the app

## What this phase was

Contract item 6 for the plugin road. A bridged plugin's own windows — its
dialogs — used to be free agents: drawn in Wine, mapped by Wine, floating over
whichever macOS window they landed on, staying there while the app sat
unfocused. This phase gave them discipline: **islands**. Positioned inside the
app's frame, hidden when the app leaves the front, restored when it returns,
and never over another application's windows while the app is not frontmost.

## How it works

The stub grows an island registry: a watchdog thread enumerates the process's
visible top-level windows (excluding the stub's own two), reports each new one
to the bridge (`ISL <hwnd> <title>`), and applies the discipline every 300 ms:
clamp each island into the app frame, hide them when the app is not frontmost,
show them when it is. The bridge writes two small state files the watchdog
polls — `<settings>/isl-frame` (the app frame in Wine coordinates, rewritten on
every window move/resize) and `<settings>/isl-focus` (open/closed) — because
the stub's command channel is owned by its main thread, and a plugin's modal
dialog occupies exactly that thread until it is closed: measured, a modal
MessageBox left `ISLCLOSE` unread and the island floating over the desktop
while the app sat unfocused. The files are the channel a modal dialog cannot
starve. A proper control channel replaces them when the stub gets a thread of
its own for the socket.

Two measured subtleties shaped the design:

* **A plugin's dialog steals key from our app.** The dialog belongs to the wine
  process, so when it opens, macOS reports our app resigned active — a false
  deactivation, measured: the island hid the moment it opened. The bridge hides
  islands only when the front application is neither ours nor one of our own
  stubs, and a half-second poll of the frontmost application closes the hole
  transitions leave: when the dialog opened, our app had already resigned, so
  activating a third app produced no new resign at all.
* **AppKit belongs on the main thread.** The `MOVEFRAME` seam first called
  `setFrameOrigin` on the control reader thread and hung that thread where it
  stood — every command after it went unread. The move is dispatched to the
  main thread now; the telemetry that caught it is in the phase record.

## What the harness measures

`qa/phase113/run.sh` invokes Indent By Fold's "About..." through the bridge —
by INDEX, since every one of its commands carries `_cmdID 0` and an id-based
lookup cannot tell them apart — which opens a real wine-owned dialog, and then
reads the window server's own list from outside. Six rows, pinned:

| row | claim |
|---|---|
| `island reported=1` | the watchdog sees and reports the plugin's dialog |
| `island contained=1 (windows=1)` | the island sits inside the app's frame |
| `island followed=1 still-contained=1` | a 600,-300 app move carries the island with it, clamped into the new frame (the stub's `isl clamp` line is the clamp working) |
| `island hidden-on-deactivate=1` | Finder in front: no wine-owned window on screen |
| `island restored-on-reactivate=1` | the island returns with the app |
| `wine-program-error-windows=0` | Wine's own error surface never appears on this road |

## Gates

`qa/phase113` six rows green. The regression family re-run on the same build:
phase 95 (the popup road), phase 97/98 (identity), phase 80 (documents) — all
green. The app-bar deactivation discipline of 2026-12-25 is the same discipline
now applied to plugin windows, and phase 95's road still passes unchanged.

## Files

| file | what it is |
|---|---|
| `qa/phase109/stubhost.c` | the island registry: watchdog thread, enumeration, clamp, hide/show, state-file polling |
| `Sources/App/NppPluginBridge.mm` | ISL handling, frame/focus state files, frontmost poll, the MOVEFRAME seam |
| `qa/phase110/dialog_monitor.py` | `all_windows()`: every on-screen window with owner, title and bounds |
| `qa/phase113/` | run.sh, expected.txt, this README |