// NppPluginMessages.h — the app-side plugin host (Phase 64).
//
// The reference has no such file: its two plugin channels are members of
// Notepad_plus, reached from inside the class —
//
//   * ::SendMessage(_nppHandle, NPPM_*, w, l) lands in Notepad_plus::runProc
//     (NppBigSwitch.cpp:532-4380), the same window proc that serves the menu;
//   * _pluginsManager.notify(&scnN) is called from the 37 sites of
//     Notepad_plus.cpp / Notepad_plus_Window.cpp / NppBigSwitch.cpp / NppIO.cpp.
//
// The port's Notepad_plus role is NppCommandDispatcher, and its menu commands
// already run through -command:. This header is the free-function doorway the
// rest of the app (and the plugin bundles) uses to reach that dispatcher's
// plugin halves: the NppData._sendMessage trampoline, the NPPN_* fan-out and
// the process' one NppPluginsManager. The message dispatch itself is the
// (Plugins) category of NppCommandDispatcher (docs/PLUGIN_API.md §7.3-7.5).
//
// Copyright (C)2025 Notepad++ macOS port contributors.
// SPDX-License-Identifier: GPL-3.0-or-later
#pragma once

#import <Cocoa/Cocoa.h>

#include "NppPluginInterface.h"   // NppData + the UINT/WPARAM/LPARAM/LRESULT spellings
#include "NppNotepadPlusMsgs.h"	// the NPPN_* codes every call below passes (and the
								// NPPM_* ids the host dispatches) — value-identical to
								// the reference's, docs/PLUGIN_API.md §7.2

@class NppCommandDispatcher;
class NppPluginsManager;

NS_ASSUME_NONNULL_BEGIN

// The process' plugin host, installed by -bootstrapPlugins (the reference's
// _pluginsManager.init(nppData) at Notepad_plus.cpp:536, plus the
// _pluginsManager.initMenu(_mainMenuHandle, ...) at :695 — the menu half needs
// the dispatcher, so both land together). Nil before the boot and after the
// quit tail: every entry point below answers the no-plugin way (0 / nothing).
FOUNDATION_EXPORT void NppPluginsSetHost(NppPluginsManager *_Nullable manager,
                                         NppCommandDispatcher *_Nullable host);

// NppData._nppHandle — the handle setInfo receives, and the value the NPPN_*
// notifications carry in nmhdr.hwndFrom (the reference's
// _pPublicInterface->getHSelf()). The port's is the dispatcher: it is the
// object that answers the messages the handle addresses, which is exactly what
// an HWND means on Windows. Opaque to the plugin (docs/PLUGIN_API.md §7.3).
FOUNDATION_EXPORT void *_Nullable NppPluginNppHandle(void);

// NppData._scintillaMainHandle / _scintillaSecondHandle (whichOne is MAIN_VIEW
// or SUB_VIEW). The two editor views; a plugin sends SCI_* to them.
FOUNDATION_EXPORT void *_Nullable NppPluginScintillaHandle(NSInteger whichOne);

// NppData._sendMessage — the reference's ::SendMessage(handle, msg, w, l).
// Routes by handle, as Windows' message routing does: the Npp handle goes to
// the NPPM_* dispatcher, a Scintilla handle to that view's execute: (the
// reference's ScintillaEditView::windowProc, which forwards SCI_* to
// _msgFunc). An unknown handle answers 0, like DefWindowProc.
FOUNDATION_EXPORT LRESULT NppPluginSendMessage(HWND handle, UINT message,
                                               WPARAM wParam, LPARAM lParam);

// The NPPN_* fan-out (the reference's `SCNotification scnN{}; ...;
// _pluginsManager.notify(&scnN)` pair, written out at every site). idFrom is
// the site's payload — a BufferID, a command id, a pointer, or 0, exactly as
// the reference spells it; hwndFrom is always the Npp handle, which is what
// every reference site passes (its getHSelf()/hwnd).
FOUNDATION_EXPORT void NppPluginsNotify(unsigned int code, uintptr_t idFrom);

// The same, for the sites whose hwndFrom is NOT the Npp handle. The reference
// uses several spellings and the port keeps each one verbatim: the Notepad_plus
// window (NPPN_DARKMODECHANGED, NppBigSwitch.cpp:399), the BUFFER itself
// (NPPN_READONLYCHANGED, Notepad_plus.cpp:6957, and NPPN_GLOBALMODIFIED,
// NppBigSwitch.cpp:4116), the TAB INDEX (NPPN_DOCORDERCHANGED,
// NppBigSwitch.cpp:783) and the ShortcutKey pointer (NPPN_SHORTCUTREMAPPED,
// NppBigSwitch.cpp:1051) — a plugin reading hwndFrom gets exactly what it
// gets on Windows, pointer or not.
FOUNDATION_EXPORT void NppPluginsNotifyFrom(unsigned int code, void *_Nullable hwndFrom,
                                            uintptr_t idFrom);

// NppBigSwitch.cpp:2468-2481 — the WM_NOTIFY tail: EVERY Scintilla notification
// the main window receives goes to the plugin broadcast, the whole SCNotification
// struct included (a plugin hooked on SCN_MODIFIED reads scn->position and
// scn->modificationType, so the struct travels, not a rebuilt header). The port's
// WM_NOTIFY equivalent is NppEditorView's notification bridge, which calls this
// before re-broadcasting at the app level — the reference's own order (the relay,
// then Notepad_plus::notify()). Pass a pointer to the real SCNotification; a null
// pointer and an unloaded host do nothing.
FOUNDATION_EXPORT void NppPluginsNotifyScintilla(const void *_Nullable scNotification);

// The synthetic SCN_PAINTED the reference sends twice by hand — the editor view's
// PageUp/PageDown (ScintillaEditView.cpp:692-704, hwndFrom the view) and the Go To
// dialog's jump (GoToLineDlg.cpp:122-126, hwndFrom the dialog). Both go to the main
// window as WM_NOTIFY with wParam LINKTRIGGERED, and the handler copies that into
// notification->wParam before relaying (NppBigSwitch.cpp:2476-2477), so the struct
// here is built the same way. idFrom stays 0: the reference's GetDlgCtrlID() has no
// port equivalent (the port's windows are not dialog children).
FOUNDATION_EXPORT void NppPluginsNotifyLinkTriggered(void *_Nullable hwndFrom);

// ---------------------------------------------------------------------------
// The app-shell half of the plugin show/hide family (Phase 86).
//
// NPPM_HIDETOOLBAR / HIDEMENU / HIDESTATUSBAR / HIDETABBAR and the four
// IS*HIDDEN queries (NppBigSwitch.cpp:3473-3556) address the four bars of the
// main window. Those bars are the app shell's subviews and their setters are
// the app delegate's (setToolbarShown:, setMenuBarShown:, setStatusBarShown:,
// setTabBarHidden:), so the dispatcher's cases reach them through these two
// functions rather than through a handler block installed at boot: the same
// shape nppDockRunPanelCommand (NppDockingManager.h) uses for the docking
// replay, one free function that resolves the delegate. A dispatcher with no
// delegate yet — the suite's headless host — reports "not hidden" and changes
// nothing.
// ---------------------------------------------------------------------------
typedef NS_ENUM(NSInteger, NppChromeElement) {
	NppChromeToolbar = 0,	// _rebarTop's REBAR_BAR_TOOLBAR row
	NppChromeMenu,			// GetMenu(hwnd) == NULL / the in-window strip
	NppChromeStatusBar,		// NppGUI::_statusBarShow
	NppChromeTabBar,		// NppGUI::_tabStatus & TAB_HIDE
};

// The element's current hidden-ness — the reference's own probe for each of the
// four IS*HIDDEN queries, which is the live widget for the toolbar and the menu
// (getIDVisible / GetMenu) and the persisted flag for the status bar and the tab
// bar (_statusBarShow, TAB_HIDE). Not the flag for all four: the reference is
// not uniform here, and the port follows it element by element.
FOUNDATION_EXPORT BOOL nppChromeIsHidden(NppChromeElement element);

// Applies the reference's write for `element` and returns its hidden-ness
// BEFORE the write, which is what the four HIDEMENU/HIDETOOLBAR/HIDESTATUSBAR/
// HIDETABBAR cases hand back (two of them invert it — see the dispatcher).
// No-op returning the current state when the requested state already holds,
// which is the reference's own early bail in three of the four handlers.
FOUNDATION_EXPORT BOOL nppChromeSetHidden(NppChromeElement element, BOOL hidden);

NS_ASSUME_NONNULL_END
