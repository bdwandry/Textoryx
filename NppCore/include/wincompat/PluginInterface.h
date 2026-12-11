// PluginInterface.h — the reference's header name, for the macOS port's opt-in
// migration layer (docs/PLUGIN_MIGRATION.md §3).
//
// A Windows plugin writes `#include "PluginInterface.h"`. The port's own copy of
// that contract is `NppPluginInterface.h` (the six exports, NppData, FuncItem,
// ShortcutKey — same field names, same order, same values, with the three HWNDs
// opaque and `_sendMessage` added as the ::SendMessage seam). This file is the
// alias, plus the six export declarations the reference's file carries
// (PluginInterface.h:65-72), so a plugin that relied on them being declared
// there still compiles.
//
// Opt-in: only found through NppCore/include/wincompat/ on the header search
// path. A plugin written the native way (SamplePlugin/) includes
// NppPluginInterface.h directly and never sees this file.
//
// Copyright (C)2025 Notepad++ macOS port contributors.
// SPDX-License-Identifier: GPL-3.0-or-later
#pragma once

#include "NppPluginInterface.h"   // NppData, FuncItem, ShortcutKey, the typedefs, the scalars
#include "Notepad_plus_msgs.h"    // the NPPM_*/NPPN_* ids (the reference includes it here too)

// PluginInterface.h:65-72, verbatim in name and signature. `__declspec(dllexport)`
// is a no-op here (wincompat/windows.h), which is exactly the point: the six
// symbols are exported because they are `extern "C"` with default visibility, and
// the host resolves them by name with dlsym — in the reference's order, and all
// six are required (PluginsManager.cpp:141-172, NppPluginsManager.cpp's
// findSymbol chain).
extern "C" __declspec(dllexport) void setInfo(NppData);
extern "C" __declspec(dllexport) const wchar_t *getName();
extern "C" __declspec(dllexport) FuncItem *getFuncsArray(int *);
extern "C" __declspec(dllexport) void beNotified(SCNotification *);
extern "C" __declspec(dllexport) LRESULT messageProc(UINT Message, WPARAM wParam, LPARAM lParam);

// Always TRUE on a Unicode host — which the port is, unconditionally, so
// answering FALSE here only earns the reference's verbatim
// "This ANSI plugin is not compatible with your Unicode Notepad++." rejection.
extern "C" __declspec(dllexport) BOOL isUnicode();
