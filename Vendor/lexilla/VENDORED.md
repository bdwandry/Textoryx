# Vendored: Lexilla 5.5.5 (lexers)

| | |
|---|---|
| **Component** | Lexilla lexer library (syntax engines) |
| **Version** | 5.5.5 (`version.txt` copied) |
| **Copied from** | `~/Desktop/notepad-plus-plus/lexilla/` @ git commit `289282a6e36fddfbb0f3a0a4f29d840597bc5373` |
| **Copied on** | 2026-11-19 (Phase 3) |
| **License** | HP-style license, see `LICENSE.txt` (copied) |
| **Modifications** | **None.** Byte-for-byte copies. |

## What was vendored

| Path | Contents | Role |
|---|---|---|
| `src/Lexilla.cxx` | 1 file | Lexer registry + `Lexilla::CreateLexer(name)` entry point |
| `lexlib/` | 12 `.cxx` + 17 `.h` | Shared lexer framework (`LexerModule`, `WordList`, `StyleContext`, …) |
| `lexers/` | 128 `.cxx` | All language lexers (C++, XML, Python, …) — same ones Windows ships |
| `include/` | `Lexilla.h`, `SciLexer.h`, `LexicalStyles.iface` | Public API + `SCLEX_*`/`SCE_*` constants |

Notes:
- Linked **statically** (the reference test app uses `dlopen`; a static link needs no dynamic loading — `CreateLexer` is a plain symbol on macOS since `LEXILLA_CALL` is empty there).
- `CatalogueModules.h` is header-only in 5.5.5, so `Lexilla.cxx` + `lexlib` + `lexers` is the complete library.
- **`winshim/windows.h`** (new file, the only non-vendored item here): Notepad++'s UDL lexer `LexUser.cxx` (`lmUserDefine`) includes `<windows.h>` but uses **no Win32 API** (only `NULL`). Rather than edit the vendored file, macOS satisfies the include with this minimal shim, keeping `LexUser.cxx` byte-identical to Windows. See `docs/PORTING_MAP.md`.
- App pattern (mirrors the reference Cocoa test app and Windows `ScintillaEditView`): `Lexilla::CreateLexer(name)` → `SCI_SETILEXER`.
- `test/`, `scripts/`, `examples/`, `bin/`, `doc/` and all build scaffolding (`.vcxproj`, `.mak`, `.pro`) were not vendored.
