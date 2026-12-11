// PluginDefinition.h — STEP 1 and STEP 2 of the example plugin (Phase 66).
//
// This is the macOS port of the official plugin template, the project a Windows
// author copies to start a plugin: github.com/npp-plugins/plugintemplate
// (src/PluginDefinition.h + src/PluginDefinition.cpp + src/NppPluginDemo.cpp).
// Its readme.FIRST reduces a plugin to four steps in two files, and those four
// steps are the shape this folder keeps:
//
//   STEP 1. define your plugin name            — this file
//   STEP 2. define your plugin command number  — this file
//   STEP 3. customize your plugin commands     — PluginDefinition.cpp
//   STEP 4. define your associated functions   — PluginDefinition.cpp
//
// The template's two demo commands are kept as-is (they are the whole reason a
// reader opens the template: a new document with text in it, and a box). The
// three rows after them are the port's addition, one per part of the API the
// template cannot reach on Windows without a dialog of its own: the document
// (SCI_* through the view handles), the notifications (a checked row that keeps
// reacting), and the per-user plugin config dir. Between them the five commands
// touch every message the port serves, which is what makes this folder the
// harness's subject as well as the author's starting point (qa/phase66/).
//
// Windows → macOS mapping used below, each row in docs/PLATFORM_MAPPING.md:
//   PluginInterface.h / Notepad_plus_msgs.h / menuCmdID.h
//                                  → NppPluginInterface.h / NppNotepadPlusMsgs.h
//                                     / menuCmdID.h — same values, ported names
//   TCHAR / TEXT("x")              → wchar_t / L"x" (the port is Unicode-only,
//                                     like the reference since 8.0)
//   ::SendMessage(h, m, w, l)      → nppData._sendMessage(h, m, w, l)
//   DllMain(DLL_PROCESS_ATTACH)    → __attribute__((constructor)) — see the
//                                     entry file, NppSamplePlugin.mm
//   ::MessageBox(NULL, t, c, MB_OK)→ showMessageDialog() in the .mm (NSAlert)
//   .def with the six exports      → plain extern "C" symbols in a .bundle
//
// Copyright (C)2025 Notepad++ macOS port contributors.
// SPDX-License-Identifier: GPL-3.0-or-later
#pragma once

#include <cstddef>
#include <string>

// The three contracts a Windows plugin includes. None of them links anything: a
// plugin resolves the host at run time through the handles setInfo hands over,
// exactly as on Windows (docs/PLUGIN_API.md §7.3).
#include "NppPluginInterface.h"    // NppData, FuncItem, ShortcutKey, the six exports
#include "NppNotepadPlusMsgs.h"    // the NPPM_* messages, the NPPN_* notifications
#include "menuCmdID.h"             // the IDM_* commands NPPM_MENUCOMMAND accepts
#include "Scintilla.h"             // the SCI_* messages and SCN_* notifications

//-------------------------------------//
//-- STEP 1. DEFINE YOUR PLUGIN NAME --//
//-------------------------------------//
// getName() answers this and the host uses it as the Plugins-popup submenu title
// (PluginsManager.cpp:581), while the Debug Info dialog's plugin list and the
// plugin-to-plugin channel use the *module* name instead — the bundle's file
// name, NppSamplePlugin.bundle (PluginsManager.cpp:836-849, :757-789). Keeping
// the two different, like MIME Tools' module being mimeTools.dll, is on purpose.
const wchar_t NPP_PLUGIN_NAME[] = L"Notepad++ Sample Plugin";

// The version the Debug Info list shows comes from the bundle's
// CFBundleShortVersionString (the reference reads the DLL's file-version
// resource — Tier-3, docs/PLATFORM_MAPPING.md), so this constant is only what
// the plugin tells other plugins. It is kept equal to MARKETING_VERSION in
// project.yml, which is what stamps that key.
const wchar_t NPP_SAMPLE_VERSION[] = L"1.0.0";

// The plugin's own cross-plugin protocol (NPPM_MSGTOPLUGIN). The host never
// looks at these numbers: it finds the plugin by module name and hands the
// CommunicationInfo through untouched, so the ids, and what `info` points at,
// are a private agreement between two plugins — the reference's design, and the
// reason the template's "Plugin help" sends its URL to mimeTools.
enum SamplePluginMessage : long
{
	// info: wchar_t[64] — filled with NPP_SAMPLE_VERSION.
	kSampleMessageGetVersion = 1,
};

//-----------------------------------------------//
//-- STEP 2. DEFINE YOUR PLUGIN COMMAND NUMBER --//
//-----------------------------------------------//
// The number of *rows*, not of commands: a row whose _pFunc is NULL is a
// separator (PluginsManager.cpp:597-601), and it is counted here and rendered by
// the host like any other row. Below that is 5 commands + 1 separator.
const int nbFunc = 6;

// The command rows. The host writes _cmdID into each one when it builds the
// menu (ID_PLUGINS_CMD + the index into its flat command list,
// PluginsManager.cpp:592), and a command needs that id for NPPM_SETMENUITEMCHECK
// — so the rows are addressed by these names rather than by number.
enum SamplePluginRow
{
	kRowHello = 0,
	kRowHelloDialog = 1,
	kRowSeparator = 2,          // the NULL _pFunc row
	kRowDocumentInfo = 3,
	kRowCaretWatcher = 4,
	kRowWriteConfig = 5,
};

//
// The plugin data that Notepad++ needs
//
extern FuncItem funcItem[nbFunc];

//
// The data of Notepad++ that you can use in your plugin commands
//
extern NppData nppData;

//
// Called through the bundle's load/unload initializers (the template's DllMain)
// and by the host's own exports (NppSamplePlugin.mm).
//
void pluginInit();
void pluginCleanUp();

//
// STEP 3 — the command table, and the cleanup of what it owns (the ShortcutKey
// objects are the plugin's, and the host only points at them).
//
void commandMenuInit();
void commandMenuCleanUp();
bool setCommand(size_t index, const wchar_t *cmdName, PFUNCPLUGINCMD pFunc,
                ShortcutKey *sk, bool check0nInit);

//
// STEP 4 — the command bodies.
//
void hello();
void helloDialog();
void documentInfo();
void toggleCaretWatcher();
void writeConfigFile();

//
// The notification reaction, and the settings file. Both are driven by the
// exports in NppSamplePlugin.mm, and by the caret watcher's own state.
//
void onNotification(const SCNotification *notification);
LRESULT onMessageFromPlugin(const CommunicationInfo *info);
void loadSettings();
void saveSettings();

// wchar_t → UTF-8. The host's messages hand out wchar_t (paths, names) and the
// file APIs take bytes; the plugin does the conversion itself rather than borrow
// a helper from the host, because a plugin links nothing from it. Implemented
// here, used by the .mm for the same reason.
std::string nppSampleToUtf8(const std::wstring &text);

//
// The one platform call in the plugin, implemented in NppSamplePlugin.mm. A
// Windows plugin reaches for user32 here; a macOS bundle reaches for AppKit, and
// the honest way to keep the rest of the plugin portable is to put that one call
// in a .mm and keep the logic in .cpp.
//
void showMessageDialog(const wchar_t *text, const wchar_t *caption);
