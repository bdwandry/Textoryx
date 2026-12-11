// NppPluginMessages.mm — the app-side plugin host (Phase 64).
//
// See NppPluginMessages.h for what this file is. The state is two pointers:
// the process' one NppPluginsManager (owned by AppDelegate's boot, which also
// owns the teardown order) and the dispatcher that answers the messages. Both
// are set once, at the end of -bootstrapPlugins.
//
// Copyright (C)2025 Notepad++ macOS port contributors.
// SPDX-License-Identifier: GPL-3.0-or-later
#import "NppPluginMessages.h"

#import "NppCommandDispatcher.h"	// the (Plugins) category + -command:
#import "NppEditorView.h"		// -execute: (the SCI_* half of the trampoline)
#import "NppViewManager.h"		// the two editor views behind the handles

#include "NppPluginsManager.h"	// notify() — the NPPN_* fan-out

namespace
{
	// The host pair. Not __weak: the manager is a std::unique_ptr member, so
	// there is no object to hold a weak reference to, and the app's lifetime
	// rule is the boot/quit pair in AppDelegate (the reference's
	// _pluginsManager member has the same lifetime as Notepad_plus itself).
	NppPluginsManager *gPluginsManager = nil;
	NppCommandDispatcher *gPluginsHost = nil;
}

void NppPluginsSetHost(NppPluginsManager *manager, NppCommandDispatcher *host)
{
	gPluginsManager = manager;
	gPluginsHost = host;
}

void *NppPluginNppHandle(void)
{
	return (__bridge void *)gPluginsHost;
}

void *NppPluginScintillaHandle(NSInteger whichOne)
{
	NppEditorView *view = whichOne == SUB_VIEW
		? gPluginsHost.viewManager.subEditor
		: gPluginsHost.viewManager.mainEditor;
	return (__bridge void *)view;
}

LRESULT NppPluginSendMessage(HWND handle, UINT message, WPARAM wParam, LPARAM lParam)
{
	if (handle == nullptr)
		return 0;

	@autoreleasepool {
		// The three handles the host hands out, matched by identity — never by
		// bridging whatever arrived. A plugin may pass a number that is not an
		// object at all (its own counter, a stale handle, a value it read out of
		// its own state), and `(__bridge id)` on that retains garbage and faults.
		// Windows cannot fault here: SendMessage() asks the kernel whether the
		// HWND is a live window, and anything else goes to DefWindowProc. The
		// pointer comparison is the port's equivalent of that lookup, and it also
		// settles the two Scintilla views without touching the object graph
		// (docs/PLUGIN_API.md §7.3).
		NppEditorView *mainView = gPluginsHost.viewManager.mainEditor;
		NppEditorView *subView = gPluginsHost.viewManager.subEditor;

		// A Scintilla handle — the reference's ScintillaEditView::windowProc
		// forwards every SCI_* it is not itself interested in to the engine, so
		// the whole Scintilla surface is live through the handle (this is how a
		// plugin reads the document: SendMessage(_scintillaMainHandle,
		// SCI_GETTEXTLEN, ...)). The port's -execute: is that same call.
		if (handle == (__bridge void *)mainView)
			return (LRESULT)[mainView execute:message withW:(uptr_t)wParam withL:(sptr_t)lParam];
		if (handle == (__bridge void *)subView)
			return (LRESULT)[subView execute:message withW:(uptr_t)wParam withL:(sptr_t)lParam];

		// The Notepad_plus handle — the NPPM_* dispatcher.
		if (handle == (__bridge void *)gPluginsHost)
			return [gPluginsHost pluginMessage:message handle:handle
										wParam:wParam lParam:lParam];
	}
	// DefWindowProc's answer for a window the host does not know.
	return 0;
}

void NppPluginsNotify(unsigned int code, uintptr_t idFrom)
{
	NppPluginsNotifyFrom(code, NppPluginNppHandle(), idFrom);
}

void NppPluginsNotifyFrom(unsigned int code, void *hwndFrom, uintptr_t idFrom)
{
	if (gPluginsManager == nil)
		return;

	// The reference's three-line prologue, verbatim (Notepad_plus.cpp:787-790
	// and the other 36 sites): a value-initialized SCNotification, the two
	// header fields, then the broadcast. Everything else in the struct stays 0.
	SCNotification scnN{};
	scnN.nmhdr.code = code;
	scnN.nmhdr.hwndFrom = hwndFrom;
	scnN.nmhdr.idFrom = idFrom;
	gPluginsManager->notify(&scnN);
}

void NppPluginsNotifyScintilla(const void *scNotification)
{
	if (gPluginsManager == nil || scNotification == nullptr)
		return;

	// NppBigSwitch.cpp:2479 — the WM_NOTIFY tail passes the caller's struct
	// straight to the broadcast; NppPluginsManager::notify copies it per plugin
	// (PluginsManager.cpp:702-705, "to avoid the plugin change the data").
	gPluginsManager->notify(static_cast<const SCNotification *>(scNotification));
}

void NppPluginsNotifyLinkTriggered(void *hwndFrom)
{
	if (gPluginsManager == nil)
		return;

	// The struct the two synthetic senders build (ScintillaEditView.cpp:696-700 /
	// GoToLineDlg.cpp:122-125) plus the receiver's stamp (NppBigSwitch.cpp:2476-
	// 2477), merged: the stamp is unconditional on the path that reaches here.
	SCNotification notification{};
	notification.nmhdr.code = SCN_PAINTED;
	notification.nmhdr.hwndFrom = hwndFrom;
	notification.nmhdr.idFrom = 0;
	notification.wParam = LINKTRIGGERED;
	gPluginsManager->notify(&notification);
}
