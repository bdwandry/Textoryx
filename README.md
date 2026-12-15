# Notepad++ for macOS

> **Written by AI — all of the code, the tests and the docs.** No source file, QA harness or
> page under `docs/` in this repository was hand-written by a human. They were produced by AI
> coding agents working through the port phase by phase, under a human owner's direction. The
> commits follow that fact rather than hiding it: 26 of the 28 carry a `Co-Authored-By` trailer
> naming the model — **Qwen 3.8 Flash Next**, working in OpenCode — and say what it was asked to
> do. The two that do not are named here rather than left to be found: `1334f53`, the initial
> import, which squashed the earlier phases into one commit and so names no model, and `4ac0f91`,
> a one-file edit to `AGENTS.md`. So read the whole tree as AI-generated, and the per-commit
> record as starting after the import.
>
> What the AI did not do is the other half of the disclosure: it did not decide what this port
> should be, and it did not decide when it was right. Every requirement, defect report,
> screenshot, acceptance call and product decision came from the human owner — including the
> defects that only daily use turns up, which is where most of the recent phases came from.
> Two large parts of this were never AI-written at all: the vendored engines (Scintilla,
> Lexilla, uchardet, pugixml, boostregex) and the Notepad++ logic this port ports, which are
> their own authors' human work, kept byte-for-byte or with their copyright headers intact
> under their own licences.
>
> Practical consequence for reading everything below: the prose is AI-generated and should be
> read like any unreviewed claim. The numbers are a different matter — they are not typed by
> anyone. The documents that carry counts (`docs/FEATURE_CHECKLIST.md`, `docs/REGRESSION.md`,
> the release and state tables in `docs/HANDOVER.md` and `docs/RELEASE_NOTES.md`,
> `docs/SHORTCUTS.md`) are generated from the code and the built artifacts, and their harnesses
> fail when the two stop agreeing; every `file:line` citation anywhere in `docs/` is checked
> against the file it names. Where a number is hand-written prose rather than a generated one,
> treat it as the claim it is.

> **Unofficial. Independent. Not affiliated.** This is not an official Notepad++
> product and it is not endorsed, sponsored, reviewed or approved by Don Ho, the
> Notepad++ authors, or the Notepad++ project — none of them were involved in it in
> any way. **"Notepad++" is a trademark of its owner**, and it appears here only to
> describe what this software ports, the way "compatible with" does; it is not a claim
> about who made this, and nothing here should be read as coming from them. Please
> take support questions and bug reports to the maintainers of *this* repository, not
> to theirs.
>
> **What it is:** a native macOS **recreation** of Notepad++ — written in Objective-C++
> and AppKit against the original C++ source, not a wrapper, not an emulator, not a
> Wine/CrossOver bottle, not a re-skin. **What it is for:** to *resemble* the Windows
> program as closely as macOS allows. Same windows, menus, keys, dialogs, config files
> and behaviour, deliberately including the original's quirks, so that a person moving
> between the two does not have to relearn an editor. Where macOS genuinely will not
> allow something, the difference is written down rather than quietly faked
> ([`docs/PLATFORM_MAPPING.md`](docs/PLATFORM_MAPPING.md)).

A native macOS port of [Notepad++](https://notepad-plus-plus.org/), built as a faithful 1:1 logic and functionality port of the Windows original.

> **Ported from one commit, not from a description of the app.**
> [`289282a6e36fddfbb0f3a0a4f29d840597bc5373`](https://github.com/notepad-plus-plus/notepad-plus-plus/commit/289282a6e36fddfbb0f3a0a4f29d840597bc5373)
> — upstream `master`, 2026-11-19, *"Fix moving doc tab forward/backward not respect pinned doc
> condition"*, 18 commits past the `v8.9.9.1` tag. Every ported routine, every golden table and
> every `file:line` citation in these docs resolves against **that** checkout, and the vendored
> Scintilla 5.6.9 and Lexilla 5.5.5 were copied from the same commit
> (`Vendor/scintilla/VENDORED.md`, `Vendor/lexilla/VENDORED.md`). The version the application
> reports — `8.9.9.1` — is that release's own version string, kept in the reference's four
> notations from one struct; it is not this port's age. The version story, and the gate that
> refuses a package whose notations disagree, are in
> [`docs/PACKAGING.md`](docs/PACKAGING.md), "One version, in the reference's four notations".

- **Not a shim, wrapper, or Wine container.** This is a native macOS application (Objective-C++ / AppKit + C++) that uses the *same* Scintilla editing engine (5.6.9, Cocoa frontend) and the *same* Lexilla lexers (5.5.5) as the Windows build, with the platform-independent Notepad++ C++ logic ported from the original source and the Win32 UI layer recreated in AppKit to look and behave the same.
- **Reference source (read-only):** `~/Desktop/notepad-plus-plus` — never modified.
- **Target:** macOS 15 Sequoia (Apple Silicon).
- **Open & build:** `NotepadPlusPlus.xcodeproj` in Xcode 16+, then ⌘R — the scheme
  defaults to **Release**, the shipping configuration; Debug is a flip in Edit Scheme.

## Documentation

| Document | Purpose |
|---|---|
| [`AGENTS.md`](AGENTS.md) | Project rules: read-only host constraint, documentation-during-development rule, phase workflow |
| [`docs/USER_GUIDE.md`](docs/USER_GUIDE.md) | **Start here to use it.** The window, the menus, the files, what differs from Windows, and what is not implemented yet |
| [`docs/SHORTCUTS.md`](docs/SHORTCUTS.md) | **Generated.** Every default key: the Mac chord, the Windows chord it comes from, and the nine keys macOS would not let the port take |
| [`docs/PHASE_LOG.md`](docs/PHASE_LOG.md) | The 97-phase pipeline (Phase 0 → Phase 96), **all 97 ✅**, with a log of every completed phase |
| [`docs/PORTING_MAP.md`](docs/PORTING_MAP.md) | Full audit of the Windows source: module inventory, dependencies, and which phase ports each module |
| [`docs/PLATFORM_MAPPING.md`](docs/PLATFORM_MAPPING.md) | Windows mechanism → macOS equivalent map (message loop, registry, plugins, printing, …) |
| [`docs/FEATURE_CHECKLIST.md`](docs/FEATURE_CHECKLIST.md) | **Generated** item-by-item checklist of the Windows feature surface (`IDR_M30_MENU` + the tray popup + the two default key tables) against the port's own live menus: 699 menu rows, 568 parity, 4 decided, 0 unexplained. Do not edit — `qa/phase78/checklist.py report` writes it and the harness fails if it differs from the data |
| [`docs/PLUGIN_API.md`](docs/PLUGIN_API.md) | The plugin system: the six-export ABI, the `NPPM_*`/`NPPN_*` channels, and the port's `.bundle` design (loader, host, index, the worked example) |
| [`docs/PLUGIN_DEVELOPMENT.md`](docs/PLUGIN_DEVELOPMENT.md) | Writing a new plugin for this port: the layout, the six exports, the build target, installing, debugging, and what will not work |
| [`docs/PLUGIN_MIGRATION.md`](docs/PLUGIN_MIGRATION.md) | Migrating a Windows plugin to the port — what changes, what the compiler catches, and what has no answer here |
| [`docs/PORTING_CONVENTIONS.md`](docs/PORTING_CONVENTIONS.md) | Rules for porting: copy-first, minimal documented diffs, port tiers, `NppCore` purity, licensing |
| [`docs/BUILD.md`](docs/BUILD.md) | Build/run/QA guide: XcodeGen flow, targets, `tools/build_and_screenshot.sh`, troubleshooting, packaging |
| [`docs/PACKAGING.md`](docs/PACKAGING.md) | Phase 81: the signed `.app`, the DMG and the portable zip — the install map, the seal, the entitlements, and what a sealed bundle costs the reference's behaviour |
| [`docs/REGRESSION.md`](docs/REGRESSION.md) | Phase 82: the final regression — every earlier harness re-run with its totals, the 21 screenshot pairs against the Windows original re-measured, every caption joined to the resource that owns it, and the one visual delta that was left |
| [`docs/RELEASE_NOTES.md`](docs/RELEASE_NOTES.md) | Phase 83: the release itself — version, artifacts, checksums, signing truth, install and verification, and the known limitations, every number generated from the artifacts |
| [`docs/HANDOVER.md`](docs/HANDOVER.md) | Phase 83: the handover — what the port is, how to build and test it, the ladder of every runnable harness, the 1:1 audit with its gaps counted, why there is no open issue left, and what will hurt a new maintainer |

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
