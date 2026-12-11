// NppSamplePlugin.mm — the example plugin's entry file (Phase 66).
//
// The counterpart of the template's src/NppPluginDemo.cpp: the file that owns
// the six exports the host resolves, and the load/unload hook the reference puts
// in DllMain. Everything else — the command table, the command bodies, the
// notification reaction, the settings file — is in PluginDefinition.{h,cpp}, so
// that the plugin's logic stays in one language and one platform, and this file
// holds only what has to know it is a macOS bundle.
//
// The three things a Windows entry file does, and what they become here:
//
//   DllMain(hModule, DLL_PROCESS_ATTACH, …) → __attribute__((constructor)), run
//       by dyld when the host's dlopen maps the bundle. DLL_PROCESS_DETACH is
//       the destructor, run when the host's dlclose unmaps it.
//   __declspec(dllexport) on each export, or a .def listing them
//                              → plain extern "C". A Mach-O dylib exports its
//       default-visibility C symbols by default, and the host resolves them with
//       dlsym by name (NppPluginsManager.cpp). A plugin that builds with
//       -fvisibility=hidden has to mark these six __attribute__((visibility("default"))).
//   ::MessageBox(NULL, text, caption, MB_OK) → NSAlert, below.
//
// The bundle layout the host scans for is <root>/<Name>.bundle with the Mach-O at
// Contents/MacOS/<Name> — which is exactly what Xcode's product type "bundle"
// produces, so the target in project.yml sets nothing but a name and a version
// (docs/PLUGIN_API.md §8.4).
//
// Copyright (C)2025 Notepad++ macOS port contributors.
// SPDX-License-Identifier: GPL-3.0-or-later
#import <AppKit/AppKit.h>

#include "PluginDefinition.h"

// ---------------------------------------------------------------------------
// The load and unload hooks (the template's DllMain)
// ---------------------------------------------------------------------------

// The host calls setInfo before it looks at the command table
// (PluginsManager.cpp:141-172), so this initializer's only job is what needs no
// host: nothing here today, and the settings load lives in setInfo below for
// exactly that reason.
__attribute__((constructor)) static void nppSamplePluginLoaded()
{
	pluginInit();
}

// dlclose — the reference's FreeLibrary. NPPN_SHUTDOWN has usually already run
// by now (the host sends it before it tears the plugins down), which is why the
// settings are saved on both paths.
__attribute__((destructor)) static void nppSamplePluginUnloading()
{
	pluginCleanUp();
}

// ---------------------------------------------------------------------------
// The one platform call
// ---------------------------------------------------------------------------

// MessageBox(NULL, text, caption, MB_OK). An NSAlert's bold line is the caption
// and its body the text, which is the same information in the order AppKit wants
// it; the single button is MB_OK's OK (Tier-1, docs/PLATFORM_MAPPING.md).
void showMessageDialog(const wchar_t *text, const wchar_t *caption)
{
	@autoreleasepool {
		NSAlert *alert = [[NSAlert alloc] init];
		alert.messageText = [NSString stringWithUTF8String:nppSampleToUtf8(caption).c_str()];
		alert.informativeText = [NSString stringWithUTF8String:nppSampleToUtf8(text).c_str()];
		[alert addButtonWithTitle:@"OK"];
		[alert runModal];
	}
}

// ---------------------------------------------------------------------------
// The six exports (PluginInterface.h:65-72). All six are required: the host
// resolves them in that order and refuses the package with a named reason when
// one is missing (PluginsManager.cpp:141-172, the texts in NppPluginsManager.cpp).
// ---------------------------------------------------------------------------
extern "C" {

// The host's first question, and the reason the reference's "This ANSI plugin is
// not compatible with your Unicode Notepad++." rejection exists
// (PluginsManager.cpp:142-143). The port is Unicode-only, so any plugin that
// compiles for it answers true.
BOOL isUnicode()
{
	return TRUE;
}

// The handles. Store them, then build the command table: the host calls setInfo
// before getFuncsArray, and the table's "checked at load" row reads the settings
// file, which needs the config-dir message — so both belong here, in this order.
void setInfo(NppData notepadPlusData)
{
	nppData = notepadPlusData;
	loadSettings();
	commandMenuInit();
}

// The name in the Plugins popup. The Debug Info list and NPPM_MSGTOPLUGIN use
// the module name instead, which is why STEP 1's name and the bundle's are free
// to differ.
const wchar_t *getName()
{
	return NPP_PLUGIN_NAME;
}

// The command table. The count is the row count, separators included
// (PluginDefinition.h, STEP 2).
FuncItem *getFuncsArray(int *nbFuncItem)
{
	*nbFuncItem = nbFunc;
	return funcItem;
}

// Every NPPN_* the host has, and every SCN_* the editor produces. The host
// copies the struct per plugin before calling (PluginsManager.cpp:702-705), so a
// plugin may keep the pointer for the duration of the call and no longer.
void beNotified(SCNotification *notifyCode)
{
	onNotification(notifyCode);
}

// The other way in: an NPPM_* the host relayed because it did not answer it
// itself, a WM_COMMAND for a dynamic id this plugin allocated, or the
// NPPM_MSGTOPLUGIN payload another plugin sent to this one's module name
// (NppBigSwitch.cpp:4599 + PluginsManager.cpp:735-789).
//
// The template answers TRUE unconditionally. The value is discarded on every one
// of those paths, so the honest answer here is the one DefWindowProc would give
// for a message nobody handles: 0.
LRESULT messageProc(UINT Message, WPARAM wParam, LPARAM lParam)
{
	if (Message == NPPM_MSGTOPLUGIN)
		return onMessageFromPlugin(reinterpret_cast<const CommunicationInfo *>(lParam));

	(void)wParam;
	(void)lParam;
	return 0;
}

} // extern "C"
