# Vendored: Scintilla 5.6.9 (Cocoa frontend)

| | |
|---|---|
| **Component** | Scintilla editor engine |
| **Version** | 5.6.9 (`version.txt` copied) |
| **Copied from** | `~/Desktop/notepad-plus-plus/scintilla/` @ git commit `289282a6e36fddfbb0f3a0a4f29d840597bc5373` |
| **Copied on** | 2026-11-19 (Phase 2) |
| **License** | HP-style license, see `LICENSE.txt` (copied) |
| **Modifications** | **None.** Byte-for-byte copies. |

## What was vendored and why

| Path | Contents | Role |
|---|---|---|
| `src/` | 33 `.cxx` + 41 `.h` | Platform-independent Scintilla engine (same code the Windows build compiles) |
| `include/` | `Scintilla.h`, `ScintillaTypes.h`, `ILexer.h`, … | Public SCI_* messages/structures API — identical identifiers to Windows |
| `cocoa/` | `PlatCocoa.*`, `ScintillaCocoa.*`, `ScintillaView.*`, `InfoBar.*`, `QuartzText*` headers | Native Cocoa/Quartz platform layer — the macOS counterpart of Windows' `scintilla/win32` |
| `cocoa/res/` | cursor/info-bar images | Bundled at Phase 71 (icon pass) |

Notes:
- `QuartzTextLayout.h` / `QuartzTextStyle.h` are **header-only** in 5.6.9 (no `.mm`); the reference `Scintilla.xcodeproj` Sources phase confirms only `PlatCocoa.mm`, `ScintillaCocoa.mm`, `ScintillaView.mm`, `InfoBar.mm` compile.
- Reference Cocoa build settings mirrored: **C++17**, **ARC**, frameworks **Cocoa + QuartzCore**, no special preprocessor defines.
- `cocoa/ScintillaTest`, `cocoa/Scintilla` (framework project), `gtk/`, `qt/`, `win32/`, `test/`, `scripts/`, `doc/` were **not** vendored.
- Lexilla arrives in Phase 3 (`Vendor/lexilla/`).
