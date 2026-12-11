// NppWinStylePlugin.h — STEP 1 + STEP 2 of a plugin that was written for Windows.
//
// This is the Phase-67 migration fixture (`docs/PLUGIN_MIGRATION.md`). Where
// SamplePlugin/ is the *native* shape (it includes NppPluginInterface.h and never
// mentions Win32), this folder is the other half of the guide: a plugin written
// the way a Windows plugin is written — `<windows.h>`, `TEXT()`, `TCHAR`,
// `::SendMessage`, `__declspec(dllexport)`, a `DllMain` — carried over with the
// smallest honest set of edits, and nothing else. It is built by its own target
// (`NppWinStylePlugin`) whose only special setting is
// `$(SRCROOT)/NppCore/include/wincompat` on the header search path, and the suite
// (Phase 67) loads the resulting bundle through the real loader and checks that
// every claim the guide makes about it is true.
//
// The edits are numbered STEP A/B/C/… and each one is a section of the guide:
//
//   STEP A  the includes            — §3   (unchanged names, resolved by the
//                                          opt-in wincompat layer)
//   STEP B  the ::SendMessage seam  — §4   (one 3-line function, because the
//                                          host's SendMessage is a function
//                                          pointer setInfo hands over)
//   STEP C  DllMain                 — §5.1 (the constructor/destructor pair,
//                                          behind the `_WIN32` guard the plugin
//                                          already has for other reasons)
//   STEP D  the exports             — §5.2 (nothing: `__declspec(dllexport)` is
//                                          a no-op macro, the .def file is
//                                          deleted)
//   STEP E  the paths               — §5.3 (wchar_t path -> UTF-8 for the C
//                                          library, `/` separators)
//   STEP F  the format strings      — §8   (`%ls` for a wide argument, ASCII-only
//                                          literals, the return value checked)
//   STEP G  the byte-based SCI_*    — §5.7 (Scintilla's API is UTF-8 `char*` on
//                                          both platforms, so a TCHAR buffer has
//                                          to be converted before SCI_SETTEXT)
//
// Copyright (C)2025 Notepad++ macOS port contributors.
// SPDX-License-Identifier: GPL-3.0-or-later
#pragma once

// STEP A — the includes a Windows plugin writes, unchanged. The port's own
// headers carry the same ids and the same structs; the wincompat layer is what
// makes these three names resolve (docs/PLUGIN_MIGRATION.md §3).
#include <windows.h>
#include "PluginInterface.h"
#include "Notepad_plus_msgs.h"
#include "menuCmdID.h"
#include "Scintilla.h"

#include <string>

// STEP 1 (the template's own step, unchanged): the name the Plugins popup shows.
// `TEXT()` is why the whole file can stay in Windows idiom — on macOS it expands
// to `L"..."` (wincompat/windows.h).
const TCHAR NPP_PLUGIN_NAME[] = TEXT("NppWinStyle Migrated");

// The name `NPPM_MSGTOPLUGIN` matches on. The reference's comment says "the
// complete module name (with the extension .dll)"; here it is the bundle's
// directory name, which is what the host records as the module name
// (NppPluginsManager.cpp, the same string the Debug Info list prints).
const TCHAR NPP_MODULE_NAME[] = TEXT("NppWinStylePlugin.bundle");

// The version the Debug Info list shows comes from CFBundleShortVersionString
// (the Tier-3 counterpart of the DLL's file-version resource), so this constant
// is only what the plugin tells other plugins — kept equal to MARKETING_VERSION.
const TCHAR NPP_WINSTYLE_VERSION[] = TEXT("2.0.0");

// The plugin's own cross-plugin protocol. The host never interprets these; it
// finds the module by name and hands `CommunicationInfo` through untouched
// (PluginsManager.cpp:764-800).
enum WinStyleMessage : long
{
	// info: wchar_t[64] — filled with NPP_WINSTYLE_VERSION.
	kWinStylePing = 71,
	// info: nullptr — the callee only counts the call.
	kWinStyleCount = 72,
};

// STEP 2 (the template's own step, unchanged): the command table.
// 4 rows, 3 commands + the NULL separator the reference counts in `nbFunc`.
#define nbFunc 4
#define commandCount() 3

extern NppData nppData;
extern FuncItem funcItem[nbFunc];

// The plugin's own state, read by the suite through the status bar and the
// settings file (`NppWinStylePlugin.ini` in the config dir).
extern int gReadyCount;
extern int gActivateCount;
extern int gMsgToPluginCount;
extern int gRelayCount;
extern int gCommandCount;
extern int gRunCount;

// The two functions the settings file is written by (the write command, and the
// unload path — see STEP C).
void loadSettings();
void saveSettings();

// Where the plugin's own file lives, from the two-call NPPM_GETPLUGINSCONFIGDIR
// (STEP E).
std::string settingsPath();
