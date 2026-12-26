# Phase 110 — the bridge provider lives in the application

## What this phase was

Phase 109 measured the mirror-host prototype on real PE plugins and decided
go. This phase promotes it: `Sources/App/NppPluginBridge.{h,mm}` is the native
half inside the app — it spawns one Wine stub per enabled plugin from
`<settingsDir>/bridge.json`, answers their `NPPM_*` and Scintilla calls against
the LIVE editor (the active `NppEditorView`, the same Scintilla the user types
in), holds the provider list beside the native loader's without touching it,
isolates a stub that dies, broadcasts document notifications to the second
provider's ear, and reloads everything on the next launch. `tools/embed_wine.py`
is the build-time half of the owner's amendment — Wine ships inside the
artifact: the pinned official build extracts into the bundle's
`Resources/wine` with its manifest and the LGPL notice beside it, and
`tools/package.py` calls it at stage time together with the stub host.

## The heap rule, and the claim it bought

Phase 109's first work item: a string-returning `NPPM` message cannot be
answered with a pointer from another process's heap. The rule implemented here:
the bridge sends the string **by value** (`STR <text>`), the stub allocates the
UTF-16 copy on the Wine heap with `malloc`, and the plugin frees it with its own
`free()`. No pointer crosses the boundary in either direction.
`NPPM_GETPLUGINSCONFIGDIR` — the message Indent By Fold dereferenced a zero
answer from in phase 109 — is answered by it, and the harness verifies with that
very plugin: `heap-rule crash=0` where phase 109 measured `crash=1` on the same
call.

`done=0` is measured and deliberately not pinned: the plugin's first command
does not return against the current host model — it waits on a host affordance
the bridge does not answer yet (menu and host surface). That is phase 111's
routing work, named here rather than papered over: survival is the claim,
completion is the next phase's.

## What the harness measures

`qa/phase110/run.sh` launches the real app sandboxed with a bridge.json naming
two catalog plugins (the same SHA-256 pins phase 109 uses), drives the control
channel the bridge opens (DOC / NOTIFY / INVOKE / LIST, replies on the log like
every other claim here), kills a stub by hand for the isolation claim, relaunches
for the persistence claim, and embeds the pinned Wine into a scratch bundle for
the packaging claim. Eleven rows, pinned in `expected.txt`, each with its
argument printed beside it.

Two measurement notes the harness carries honestly:

* **Slot attachment order is not spawn order.** Two runs of this phase swapped
  which slot a plugin got. The claims therefore address plugins by the name the
  log reports and look slot ids up from it; the bridge assigns slots by the
  plugin path each stub announces with `HELLO` at connect, with a
  next-free-slot fallback, and the race that motivated it (a stub connecting
  before the table was complete) is fixed by building every slot before any
  stub spawns.
* **The control channel is one connection, read until the peer closes.** The
  first version closed after one batch and broke the pipe on the second command
  — measured, and the reader is a loop now.

## Files

| file | what it is |
|---|---|
| `Sources/App/NppPluginBridge.{h,mm}` | the provider in the app: lifecycle, IPC, live-editor answers, isolation, notifications, persistence |
| `Sources/App/AppDelegate.mm` | the three hooks: start after the native loader's boot, the active view manager at window creation, stop at terminate |
| `Sources/App/NppCommandDispatcher.mm` | `NPPN_FILEOPENED` broadcast to the stubs beside the native notify |
| `tools/embed_wine.py` | fetch/verify/extract the pinned Wine into a bundle, manifest + LGPL notice |
| `tools/package.py` | stage-time call: Wine embedded, stub host beside it |
| `qa/phase109/stubhost.c` | the stub: `HELLO` identity, the `STR` heap-rule allocation |
| `qa/phase110/` | run.sh, expected.txt, this README |

## Running it

```
NPP_QA_P109_WINE="<wine root>" NPP_QA_P109_WINE_TARBALL="<tarball>" zsh qa/phase110/run.sh
```

The Wine root is the dev copy; the bundle embedding is what ships (phase 110's
packaging, verified by the embed claim). A missing Wine or bridge.json leaves
the native path untouched — the bridge is additive by law, and the app boots
without it.