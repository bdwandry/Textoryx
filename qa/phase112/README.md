# Phase 112 — the install road: the button fetches, verifies, registers, and removes

## What this phase was

The owner's decision of 2026-12-26 replaced the standing deviation — "the port
does not fetch and run third-party machine code" — with a recorded decision:
the port fetches **into the bridge sandbox only**, verified, and only on the
plugin road. This phase built that road and made the Admin dialog honest in
both directions.

`NppPluginBridge` gained `installCatalogName:repository:version:completion:`
and `removeInstalled:`. The road: download the catalog entry's package;
compute its SHA-256; compare against the pin recorded at first install (a
later download of the same version whose hash moved is **refused** — the
tamper road; a different version re-pins, because an upgrade is a new
package); extract the package's dll under `<settings>/bridge-installed/<name>/`;
record the pin, the url and the version in `bridge.json`'s `installs` section;
register the plugin in `bridge.json`'s `plugins`; and spawn its stub live. The
removal road kills the stub, drops the registration and the pin, and deletes
the directory.

The pin is **trust on first use**, and that is recorded rather than hidden:
the catalog carries no hashes and no trusted index exists offline, so the
first download's hash is the pin and every download after it is checked
against it. The Authenticode question is measured and recorded too: Wine does
not implement `WinVerifyTrust`, so Authenticode verification is not available
on this road — a limitation named, not silently skipped.

## The dialog

`installClicked` is no longer inert: the selected Available row's catalog
record drives the road, and on success the lists rebuild. The reference hands
gup.exe the **checked** rows (pluginsAdmin.cpp:460-468); the port's list
carries a selection, so the selected row is the row installed — a documented
Tier-2 adaptation, recorded here rather than papered over. The Installed tab
gains provenance: a bridged plugin is not a native bundle, so the manager
never lists it; its row is added from the bridge's own registration, marked
`[bridged]` on the display name, so the tab shows what is installed and of
which kind. `removeClicked` routes bridged rows to the removal road and leaves
native rows on the reference's road untouched.

## What the harness measures

`qa/phase112/run.sh` drives the road headlessly over the control channel — the
same method the button calls — and reads every claim from outside: the
bridge's log, `bridge.json` on disk, and the stub that loads. Six rows, pinned:

| row | claim |
|---|---|
| `install ok=1` | the catalog entry downloaded, extracted under the sandbox, registered, stub spawned |
| `pin recorded=1` | the SHA-256 recorded at first install |
| `registered sandboxed=1` | the registration's path lives under `bridge-installed/` |
| `stub loaded=1` | the installed plugin's stub came up under Wine |
| `pin refusal=1` | the same version with a moved hash is refused — the tamper road |
| `remove ok=1 clean=1` | the removal road leaves `bridge.json` clean |

## Two lessons, recorded where they happened

1. **`whitespaceCharacterSet` does not trim newlines.** The control channel's
   lines carry trailing newlines, and the removal road's name kept one: the
   registration then never matched and the removal "succeeded" while cleaning
   nothing. `whitespaceAndNewlineCharacterSet` is the set that means what it
   sounds like. Measured by a byte-level telemetry line (`last-byte=0a` after
   a trim that should have removed it).
2. **A newline inside a logged string splits the log line.** Several hours
   went into reading "truncated" log lines as a truncation; they were complete
   lines broken by an embedded newline in a name. A claim's transport was fine;
   the reading of it was not. The telemetry that settled it went to its own
   file, because a claim may not rest on a transport whose line breaks it
   cannot explain.

## Gates

`qa/phase112` six rows green. `qa/phase67` green — the native plugin gates and
the user's tree untouched. Phase 80 green after the entry, the tables' rows and
the header lines. The deviation is replaced by the decision record in
`docs/HANDOVER.md`; the plan's phase-112 gates are met.

## Files

| file | what it is |
|---|---|
| `Sources/App/NppPluginBridge.{h,mm}` | the install and removal roads, the pin, the sandbox, the live spawn |
| `Sources/App/NppPluginsAdminDialog.mm` | the Install button wired, the Installed provenance rows, the Remove road |
| `qa/phase112/` | run.sh, expected.txt, this README |