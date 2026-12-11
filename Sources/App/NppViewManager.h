// NppViewManager.h — the dual edit views: macOS port of the Notepad_plus
// view machinery (PowerEditor/src/Notepad_plus.cpp — viewVisible/
// otherView/currentView/switchEditViewTo/showView/hideView/canHideView/
// isEmpty/loadBufferIntoView/removeBufferFromView/activateBuffer/
// doClose/docGotoAnotherEditView/notifyBufferActivated +
// NppIO.cpp::doClose + NppNotification.cpp SCN_ZOOM sync).
//
// Windows lays the two (ScintillaEditView + DocTabView) pairs out with the
// Win32 splitter classes (_docSplitter, _subSplitter) and swaps the
// _pEditView/_pNonEditView + _pDocTab/_pNonDocTab pointers on every view
// switch. macOS layout equivalent: one vertical NSSplitView (stacked
// panes == Windows' top/bottom document split) holding two pane views;
// the pointer swap and the _mainWindowStatus bitfield are ported verbatim.
// The DocTabView *membership* is the NppCore NppDocTabModel (Phase 15 puts
// the visible tab bar on top of it, rendering like Windows' tab control).
//
// Copyright (C)2025 Notepad++ macOS port contributors.
// SPDX-License-Identifier: GPL-3.0-or-later (derivative of Notepad++, GPL-3.0).
#pragma once

#import <Cocoa/Cocoa.h>

#include "NppConstants.h"   // MAIN_VIEW/SUB_VIEW, WindowStatus, FileTransferMode
#include "NppDocTabModel.h" // per-view tab membership (NppCore)

#import "NppEditorView.h"
#import "NppTabBarView.h"

class LastRecentFileList;	// NppCore/include/lastRecentFileList.h

NS_ASSUME_NONNULL_BEGIN

@class NppViewManager;

// Notepad_plus side effects that live in the app shell (window title etc.).
// Windows: notifyBufferActivated/switchEditViewTo refresh setTitle() +
// dynamicCheckMenuAndTB() (Notepad_plus.cpp:7025+); the status bar (16) and
// menu/toolbar enablement (11/14) join their phases.
@protocol NppViewManagerDelegate <NSObject>
- (void)viewManagerDidUpdateActiveBuffer:(NppViewManager *)manager;
@end

@interface NppViewManager : NSObject

- (instancetype)initWithMainEditor:(NppEditorView *)mainEditor
                         subEditor:(NppEditorView *)subEditor
                         splitView:(NSSplitView *)splitView NS_DESIGNATED_INITIALIZER;
- (instancetype)init NS_UNAVAILABLE;

@property (nonatomic, weak) id<NppViewManagerDelegate> delegate;

// Phase 21 — the recent-file list (NppIO.cpp:946-954: doClose adds the file
// once it is gone from every view). Borrowed pointer; the dispatcher owns
// the instance (wired from NppCommandDispatcher::initRecentFileList).
@property (nonatomic, assign) LastRecentFileList *recentFileList;

// Phase 22 — doClose's monitoring-stop hook (NppIO.cpp:910-916: closing a
// monitored buffer turns monitoring off first). The dispatcher installs it
// (it owns the NppFileMonitor table); called with the buffer while it is
// still open, before the tab/view work starts.
@property (nonatomic, copy, nullable) void (^willCloseBufferHook)(Buffer *buf);

// Phase 40 — Notepad_plus::notifyBufferActivated's setLanguage refresh
// (Notepad_plus.cpp:7032/7037: _autoCompleteMain / _autoCompleteSub follow
// the buffer the view activates). The dispatcher owns the AutoCompletion
// pair (its AutoCompletion category), so the view manager calls through
// this hook — installed by the dispatcher at init.
@property (nonatomic, copy, nullable) void (^autoCompletionLangHook)(LangType langType, int view);

// Phase 41 — Notepad_plus::notifyBufferActivated's Function List refresh
// (Notepad_plus.cpp:7077-7081: the open, visible panel reloads with the buffer
// the view activates). The dispatcher owns the panel, so the view manager
// calls through this hook — installed by the dispatcher at init.
@property (nonatomic, copy, nullable) void (^funcListReloadHook)(void);

// Phase 46 — the Document List panel's item hooks (VerticalFileSwitcher's
// _pDocumentListPanel calls inside Notepad_plus::loadBufferIntoView (:4953),
// doClose (NppIO.cpp:929-947) and notifyBufferActivated (:7067), plus
// docGotoAnotherEditView's setItemColor (:5258)). The dispatcher owns the
// panel, so the view manager calls through these hooks — installed by the
// dispatcher at init, exactly like funcListReloadHook above.
@property (nonatomic, copy, nullable) void (^docListCloseItemHook)(BufferID buf, int view);
@property (nonatomic, copy, nullable) void (^docListActivateItemHook)(BufferID buf, int view);
@property (nonatomic, copy, nullable) void (^docListSetColorHook)(Buffer *buf);

// Phase 50 — the Document Map panel's two view-manager hops:
// notifyBufferActivated's reload + re-lex of the open, visible map
// (Notepad_plus.cpp:7072-7076) and doSwitchView's initWrapMap for the new
// active view (Notepad_plus.cpp:5062-5065). The dispatcher owns the panel, so
// the view manager calls through these — like every hook above.
@property (nonatomic, copy, nullable) void (^docMapReloadHook)(void);
@property (nonatomic, copy, nullable) void (^docMapViewSwitchedHook)(void);

// Phase 50 — the third one: SCN_PAINTED's tail (NppNotification.cpp:619-623)
// re-fits and re-marks the open, visible map after every editor paint. Driven
// from the view manager's SCN_PAINTED branch, which is where the reference's
// notify() case lives.
@property (nonatomic, copy, nullable) void (^docMapPaintedHook)(void);

// The two views — Windows Notepad_plus::_mainEditView/_subEditView
// (Notepad_plus.h:324-325, both constructed MAIN_EDIT_ZONE).
@property (nonatomic, strong, readonly) NppEditorView *mainEditor;
@property (nonatomic, strong, readonly) NppEditorView *subEditor;

// ---- View resolution (Notepad_plus.h:459-501) ------------------------------
// _activeView + the swapped _pEditView/_pNonEditView + _pDocTab/_pNonDocTab.
- (int)currentView;
- (int)otherView;
- (int)otherFromView:(int)whichOne;
- (NppEditorView *)editView;     // _pEditView — the active view
- (NppEditorView *)nonEditView;  // _pNonEditView
- (NppDocTabModel *)docTab;      // _pDocTab — active view's membership
- (NppDocTabModel *)nonDocTab;   // _pNonDocTab
- (NppEditorView *)editViewForView:(int)whichOne;
- (NppDocTabModel *)docTabForView:(int)whichOne;
- (NppEditorView *)getInactiveScintView;         // Notepad_plus.h:495

// ---- Tab bars (Phase 15) ----------------------------------------------------
// Windows _mainDocTab/_subDocTab are the DocTabView *controls*; here the
// membership lives in NppDocTabModel (docTabForView:) and these owner-drawn
// NSViews render it, one per pane (Windows: one tab control per view, above
// its Scintilla child). The pointers are stable across view switches (they
// belong to the pane, not the active-view swap).
- (NppTabBarView *)tabBarForView:(int)whichOne;

// WM_SIZE → DocTabView::reSizeTo (NppBigSwitch.cpp:814+, DocTabView.cpp:263-281)
// — re-places the tab bar row and the editor inside each pane, applying the
// _svp._borderWidth inset the reference gives the edit view. Preferences ▸
// Margins/Border/Edge's Border Width slider posts it (preferenceDlg.cpp:3157-
// 3163 → WM_SIZE); the panes' own autoresizing covers window resizes.
- (void)relayoutPanes;

// _mainWindowStatus bitwise mask (Notepad_plus.h:459).
- (BOOL)bothActive;                                  // :473
- (BOOL)viewVisible:(int)whichOne;                   // :4846

// ---- Switching / focus -------------------------------------------------------
// Notepad_plus.cpp:5039 — the pointer switcheroo; returns the old view.
- (int)switchEditViewTo:(int)gid;
// NppCommands.cpp:3568 IDM_VIEW_SWITCHTO_OTHER_VIEW (F8, Parameters.cpp:360).
- (void)focusOnAnotherView;
// Windows: notifications arriving from a view make it the active view
// (NppNotification.cpp:155-157 etc.). Driven by NppEditorView's
// +nppEditorFocusNotification (the Cocoa focus mechanism).
- (void)editorDidGainFocus:(NppEditorView *)view;

// ---- Show / hide (Notepad_plus.cpp:4813-4921) --------------------------------
- (void)showView:(int)whichOne;
- (void)hideView:(int)whichOne;
- (void)hideCurrentView;
- (BOOL)canHideView:(int)whichOne;
- (BOOL)isEmpty;

// ---- Buffer <-> view (Notepad_plus.cpp:4923-5038, 5264) ----------------------
- (void)loadBufferIntoView:(BufferID)id whichOne:(int)whichOne;
- (void)loadBufferIntoView:(BufferID)id whichOne:(int)whichOne dontClose:(BOOL)dontClose;
- (BOOL)removeBufferFromView:(BufferID)id whichOne:(int)whichOne;
- (BOOL)activateBuffer:(BufferID)id whichOne:(int)whichOne;
- (BOOL)activateBuffer:(BufferID)id whichOne:(int)whichOne force:(BOOL)force;
// Notepad_plus::performPostReload (Notepad_plus.cpp:5315) — cdGo2end: after a
// need-reload activation, drop the position restore and jump to the document
// end. Called from activateBuffer's reload branch and the status handler.
- (void)performPostReload:(int)whichOne;
// NppIO.cpp:852 (dual-view core; recent-files/plugins/quitOnEmpty join later).
- (void)doClose:(BufferID)id whichOne:(int)whichOne;
// NppIO.h:100 — doClose(id, whichOne, doDeleteBackup = false): the third
// parameter is the snapshot-mode flag the close family passes through
// (fileClose's isSnapshotMode && !isCloned, fileCloseAll's doDeleteBackup,
// the Close Multiple Tabs family's isSnapshotMode); the 2-arg form keeps the
// reference's default and calls it with NO.
- (void)doClose:(BufferID)id whichOne:(int)whichOne doDeleteBackup:(BOOL)doDeleteBackup;
// Notepad_plus.cpp:5180 — IDM_VIEW_GOTO_ANOTHER_VIEW / IDM_VIEW_CLONE_TO_ANOTHER_VIEW.
- (void)docGotoAnotherEditView:(FileTransferMode)mode;
// Notepad_plus.cpp:5995 — find the buffer in the active view then the other
// view, switch there and activate it (used by IDM_FILE_NEW etc.).
- (BOOL)switchToFile:(BufferID)id;
// Notepad_plus.cpp:7025 (recentTag + maintainStateForNpc + title hook).
- (void)notifyBufferActivated:(BufferID)bufid view:(int)view;

// ---- Zoom sync (NppNotification.cpp:512 SCN_ZOOM + Notepad_plus.cpp:5940) ----
- (void)syncZoom;

// ---- Sync scroll (Notepad_plus.h:408 _syncInfo + NppCommands.cpp:2797 +
// NppNotification.cpp:602 SCN_PAINTED -> Notepad_plus.cpp:6496 doSynScroll) --
// The IDM_VIEW_SYNSCROLLV/H command bodies toggle the flags; the offsets are
// captured from the two views at enable time (like Windows). checkSyncState
// (Notepad_plus.cpp:2850) — the "both views visible" gate + reset — runs in
// the dispatcher's validateMenuItem: (the WM_INITMENUPOPUP equivalent).
- (void)toggleSynScrollV;
- (void)toggleSynScrollH;
- (BOOL)isSynScrollV;
- (BOOL)isSynScrollH;
// Notepad_plus.cpp:2850 checkSyncState — the reset half (the enablement/
// check halves are validateMenuItem:, the WM_INITMENUPOPUP equivalent).
// Called from the same sites as Windows: removeBufferFromView and
// docGotoAnotherEditView.
- (void)checkSyncState;

// ---- Document activation (Window menu / IDC_NEXT_DOC) ----------------------
// Notepad_plus.cpp:4426 activateDoc — activate the document at tab `pos` of
// the active view (the Window-menu MRU items); touching the recent tag when
// it is already active, like Windows.
- (void)activateDoc:(size_t)pos;
// Notepad_plus.cpp:4399 activateNextDoc — next/previous tab with the
// other-view wrap-around (IDC_NEXT_DOC / IDC_PREV_DOC). `direction` is the
// Windows bool: dirUp (true) walks to the previous tab, dirDown to the next.
- (void)activateNextDoc:(BOOL)direction;

// ---- Clickable links (Phase 58, Notepad_plus.cpp:3678-3782) ----------------
// The URL_INDIC hot-spot engine behind Preferences ▸ Cloud & Link's
// "Clickable Link Settings". addHotSpot repaints the indicator over the
// view's visible range (nil view = the active one, the reference's
// addHotSpot() default argument); removeAllHotSpot clears it for every
// buffer that allows clickable links (the reference's two DocTabView walk).
- (void)addHotSpot:(nullable NppEditorView *)view;
- (void)removeAllHotSpot;

// Notepad_plus.h:399 _linkTriggered — "the text below the caret changed, the
// link under it needs re-scanning"; set by the SCN_MODIFIED / buffer-switch /
// file-open / Ctrl+Tab sites, consumed (and cleared) by the SCN_PAINTED
// handler (NppNotification.cpp:606-617).
@property (nonatomic, assign) BOOL linkTriggered;

// Notepad_plus.h _isAttemptingCloseOnQuit — addHotSpot's first guard
// (Notepad_plus.cpp:3698, "don't recalculate URLs when shutting down"); the
// quit tail raises it around fileCloseAll (NppBigSwitch.cpp:2973-2975).
@property (nonatomic, assign) BOOL attemptingCloseOnQuit;

@end

NS_ASSUME_NONNULL_END
