# PORTING_CONVENTIONS.md — rules for porting Windows code to this project

Every phase that touches Windows source code follows this document. It exists so
the port stays *traceable* (any line can be diffed against the Windows
reference), *honest* (no faked Win32 behaviour), and *reviewable*.

## 1. The golden rules

1. **Reference repo is read-only.** `~/Desktop/notepad-plus-plus` is never
   written to. Verify `git status --porcelain` is clean at the end of every phase.
2. **Copy first, adapt minimally.** Ported files start as verbatim copies of the
   Windows source *including their GPL copyright/license headers*. Adaptations
   are made only where the code cannot compile or run, are kept as small as
   possible, and are marked with a `// macOS port:` comment stating what changed
   and why.
3. **No Win32 emulation.** Never fake `windows.h` semantics to make Win32 logic
   "work". Win32 *API usage* is replaced by a native macOS mechanism (see
   [`PLATFORM_MAPPING.md`](PLATFORM_MAPPING.md)) or re-implemented. Shims exist
   only for compile-time names proven to carry no runtime Win32 behaviour
   (e.g. `Vendor/lexilla/winshim/windows.h` for `LexUser.cxx`).
4. **Same data model.** Command IDs (`IDM_*`), message IDs (`SCI_*`, `NPPM_*`),
   enum values, XML schemas (`config.xml`, `shortcuts.xml`, `session.xml`,
   `langs.model.xml`, …), and the `VK_*` key model stay identical to Windows so
   files, sessions and shortcuts remain interchangeable with the Windows app.
5. **NppCore purity.** Nothing in `NppCore/` may include `<windows.h>`,
   `<AppKit/*>`, or `<Cocoa/*>` (comments referencing them are fine). OS
   services reach the core through abstract interfaces implemented by the
   Objective-C++ layer, or through documented Tier-3 native ports.
6. **Windows-only target.** The port supports macOS only; do not add
   cross-platform scaffolding for other OSes.

## 2. Port tiers (from PORTING_MAP.md §4)

| Tier | Meaning | Procedure |
|---|---|---|
| 1 | Compiles as-is (Scintilla, Lexilla, pugixml, uchardet, json, crypto, `Utf8*`, `menuCmdID.h`, `keys.h`) | Byte-identical copy, add to target, prove with runtime check |
| 2 | Portable C++ logic with incidental Win32 includes | Copy verbatim → swap Win32 includes for `NppBaseTypes.h`/`NppConstants.h`/portable equivalents → keep algorithms line-identical |
| 3 | Win32 mechanism with no portable form | Write a native macOS module with the *same interface and semantics*, document the Windows→macOS mapping table in the header (model: `NppCore/include/FileInterface.h`) |
| 4 | Win32 UI (dialogs, menus, controls) | Recreate in AppKit with 1:1 layout/behaviour; every control and command mapped; screenshot compared against Windows reference |

## 3. Standard procedure per ported module

1. **Study** the Windows file: includes, external symbols, Win32 usage
   (`grep -nE "windows\.h|::[A-Z]|WM_|H[A-Z][a-z]|DWORD|L\"" file`).
2. **Copy** it into its destination (`NppCore/` for logic, `Sources/` for UI).
3. **Adapt** per §1.2; record each adaptation in the header comment block.
4. **Prove** it at runtime: extend `NppCore::selfTest()` (logic) or the
   AppDelegate runtime checks (UI) with assertions that exercise the ported
   code paths with known inputs/outputs.
5. **Verify:** `tools/build_and_screenshot.sh <phase-dir>` →
   `BUILD SUCCEEDED`, console checks green, screenshot sane.
6. **Diff-capture:** `diff` the ported copy against the Windows original and
   confirm every difference is an adaptation you intended and documented.
7. **Document:** phase entry in `PHASE_LOG.md`, module row in
   `PORTING_MAP.md` §6, new mechanism rows in `PLATFORM_MAPPING.md` if a new
   Win32→macOS mapping was introduced.

## 4. Naming & layout conventions

- Ported files keep their Windows file names (`Utf8_16.cpp`, `Buffer.cpp`) for
  grep-ability between the two trees.
- macOS-only replacements use the Windows class name only when interface-identical
  (`POSIX_IO_File` is the documented exception: renamed because the class *is*
  the port, referenced from verbatim call sites via a one-line change).
- Objective-C++ UI classes are prefixed `Npp` (`NppEditorView`, `NppMainWindow`).
- Vendored third-party trees (`Vendor/**`) stay byte-identical; project-specific
  additions live next to them (`winshim/`, `VENDORED.md`), never inside them.

## 5. GPL / licensing

Notepad++, Scintilla and Lexilla are GPL. Every ported or vendored file keeps
its original copyright/license header intact; new files that are derivative
carry the same GPL header; genuinely new project files state GPL too. Vendored
trees keep their `License.txt`/`LICENCE` files, and `Vendor/*/VENDORED.md`
records the exact source commit (`289282a6e36fddfbb0f3a0a4f29d840597bc5373`).

## 6. Phase workflow

Each phase: implement → build → runtime-check → screenshot → update
`PHASE_LOG.md` (status row ✅ + log entry + current-phase pointer + progress
count) → update `PORTING_MAP.md`/`PLATFORM_MAPPING.md` as applicable → verify
host repo clean → recap with status table → **stop and wait for the user's
"continue"**.
