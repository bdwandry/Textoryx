# Phase 109 — the mirror host carries real PE plugins against the native editor

## What this phase was

The plan (`docs/PLUGIN_BRIDGE_PLAN.md`) opened with a go/no-go question: can a
Windows PE plugin, running inside Wine, edit the port's native document through
a bridge that answers its Win32 and Scintilla calls as the native application
does? Three dialog-free plugins from the catalog were picked as specimens
(MIT / GPL-3.0 / MIT, downloaded and SHA-256-pinned by the harness, never
committed), and the answer was measured, not argued.

## The prototype

```
PE plugin (real, unmodified, from the catalog)
   ↓  Win32 SendMessage: NPPM_*, SCI_*
stubhost.exe (PE, mingw)      a Windows process that knows nothing about
   ↓  editing: two hidden windows forward every WM_USER-range message
   ↓  over loopback TCP as a raw code
bridgedaemon (macOS)         holds the only real editor: the port's vendored
   ↓  Scintilla, linked from build/Products/Debug/libscintilla.a — the same
   ↓  engine the app ships — driven the way the port's editor view drives it
native document              the buffer the plugin edits
```

One stub process per plugin: the isolation boundary. The daemon answers
`NPPM_GETNPPVERSION`, the two opaque integer codes the plugins asked for
(`NPPM_GETCURRENTSCINTILLA`, `NPPM_SETMENUITEMCHECK`), and logs every other
code as `UNIMPL` — the measurement of what the host model is still missing.

## Files

| file | what it is |
|---|---|
| `abi.h` | the six-export ABI, transcribed from the reference's PluginInterface.h |
| `stubhost.c` | the Wine-side mirror host: windows, forwarding, command invoke, notifications |
| `bridgedaemon.mm` | the native half: Scintilla document, socket listeners, call log |
| `build.sh` | mingw for the stub; clang++ against the port's prebuilt Scintilla for the daemon |
| `claims.py` | drives the run and prints the claim rows, read from outside |
| `run.sh` | fetch + pin, Wine prefix, daemon, claims, comparison against expected.txt |
| `expected.txt` | the pinned rows, each with why it is a pin |

## What was measured, item by item

- **Contract 7 (the ABI never moves):** all three plugins resolved all six
  exports and reported their own function lists — 4, 5 and 12 commands —
  through the bridge. The existing plugin gates and the identity gates were
  re-run on unchanged code and stayed green.
- **Contract 4 (failures stay in their lane):** proven by a *real* crash.
  Indent By Fold's first command faulted (page fault, Wine's debugger raised),
  took its own wine process down, and the daemon, the native document and the
  other two stubs kept answering.
- **Contract 6 (dialogs are owned, not loose):** the plugins put nothing on
  screen. The one on-screen window in the window server's list was *Wine's own
  crash debugger* — a Wine artifact of the fault above, not a plugin window.
  Phase 110 suppresses it before anything ships.
- **Contract 2 (editor calls are real):** Indent By Fold's Scintilla calls
  arrived at the daemon and were answered from the native document — the
  forwarding mechanism is proven end to end — before the plugin faulted for
  another reason.
- **Contract 1 (commands are real, edits land):** not demonstrated yet, and
  the reason is measured: Auto Detect Indention stays silent on
  `NPPN_READY` and `NPPN_FILEOPENED` (its trigger is elsewhere), and Indent
  By Fold queried `NPPM_GETPLUGINSCONFIGDIR` — a string-returning message the
  bridge cannot answer across two heaps — took the 0 and dereferenced it.

## The walls, named by measurement

1. **String-returning NPPM messages need a heap rule.** The daemon cannot
   allocate on Wine's heap; answering such a message from across the bridge
   needs an ownership convention (handle/index, or stub-side allocation) that
   only phase 110 can define. This is the code Indent By Fold died on.
2. **The host model is a measurement, not a guess.** Every `UNIMPL` line in the
   run log is phase 110's first work item, in plugin order.
3. **Launch path.** Wine processes spawned *by the daemon* failed the plugin's
   `LoadLibrary` with err 0x7e in the presence of a stale wineserver; the
   harness now launches the stubs itself and the daemon registers them. The
   quirk is recorded, avoided, and phase 110 must re-measure in-app launch on
   a clean prefix before anything ships inside the app.
4. **Wine's crash debugger is a window.** It must be suppressed (or owned and
   closed) before a shipped bridge can claim contract 6 cleanly.

## The decision

**Go to phase 110, with the host model as its first scope.** The bridge
mechanics — transport, forwarding, isolation, ABI — are proven on real
binaries; what is missing is host-API completeness and the heap rule, both now
measured by name. A no-go would have meant the mirror host cannot carry PE
plugins at all; the measurement says it can, and says exactly where the next
phase starts.

## Running it

```
NPP_QA_P109_WINE="<wine root>/bin/.." zsh qa/phase109/run.sh
```

The Wine root is the development copy (the bundle that phase 110 will ship
inside the app); the harness fetches and pins the three plugins, initialises a
stable Wine prefix once, kills any wineserver our build left behind (a stale
one blocks every later launch — measured), runs the daemon, launches the three
stubs, and compares the claim rows field for field.