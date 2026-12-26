# Plugin Bridge Plan — Windows plugin compatibility, phases 109 onward

This document is the plan for the feature the owner commissioned on 2026-12-25:
making the Windows plugin catalog in Plugin Admin actually work in Textoryx,
without breaking the native plugin path that already exists. It is a plan, not
a record: phases enter `docs/PHASE_LOG.md` only when they are completed and
measured, the way every other phase entered it. Until then this file is where
the shape of the work lives, and every phase below names its gates before it
names its deliverables, because a phase that cannot be measured is a promise,
not a change.

## The owner's decisions, recorded once

From the 2026-12-25 conversation, in the owner's terms:

1. **Wine, not CrossOver — and baked in.** The compatibility layer is Wine
   (LGPL, free); CrossOver is a paid shell around it and does not enter the
   picture. The owner's amendment of 2026-12-25: Wine ships **inside the
   artifact** — no external sources at runtime, no software for a user to
   install. A user downloads the release and runs it; the bridge's helper
   process runs the Wine bundle that travels with the app. Consequences the
   phases must carry: the Wine bundle is fetched at *build* time from a pinned
   official build with its SHA-256 recorded, embedded in the app bundle
   (phase 110), signed with the app (phase 110), and license-compliant — LGPL
   text beside it, the bundle replaceable by the user (phase 112's packaging
   scope); the release artifacts carry its size, measured and stated, not
   estimated (phase 112). The repository does not carry the Wine binary: a
   two-hundred-megabyte tarball in git is not "baked in", it is buried.
2. **Plugins must interact with the app as if native.** No separate Windows
   Notepad++ is ever launched for a plugin. The plugin's behaviour — commands,
   edits, menus, messages, lifecycle — executes against the real native editor.
3. **Each plugin's own dialogs may remain its own.** A bridged plugin's dialog
   pixels may be Windows-flavoured islands inside the app window. The end
   result must still interface cleanly with the application (contract below).
4. **The native plugin ABI must not break.** The bridge is additive: a second
   plugin provider beside the native Mach-O loader. Nothing in the existing
   plugin path is rewritten, wrapped or rerouted.
5. **The translation engine is a rental, not a building.** Today that slot is
   Rosetta 2 (free, on the machine, what Wine-on-arm64-macOS uses). Rosetta is
   being deprecated, so no part of this plan may depend on it permanently:
   when the cliff arrives the engine slot is refilled by whatever Wine
   upstream adopts. Embedding Box86/Box64 or FEX as a Wine backend is the
   funded fallback, reached for only if upstream's answer disappoints and the
   plugin ecosystem justifies maintaining a fork. The bridge is engine-
   agnostic: swapping the engine touches neither the bridge, the ABI, nor any
   native plugin.
6. **No git merge into master without the owner's explicit word.** Progress is
   pushed on the feature branch as it lands; merges happen only on instruction.

## The architecture, in one diagram

```
plugin PE DLL                      what the catalog lists
   ↓  x86_64 machine code
[translation engine]               Rosetta today; Wine upstream's answer later;
   ↓                               an embedded Box64/FEX fork only as fallback
[Wine]                             implements the Win32 API on macOS
   ↓  Win32 / Notepad++ API calls, over IPC
[mirror-host bridge]               a minimal host stub inside Wine that answers
   ↓                               those calls as the NATIVE app does
Textoryx native editor, menus,     the real buffer, the real views, the real UI
toolbar, documents
```

The bridge is the durable work; the engine is a slot it sits on top of. The
native plugin loader keeps its own road untouched: a plugin is native-first,
bridged-second, never bridged by default.

## The interface contract — what "cleanly interfaces" means, gate by gate

A bridged plugin satisfies all seven or it does not ship:

1. **Its commands are real.** Menu and toolbar entries appear in the port's own
   surface and act on the active buffer through the bridge.
2. **Its editor calls are real.** Scintilla commands move the native caret,
   selection, scroll and styling; reads answer with the document's true state.
3. **Its lifecycle is clean.** Loads at launch, notified on document events,
   unloads at quit; settings and per-document state persist like a native
   plugin's.
4. **Its failures stay in their lane.** One broken or exotic plugin cannot take
   the app down or poison the others.
5. **Its provenance is visible.** Plugins Admin shows native vs bridged, with a
   working install/uninstall road for PE packages; the native road never
   reroutes.
6. **Its dialogs are owned, not loose.** Islands live inside the app window's
   discipline: positioned within it, closed with the app, and never above
   another application's windows while the app is not front — the app-bar
   defect of 2026-12-25 must not return wearing a plugin's face.
7. **The ABI never moves.** Existing plugin gates stay green on unchanged code;
   the bridge is additive.

## The phase set

Each phase: scope, deliverables, gates, and the acceptance criterion it buys.
One phase at a time; the phase completes, the status table goes to the owner,
and the next phase waits for its word.

### Phase 109 — the contract and the three-plugin prototype (go / no-go)

*Scope.* Record the contract above. Pick three dialog-free, text-manipulating
plugins from `nppPluginList.json` (criteria: no custom dialogs, a text or file
transform, a live repository, a license that permits redistribution of
metadata). Build the prototype: a Wine helper process, a minimal Notepad++
host stub inside it, and an IPC bridge forwarding `NPPM_*` and Scintilla
messages for exactly those three plugins. Measure contract items 1, 2, 4, 6
and 7 against real binaries — real PE code, real Win32 calls, real answers
from the native editor.

*Deliverables.* the prototype under `qa/phase109/`; a measurement report with
one claim row per contract item per plugin; a go/no-go decision record naming
the tallest wall the measurement found, in the owner's terms.

*Gates.* a `qa/phase109` harness asserting the claim rows; every existing
plugin gate and the identity gates (phase 97/98 family) green on unchanged
code; `qa/phase80` doc gates green.

*Buys.* the answer to "is the mirror-host idea real on real binaries", for the
cheapest possible outlay — a no-go with a measured wall is worth more than a
go with a hope.

*Risks.* Wine setup and plugin ABI discovery may stall the prototype; the
report is the deliverable either way, and a stall is itself a measured result.

### Phase 110 — the bridge core, production

*Scope.* Promote the prototype into the application: Wine helper lifecycle
(spawn, monitor, kill), the host stub, IPC channels, the `NPPM_*` surface and
the Scintilla forwarding table as app modules; plugin registration as a second
provider; per-plugin failure isolation; lifecycle notifications; settings
persistence.

*Deliverables.* bridge modules; a `qa/phase110` harness (bridge road claims,
isolation claims, persistence claims); `docs/PLUGIN_API.md` and
`docs/PLUGIN_MIGRATION.md` extended with the bridged road.

*Gates.* the new harness; native plugin gates unchanged and green; identity
gates green; doc gates green.

*Buys.* contract items 1, 2, 3, 4 for any plugin the prototype cleared.

### Phase 111 — menus, toolbars, command routing

*Scope.* Bridged plugins' menu and toolbar entries into the port's own menu
bar and toolbar, with enablement, validation and check-state synchronised
through the bridge; command dispatch into the bridge; the reference-parity menu
surface untouched (bridged rows are additions beside it, never replacements).

*Deliverables.* routing code; a harness step that installs a bridged plugin
and measures its rows in the live surface; docs.

*Gates.* menu-surface gates extended only by measurement of a live bridged
plugin; parity gates unchanged and green.

*Buys.* contract item 1 in the surface, not only in the buffer.

### Phase 112 — Plugins Admin: provenance and the PE install road

*Scope.* Provenance in the Admin dialog (native vs bridged); the Install button
gains a road for PE packages — download from the catalog repository, verify
SHA-256 and Authenticode signature, register through the bridge; the
Installed / Incompatible / Deactivated tabs carry bridged plugins with honest
semantics. The standing deviation ("the port does not fetch and run third-party
machine code") is replaced by a recorded decision: the port fetches into the
bridge sandbox only, verified, and only on the owner's plugin road.

*Deliverables.* Admin dialog changes; an install-road harness (download,
verification failure roads, registration, removal); docs; the deviation record
replaced by decision record.

*Gates.* dialog gates extended by measurement; new install-road harness green.

*Buys.* contract item 5, and the inert button becomes honest in both
directions.

*Status — COMPLETE 2026-12-26 (phase 112, `qa/phase112`).* The road is built
and measured: download, SHA-256 pin (trust on first use, because the catalog
carries no hashes and no trusted index exists offline — and enforced
thereafter: a moved hash on the same version is refused, the tamper road),
extract under `<settings>/bridge-installed/`, register, spawn live; removal
kills the stub, drops the registration and the pin, deletes the directory. The
Install button is wired (the reference hands gup.exe the checked rows; the
port's list carries a selection, so the selected row is the row installed — a
recorded Tier-2 adaptation); the Installed tab carries provenance (`[bridged]`
on the display name, added from the bridge's own registration because the
manager never lists a non-native bundle); Remove routes bridged rows to the
removal road and leaves native rows on the reference's road. Two measurements
are recorded rather than hidden: Wine does not implement `WinVerifyTrust`, so
Authenticode verification is not available on this road — a limitation named,
not skipped; and the pin is trust-on-first-use by necessity, recorded as such.
Six rows green; phase 67 green on unchanged native gates.

### Phase 113 — dialog island discipline

*Scope.* Bridged plugins' dialogs render as managed islands: positioned inside
the app window frame, closed with the app, focus and modal rules consistent
with the app, and — contract item 6 — never above another application's
windows while the app is not frontmost. Measured through the window server's
own list, the way `qa/phase95`'s `popup_windows.py` measures the port's popups.

*Deliverables.* island management code; a harness with stacking and focus
claims; the app-bar deactivation gate re-run as regression proof.

*Gates.* the new island harness; the app-bar `deact` gate green; identity
gates green.

*Buys.* contract item 6, and the owner's 2026-12-25 bug class closed for the
plugin road too.

*Status — COMPLETE 2026-12-26 (phase 113, `qa/phase113`).* The island registry
lives in the stub's watchdog thread: enumerate, report, clamp into the app
frame, hide when the app is not frontmost, restore when it returns. The bridge
signals frame and focus through state files the watchdog polls, because the
stub's command channel is owned by its main thread and a plugin's modal dialog
occupies it until closed — measured. Two subtleties recorded: a plugin's
dialog steals key from our app (a false deactivation the bridge now guards
against, with a frontmost poll closing the hole transitions leave), and AppKit
calls from the control reader thread hung it (the move is dispatched to the
main thread). Six rows green, including `wine-program-error-windows=0`;
phases 95/97/98/80 green on the same build as regression proof.

### Phase 114 (optional, owner-funded) — native re-draws

Per popular plugin, re-draw its dialogs natively so even the pixels join the
app. Never started without the owner's word and a per-plugin budget; each
re-draw is an ordinary port task with its own gates.

## What this plan is not

It is not a promise that every catalog entry bridges: plugins built on
COM/OLE, Win32 threads or direct editor painting will fail per plugin, loudly,
and the exception list is part of the measurement. It is not a dependency on
Rosetta surviving: the engine slot is designed to be refilled. And it is not
a reason to touch the native plugin path: that path, its gates and its ABI are
the thing being protected, and every phase above proves it stayed untouched.