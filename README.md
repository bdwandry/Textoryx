# Textoryx

A native macOS editor, and a 1:1 recreation of Notepad++ — written in Objective-C++ and AppKit
against the original C++ source, not a wrapper, an emulator or a Wine bottle. What it is for: to resemble the Windows
program — the same windows, menus, keys, dialogs, config files and behaviour — so nobody has to
relearn an editor. Where macOS genuinely refuses something, the difference is written down rather
than faked ([`docs/PLATFORM_MAPPING.md`](docs/PLATFORM_MAPPING.md)).

Ported from: [`289282a6e36f…`](https://github.com/notepad-plus-plus/notepad-plus-plus/commit/289282a6e36fddfbb0f3a0a4f29d840597bc5373) —
upstream `master`, 2026-11-19, 18 commits past `v8.9.9.1`. The version the app reports
(`8.9.9.1`) is that release's own, not this port's age; see [`docs/PACKAGING.md`](docs/PACKAGING.md).

**Project Affiliation**

Unofficial, and not affiliated. This is not an official Notepad++ product, and it is not endorsed,
approved or reviewed by Don Ho or the Notepad++ project, none of whom were involved in it.
"Notepad++" is a trademark of its owner and appears here only to say what this software is a port
of. Bug reports belong in this repository, not in theirs.

**AI Disclosure**

This software is developed with strong assistance from AI coding agents and with humans leading
the ideas, testing, and debugging. We say this openly because it shaped how the project was built.
If you are not happy with AI-developed code, this software is not for you. The acknowledgement
below is equally important: this would not exist without
[Notepad++](https://notepad-plus-plus.org/) and [Scintilla](https://www.scintilla.org/), largely
written by hand.

## Documentation

| Document | Purpose |
|---|---|
| [`AGENTS.md`](AGENTS.md) | Project rules: read-only host constraint, documentation-during-development rule, phase workflow |
| [`docs/USER_GUIDE.md`](docs/USER_GUIDE.md) | **Start here to use it.** The window, the menus, the files, what differs from Windows, and what is not implemented yet |
| [`docs/SHORTCUTS.md`](docs/SHORTCUTS.md) | **Generated.** Every default key: the Mac chord, the Windows chord it comes from, and the nine keys macOS would not let the port take |
| [`docs/PHASE_LOG.md`](docs/PHASE_LOG.md) | The 98-phase pipeline (Phase 0 → Phase 97), **all 98 ✅**, with a log of every completed phase |
| [`docs/PORTING_MAP.md`](docs/PORTING_MAP.md) | Full audit of the Windows source: module inventory, dependencies, and which phase ports each module |
| [`docs/PLATFORM_MAPPING.md`](docs/PLATFORM_MAPPING.md) | Windows mechanism → macOS equivalent map (message loop, registry, plugins, printing, …) |
| [`docs/FEATURE_CHECKLIST.md`](docs/FEATURE_CHECKLIST.md) | **Generated** item-by-item checklist of the Windows feature surface (`IDR_M30_MENU` + the tray popup + the two default key tables) against the port's own live menus: 699 menu rows, 567 parity, 5 decided, 0 unexplained. Do not edit — `qa/phase78/checklist.py report` writes it and the harness fails if it differs from the data |
| [`docs/PLUGIN_API.md`](docs/PLUGIN_API.md) | The plugin system: the six-export ABI, the `NPPM_*`/`NPPN_*` channels, and the port's `.bundle` design (loader, host, index, the worked example) |
| [`docs/PLUGIN_DEVELOPMENT.md`](docs/PLUGIN_DEVELOPMENT.md) | Writing a new plugin for this port: the layout, the six exports, the build target, installing, debugging, and what will not work |
| [`docs/PLUGIN_MIGRATION.md`](docs/PLUGIN_MIGRATION.md) | Migrating a Windows plugin to the port — what changes, what the compiler catches, and what has no answer here |
| [`docs/PLUGIN_BRIDGE_PLAN.md`](docs/PLUGIN_BRIDGE_PLAN.md) | The plan, not a record: Windows-plugin compatibility through a mirror-host bridge over Wine — architecture, the seven-item interface contract, and phases 109 onward with their gates |
| [`docs/PORTING_CONVENTIONS.md`](docs/PORTING_CONVENTIONS.md) | Rules for porting: copy-first, minimal documented diffs, port tiers, `NppCore` purity, licensing |
| [`docs/BUILD.md`](docs/BUILD.md) | Build/run/QA guide: XcodeGen flow, targets, `tools/build_and_screenshot.sh`, troubleshooting, packaging |
| [`docs/PACKAGING.md`](docs/PACKAGING.md) | Phase 81: the signed `.app`, the DMG and the portable zip — the install map, the seal, the entitlements, and what a sealed bundle costs the reference's behaviour |
| [`docs/REGRESSION.md`](docs/REGRESSION.md) | Phase 82: the final regression — every earlier harness re-run with its totals, the 21 screenshot pairs against the Windows original re-measured, every caption joined to the resource that owns it, and the one visual delta that was left |
| [`docs/RELEASE_NOTES.md`](docs/RELEASE_NOTES.md) | Phase 83: the release itself — version, artifacts, checksums, signing truth, install and verification, and the known limitations, every number generated from the artifacts |
| [`docs/HANDOVER.md`](docs/HANDOVER.md) | Phase 83: the handover — what the port is, how to build and test it, the ladder of every runnable harness, the 1:1 audit with its gaps counted, why there is no open issue left, and what will hurt a new maintainer |

## Build & requirements

- **Target:** macOS 15 Sequoia (Apple Silicon).
- **Open & build:** `Textoryx.xcodeproj` in Xcode 16+, then ⌘R — the scheme defaults to
  **Release**, the shipping configuration; Debug is a flip in Edit Scheme. Full guide:
  [`docs/BUILD.md`](docs/BUILD.md).
- **Same engines as the Windows build:** the *same* Scintilla editing engine (5.6.9, Cocoa
  frontend) and the *same* Lexilla lexers (5.5.5), vendored under `Vendor/`; the
  platform-independent Notepad++ C++ logic is ported from the original source, and the Win32 UI
  layer is recreated in AppKit to look and behave the same. Not a shim, wrapper or Wine
  container.
- **Reference source (read-only):** `~/Desktop/notepad-plus-plus` — never modified.

## QA harness

```sh
tools/build_and_screenshot.sh <phase-dir>     # build → launch → screenshot → qa/<phase-dir>/
```

Every phase stores its evidence (`build.log`, `console.log`, `screenshot.png`) under `qa/`.

## Porting strategy (summary)

| Windows original | macOS port |
|---|---|
| Scintilla Win32 (`scintilla/win32`) | Scintilla Cocoa (`scintilla/cocoa`) — **same engine, same SCI_ messages** |
| Lexilla lexers | Identical Lexilla 5.5.5 sources, compiled natively |
| Notepad++ C++ core (`PowerEditor/src`) | Ported into `NppCore` C++ static library |
| Win32 dialogs (`.rc` files, 70 dialogs) | AppKit windows/controllers with 1:1 layout, same controls, same behavior |
| Win32 menus (569 `IDM_` commands) | In-window Windows-style menu bar, same `IDM_` command IDs |
| Registry / `.ini` | Same XML config formats (`config.xml`, `session.xml`, `shortcuts.xml`, …) |
| DLL plugins (`PluginInterface.h`, 118 `NPPM_` + 33 `NPPN_` messages) | `.bundle` plugins with a ported plugin API — the whole block is done: design ✅62, loader ✅63, menu + messages ✅64, index + Plugins Admin ✅65, the worked example + install harness ✅66, the Windows→Mac migration guide ✅67, the message surface served by a real plugin ✅86 (104 of 118), `NPPM_GETMENUHANDLE` answering the live menu ✅87, and a plugin's own dockable panel ✅88 (see `docs/PLUGIN_API.md`, `docs/PLUGIN_MIGRATION.md`) |
| `FindFirstFileChangeNotification` | FSEvents |
| `WM_COPYDATA` single instance | Mach ports / `NSApplicationDelegate` reopen |
| GDI printing | `NSPrintOperation` / Core Graphics |
| IAT-hook dark mode (`NppDarkMode`) | `NSAppearance` (dark aqua) |
| NSIS installer + `signtool` (`.exe`, `.msi`, portable `.zip`) | the `.app` directory itself, sealed by `codesign` with the hardened runtime and entitlements, shipped as a DMG and a portable zip (`tools/package.py`, Phase 81) — no installer, no MSI, no uninstaller, and why is in `docs/PACKAGING.md` |
