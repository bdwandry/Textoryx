# Phase 111 — routing: the bridge's commands are in the menu, and they edit

## What this phase was

Phase 110 made the bridge carry a plugin; this phase made the port's own menu
carry the plugin. `NppPluginBridge` now publishes each live provider's command
surface (names and ids, parsed from the stub's `INFO` record), and the
dispatcher's Plugins-menu rebuild adds one submenu per bridged plugin —
additions beside the native group, never replacements for it — with the
plugin's own FuncItem rows, separators included. Clicking a row routes through
`nppInvoke:` into the bridge range (`0x70000000 + slot*0x10000 + index`, chosen
far above every `IDM_` so nothing native can collide) and on to the stub; the
plugin runs and edits the live buffer. A plugin's `NPPM_SETMENUITEMCHECK`
arrives on the bridge's socket, is announced as a notification, and lands on
the same check-state machinery native plugin commands use — one mechanism
owns both kinds of tick.

The phase also closed the fault-cause measurement phase 110 left open, and all
three answers were wrong in instructive ways:

1. **The bridge's NPPM constants omitted the NPPMSG base** (`WM_USER+1000`), so
   the plugin's `NPPM_GETPLUGINSCONFIGDIR` (2070) fell into the UNIMPL default
   and answered 0 — the plugin faulted on the zero exactly as in phase 109. The
   fault was never cross-heap; it was an offset.
2. **The config-dir convention is buffer-passing**, read from the plugin's own
   source (`ffes/indentbyfold`, NppMessager.cpp:89-91: the caller passes
   capacity and pointer, the host writes into it). The by-value `STR` rule was
   wrong for this class of message; the stub now writes the UTF-16 copy into
   the caller's own buffer in-process, so nothing is allocated, nothing is
   freed, and no pointer crosses the boundary in either direction.
3. **Scintilla's direct-function mechanism cannot cross a process boundary.**
   The plugin's `CSciMessager` holds a `SciFnDirect` pointer; asked for it
   (`SCI_GETDIRECTFUNCTION`/`POINTER`, 2184/2185), the bridge's editor handed
   out a pointer into its own address space, and the plugin called through it
   in Wine's process — `c0000005`, the fault phase 110 saw. The stub now
   answers those two codes with a trampoline of its own that marshals each
   direct call over the socket; the pointer never crosses, only the message
   does. Indent By Fold's Reindent File now **completes** (`done=1`).

## What the harness measures

`qa/phase111/run.sh` launches the app with a bridge.json naming the two
catalog plugins and `NPP_QA_MENU_DUMP=Plugins`, and reads everything from
outside: the menu model the owner-drawn popup draws from (the seam dumps its
rows where it is built), the control channel (`PROV`, `SET`, `DOC`, `INVOKE`),
and the window server for Wine's dialogs. Five rows, pinned in `expected.txt`:

| row | claim |
|---|---|
| `menu-bridge-submenu rows=6` | the bridged plugin's own command surface in the Plugins popup: three commands and three separators, exactly its FuncItem list |
| `menu-autosubmenu rows=5` | the second plugin's rows: four entries and the trailing separator |
| `edit indent0 2->2 indent1 0->0 done=1` | the bridged command COMPLETED against the live buffer. The indent does not move because Indent By Fold re-indents around fold structure and this document has no folds — a no-op by the plugin's own design, measured and printed rather than papered over |
| `check msg=1 prov-recorded=1` | the plugin set a check state on itself and the bridge recorded it on its own row's machinery |
| `wine-dialog-windows=0` | phase 110's claim, re-proven on this road |

Two harness lessons are recorded in the code where they happened: the control
channel is line-based, so a multi-line `SET` rides escaped and is unescaped in
the bridge; and log lines must be written atomically (one buffer, one write,
newline included) because a reader thread's line landed between a `fputs` and
an `fputc` and split a claim's own tail across two lines.

## Gates

`qa/phase111` five rows green. `qa/phase78` green without a bridge present —
the parity surface is untouched by the bridge's additions, which is the point
of "additions beside, never replacements". `qa/phase95` green — the popup road
unchanged. Phase 80 green after the entry, the tables' rows and the header
lines. The native plugin path and its gates untouched.

## Files

| file | what it is |
|---|---|
| `Sources/App/NppPluginBridge.{h,mm}` | the provider's command surface, check-state capture, the trampoline's counterpart codes, `SET`/`DOC`/`PROV` control |
| `Sources/App/NppCommandDispatcher.mm` | the Plugins-menu rebuild's bridge section, `nppInvoke:` routing, check-state notification, the `NPP_QA_MENU_DUMP` seam |
| `qa/phase109/stubhost.c` | the trampoline for `SCI_GETDIRECTFUNCTION`/`POINTER`, the `STRBUF` buffer-passing write |
| `qa/phase111/` | run.sh, expected.txt, this README |