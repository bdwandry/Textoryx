// NppViewManager.mm — see NppViewManager.h. Bodies marked "Windows:" are
// ported from PowerEditor/src/Notepad_plus.cpp / NppIO.cpp /
// NppNotification.cpp (GPL-3.0, copyright their authors); control flow and
// constants kept identical, Win32 layout calls mapped to AppKit.
//
// Copyright (C)2025 Notepad++ macOS port contributors.
// SPDX-License-Identifier: GPL-3.0-or-later
#import "NppViewManager.h"

#include <memory>
#include <utility>
#include <vector>

#include "NppAppDefaults.h" // nppLocalizedStr (removeBufferFromView's untitled check)
#include "NppFileStatus.h"      // nppDoesFileExist (doClose recent-file capture, Phase 21)
#import "NppPluginMessages.h"  // Phase 64 — the NPPN_FILE* notifications (NppIO.cpp)
#include "lastRecentFileList.h" // Phase 21 — doClose adds closed files
#include "NppUrlScanner.h"      // nppIsUrl (the Phase-58 hot-spot engine)
#include "Parameters.h"         // NppParameters::getNppGUI()._styleURL (Phase 58)
#include "NppCommon.h"          // string2wstring/wstring2string (hot-spot codepage hop)

@interface NppViewManager ()
@property (nonatomic, strong) NSSplitView *splitView;
@property (nonatomic, strong) NSView *mainPane; // Windows: _mainDocTab+_mainEditView inside _docSplitter
@property (nonatomic, strong) NSView *subPane;  // Windows: _subDocTab+_subEditView inside _docSplitter
// Notepad_plus::doSynScroll (Notepad_plus.cpp:6496) — driven by SCN_PAINTED.
- (void)_doSynScrollFrom:(NppEditorView *)whichView;
// The active-view half of NPPM_INTERNAL_ISFOCUSEDTAB (NppBigSwitch.cpp:3561):
// the active tab's 4pt top bar paints focused/unfocused per _activeView.
- (void)_updateTabBarFocus;
@end

@implementation NppViewManager
{
	// Notepad_plus.h:324-325 members + the swapped pointer pairs (:455-458).
	__strong NppEditorView *_mainEditor;
	__strong NppEditorView *_subEditor;
	std::unique_ptr<NppDocTabModel> _mainDocTab; // _mainDocTab (membership only until the Phase-15 tab bar)
	std::unique_ptr<NppDocTabModel> _subDocTab;  // _subDocTab
	__strong NppEditorView *_pEditView;          // active view pointer
	__strong NppEditorView *_pNonEditView;       // other view pointer
	NppDocTabModel *_pDocTab;                    // active tab membership
	NppDocTabModel *_pNonDocTab;                 // other tab membership
	__strong NppTabBarView *_mainTabBar;         // _mainDocTab control (Phase 15)
	__strong NppTabBarView *_subTabBar;          // _subDocTab control (Phase 15)
	int _activeView;                             // Notepad_plus.cpp:300 MAIN_VIEW
	UCHAR _mainWindowStatus;                     // Notepad_plus.cpp:300 WindowMainActive
	bool _isSyncingZoom;                         // Notepad_plus.h _isSyncingZoom (SCN_ZOOM recursion guard)

	// Notepad_plus.h:408 _syncInfo (the sync-scroll state + captured offsets).
	struct SyncInfo {
		bool _isSynScrollV = false;
		bool _isSynScrollH = false;
		intptr_t _line = 0;
		intptr_t _column = 0;
		bool doSync() const { return (_isSynScrollV || _isSynScrollH); }
	} _syncInfo;
}

- (instancetype)initWithMainEditor:(NppEditorView *)mainEditor
                         subEditor:(NppEditorView *)subEditor
                         splitView:(NSSplitView *)splitView
{
	self = [super init];
	if (self)
	{
		_mainEditor = mainEditor;
		_subEditor = subEditor;
		_mainDocTab = std::make_unique<NppDocTabModel>();
		_subDocTab = std::make_unique<NppDocTabModel>();

		_activeView = MAIN_VIEW;                 // Notepad_plus.cpp:300
		_mainWindowStatus = WindowMainActive;    // Notepad_plus.cpp:300

		// Notepad_plus.h:399 — the link flag starts armed: the first paint of
		// every buffer scans its visible range (NppNotification.cpp:606-617).
		_linkTriggered = true;
		_attemptingCloseOnQuit = false;          // Notepad_plus.h member

		_pEditView = _mainEditor;   // Notepad_plus.cpp:300 _activeView = MAIN_VIEW
		_pNonEditView = _subEditor;
		_pDocTab = _mainDocTab.get();
		_pNonDocTab = _subDocTab.get();

		_splitView = splitView;

		// Windows: _docSplitter stacks (docTab + editView) per view vertically
		// (Notepad_plus::initScintilla) — the Phase-15 owner-drawn tab bar
		// sits above the editor inside the same pane. Frames are laid out
		// once here; the autoresizing masks keep the bar pinned to the pane
		// top (flexible bottom margin) and the editor filling the rest.
		_mainPane = [[NSView alloc] initWithFrame:[mainEditor frame]];
		_subPane = [[NSView alloc] initWithFrame:[subEditor frame]];
		[mainEditor removeFromSuperview];
		[subEditor removeFromSuperview];
		_mainTabBar = [[NppTabBarView alloc] initWithModel:_mainDocTab.get() viewIndex:MAIN_VIEW];
		_subTabBar = [[NppTabBarView alloc] initWithModel:_subDocTab.get() viewIndex:SUB_VIEW];
		for (NSArray *pair in @[ @[_mainPane, mainEditor, _mainTabBar],
		                          @[_subPane, subEditor, _subTabBar] ])
		{
			NSView *pane = pair[0];
			NppEditorView *editor = pair[1];
			NppTabBarView *bar = pair[2];
			pane.autoresizingMask = NSViewWidthSizable | NSViewHeightSizable;
			[pane addSubview:editor];
			[pane addSubview:bar];
		}
		[self relayoutPanes];

		_splitView.vertical = NO; // divider horizontal → panes stacked top/bottom
		// Startup: only the main view is in the splitter (Windows:
		// _mainWindowStatus = WindowMainActive, _subEditView created but
		// display(false)). A one-subview NSSplitView draws no divider and
		// fills the frame — exactly the Windows single-view layout. The sub
		// pane is detached (kept in the ivar) until showView re-attaches it,
		// the AppKit equivalent of Windows attaching/detaching the sub
		// splitter window; through the view seam the detached editor reports
		// isVisible() == false (no window), like IsWindowVisible on the
		// hidden Windows child window. (Do NOT keep a hidden pane inside the
		// split view: NSSplitView leaves the divider drawn and re-shows a
		// collapsed pane on setPosition:.)
		[_splitView addSubview:_mainPane];

		// Windows focus model: the view owning the focus is _pEditView —
		// Notepad_plus::notify() switchEditViewTo()s on notifications from
		// the other view (NppNotification.cpp:155-157 etc.). Cocoa: the
		// inner SCIContentView posts +nppEditorFocusNotification when it
		// becomes first responder.
		[NSNotificationCenter.defaultCenter addObserver:self
		                                       selector:@selector(_focusGained:)
		                                           name:[NppEditorView nppEditorFocusNotification]
		                                         object:nil];

		// SCN_ZOOM sync (NppNotification.cpp:512).
		[NSNotificationCenter.defaultCenter addObserver:self
		                                       selector:@selector(_editorNotification:)
		                                           name:[NppEditorView nppEditorNotification]
		                                         object:nil];

		// Phase 53 — the reference re-sizes the tab control on every tab-set
		// change (doOpen/doClose → resizeWindow → TabBar::reSizeTo): with
		// TAB_MULTILINE/TAB_VERTICAL the wrap depends on the tab count, so a
		// new/closed tab can grow or shrink the bar's cross size. The bar's
		// own reloadFromModel rebuilds the line model; this re-applies the
		// frames derived from it.
		[NSNotificationCenter.defaultCenter addObserver:self
		                                       selector:@selector(_docTabModelChanged:)
		                                           name:NppDocTabModelDidChangeNotification
		                                         object:nil];


		// Startup _activeView = MAIN_VIEW (Notepad_plus.cpp:300) — the main
		// bar paints the focused top-bar colour until a view switch.
		[self _updateTabBarFocus];
	}
	return self;
}

- (void)dealloc
{
	[NSNotificationCenter.defaultCenter removeObserver:self];
}

- (void)_focusGained:(NSNotification *)note
{
	[self editorDidGainFocus:(NppEditorView *)note.object];
}

- (void)_docTabModelChanged:(NSNotification *)note
{
	// Only the two bars' models matter; the cross-size guard keeps the
	// re-layout to the reference's actual effect (the bar's rect changes
	// when the wrap changes) — plain activations and dirty-icon updates
	// never re-stack the panes.
	(void)note;
	const BOOL tabsHidden = (nppAppDefaults()._tabStatus & TAB_HIDE) != 0;
	auto stale = ^(NppTabBarView *bar) {
		if (tabsHidden)
			return NO;
		const CGFloat cross = [bar totalCrossSize];
		return [bar isVerticalMode] ? fabs(NSWidth(bar.frame) - cross) > 0.5
		                            : fabs(NSHeight(bar.frame) - cross) > 0.5;
	};
	if (stale(_mainTabBar) || stale(_subTabBar))
		[self relayoutPanes];
}

- (void)_editorNotification:(NSNotification *)note
{
	// Windows: Notepad_plus::notify() dispatch (NppNotification.cpp).
	const int code = [note.userInfo[@"code"] intValue];
	NppEditorView *notifyView = (NppEditorView *)note.object;

	if (code == SCN_ZOOM)
	{
		// NppNotification.cpp:512 — setWhitespaceSize tracks the zoom level.
		[notifyView setWhitespaceSize];

		// smartHighlighter (Phase 26) + find-dlg match refresh (Phase 25)
		// join their phases.
		if (!_isSyncingZoom)
		{
			_isSyncingZoom = true;
			const ScintillaViewParams& svp = nppSharedSvp();
			if (svp._zoomSync && [self viewVisible:MAIN_VIEW] && [self viewVisible:SUB_VIEW])
			{
				NppEditorView *unfocusView = notifyView == _mainEditor ? _subEditor : _mainEditor;
				intptr_t zoom = [notifyView execute:SCI_GETZOOM];
				[unfocusView execute:SCI_SETZOOM withW:(uptr_t)zoom];
			}
			_isSyncingZoom = false;
		}
	}

	if (code == SCN_PAINTED)
	{
		// NppNotification.cpp:602 — every paint drives the sync-scroll walk
		// when either sync flag is on (Notepad_plus::doSynScroll).
		if (_syncInfo.doSync())
			[self _doSynScrollFrom:notifyView];

		// NppNotification.cpp:606-617 — a pending text change (or an explicit
		// LINKTRIGGERED paint, wParam == LINKTRIGGERED forwarded through the
		// bridge's userInfo flag) re-scans the active view's visible range
		// for clickable links, then disarms. The reference's
		// `&& !nppParam._isFindReplacing` bracket is left out with the flag's
		// other port sites (NppFindDialog.mm:1848 — no ported consumer).
		if (_linkTriggered || [note.userInfo[@"linkTriggered"] boolValue])
		{
			const int urlAction = static_cast<int>(NppParameters::getInstance().getNppGUI()._styleURL);
			Buffer *currentBuf = [_pEditView getCurrentBuffer];
			if (urlAction != urlDisable && currentBuf->allowClickableLink())
			{
				[self addHotSpot:nil];
			}
			_linkTriggered = false;
		}

		// NppNotification.cpp:619-623 — the tail of the same SCN_PAINTED case:
		// an open, visible map re-fits its width to the current wrap ratio and
		// re-marks the editor's window. The case opens with
		// `if (!notifyView) return FALSE;` (:579), so only the two real edit
		// views get there — the map's own paints never reach this (its view
		// swallows notifications), and neither do the scratch view's.
		if (notifyView == _mainEditor || notifyView == _subEditor)
		{
			if (_docMapPaintedHook)
				_docMapPaintedHook();
		}
	}
}

// ---------------------------------------------------------------------------
// View resolution
// ---------------------------------------------------------------------------

// Notepad_plus.h:477 currentView / :481 otherView / :485 otherFromView.
- (int)currentView      { return _activeView; }
- (int)otherView        { return (_activeView == MAIN_VIEW ? SUB_VIEW : MAIN_VIEW); }
- (int)otherFromView:(int)whichOne { return (whichOne == MAIN_VIEW ? SUB_VIEW : MAIN_VIEW); }

- (NppEditorView *)editView    { return _pEditView; }
- (NppEditorView *)nonEditView { return _pNonEditView; }
- (NppDocTabModel *)docTab     { return _pDocTab; }
- (NppDocTabModel *)nonDocTab  { return _pNonDocTab; }

- (NppEditorView *)editViewForView:(int)whichOne
{
	return whichOne == MAIN_VIEW ? _mainEditor : _subEditor;
}

- (NppDocTabModel *)docTabForView:(int)whichOne
{
	return whichOne == MAIN_VIEW ? _mainDocTab.get() : _subDocTab.get();
}

- (NppTabBarView *)tabBarForView:(int)whichOne
{
	return whichOne == MAIN_VIEW ? _mainTabBar : _subTabBar;
}

// NppBigSwitch.cpp:814+ (WM_SIZE) → DocTabView::reSizeTo (DocTabView.cpp:
// 263-281) — the document pane's layout, incl. the border-width inset
// (_svp._borderWidth, the Preferences ▸ Margins/Border/Edge "Border Width"
// slider). The reference hands the tab bar the pane rect (it keeps the top
// row and deducts it), then insets what is left: left += bw, right -= 2*bw,
// top += bw, bottom -= 2*bw. Both the row deduction and the inset are skipped
// while the tab bar is hidden (TAB_HIDE), which is why the reference's hidden-
// tab layout has no border at all — the quirk is kept.
- (void)relayoutPanes
{
	const int borderWidth = nppSharedSvp()._borderWidth;
	const BOOL tabsHidden = (nppAppDefaults()._tabStatus & TAB_HIDE) != 0;

	for (NSArray *pair in @[ @[_mainPane, _mainEditor, _mainTabBar],
	                          @[_subPane, _subEditor, _subTabBar] ])
	{
		NSView *pane = pair[0];
		NppEditorView *editor = pair[1];
		NppTabBarView *bar = pair[2];

		// Phase 53 — the bar's cross size is the live multi-row/height value
		// (TabBar::reSizeTo:206-245 tabsHight: rows * rowThickness + the
		// TCS_BUTTONS marge; columns likewise when TAB_VERTICAL). Vertical
		// takes the strip off the pane's LEFT edge; the port follows the
		// running reference's pixels and does NOT mirror the deduction on
		// the right (the source's rc2Adjust.right -= tabsHight, TabBar.cpp:240,
		// does not reach the screen there — see docs/PLATFORM_MAPPING.md).
		//
		// The wrap (and therefore the cross size) depends on the main-axis
		// length, which only the frame assignment below establishes — the
		// reference sees the final rect in the same WM_SIZE pass. Lay the bar
		// out, re-measure, and re-assign once when the wrap changed (the
		// fixed point is reached in two passes: the second assignment gives
		// the bar the same main-axis length it measured).
		const BOOL vertical = !tabsHidden && [bar isVerticalMode];
		CGFloat cross = tabsHidden ? 0 : [bar totalCrossSize];

		auto layBar = ^(CGFloat c) {
			if (vertical)
			{
				bar.frame = NSMakeRect(0, 0, c, pane.bounds.size.height);
				bar.autoresizingMask = NSViewHeightSizable | NSViewMaxXMargin; // pinned to the pane left
			}
			else
			{
				bar.frame = NSMakeRect(0, pane.bounds.size.height - c,
				                       pane.bounds.size.width, c);
				bar.autoresizingMask = NSViewWidthSizable | NSViewMinYMargin; // pinned to the pane top
			}
		};
		layBar(cross);
		if (!tabsHidden)
		{
			const CGFloat cross2 = [bar totalCrossSize];
			if (fabs(cross2 - cross) > 0.5)
			{
				cross = cross2;
				layBar(cross);
			}
		}

		// The pane is unflipped, so the Win32 top/bottom insets read as: the
		// region's top edge (Cocoa y = pane height - row) moves down by bw and
		// its bottom edge (y = 0) moves up by 2*bw.
		const CGFloat inset = tabsHidden ? 0 : borderWidth;
		const CGFloat x = vertical ? cross + inset : inset;
		const CGFloat w = pane.bounds.size.width - (vertical ? cross : 0) - inset * 3;
		const CGFloat h = pane.bounds.size.height - (vertical ? 0 : cross) - inset * 3;
		editor.frame = NSMakeRect(x, inset * 2, w, h);
		editor.autoresizingMask = NSViewWidthSizable | NSViewHeightSizable;
	}
}

// NPPM_INTERNAL_ISFOCUSEDTAB (NppBigSwitch.cpp:3561) compares the drawing
// tab control's HWND against the current view's — so only the active view's
// bar paints the focused top-bar colour. Driven on every view switch.
- (void)_updateTabBarFocus
{
	_mainTabBar.focusedBar = (_activeView == MAIN_VIEW);
	_subTabBar.focusedBar = (_activeView == SUB_VIEW);
}

// Notepad_plus.h:473 bothActive.
- (BOOL)bothActive
{
	return (_mainWindowStatus & WindowBothActive) == WindowBothActive;
}

// Notepad_plus.cpp:4846 viewVisible — verbatim.
- (BOOL)viewVisible:(int)whichOne
{
	int viewToCheck = (whichOne == SUB_VIEW ? WindowSubActive : WindowMainActive);
	return (_mainWindowStatus & viewToCheck) != 0;
}

// ---------------------------------------------------------------------------
// Switching / focus
// ---------------------------------------------------------------------------

// Notepad_plus::switchEditViewTo (Notepad_plus.cpp:5039) — verbatim.
- (int)switchEditViewTo:(int)gid
{
	if ([self currentView] == gid)
	{
		//make sure focus is ok, then leave
		[_pEditView grabFocus];	//set the focus
		[self _updateTabBarFocus];
		return gid;
	}

	if (![self viewVisible:gid])
		return [self currentView];	//cannot activate invisible view

	int oldView = [self currentView];
	int newView = [self otherView];

	_activeView = newView;
	//Good old switcheroo
	std::swap(_pDocTab, _pNonDocTab);
	std::swap(_pEditView, _pNonEditView);

	// _pEditView->beSwitched() — ScintillaEditView.h:372 rebinds the user
	// define dialog (Phase 39) to the new active view; no consumer yet.
	[_pEditView grabFocus];	//set the focus

	// _pDocMap->initWrapMap() — Notepad_plus.cpp:5062-5065: the active view is a
	// different window with a different width now, so the map's wrap bookkeeping
	// is stale. Only initWrapMap runs here (the reference does not wrapMap).
	if (_docMapViewSwitchedHook)
		_docMapViewSwitchedHook();

	// Notepad_plus.cpp:5067-5072 — snapshot mode's "Before switching off, synchronize
	// backup file". Phase 24 left this as a comment on the note that the feature is
	// "factory default off", and that note is wrong: NppGUI::_isSnapshotMode is factory
	// ON (Parameters.h:871, NppAppDefaults.h:233), and the owner's own config.xml asks for
	// a 3000 ms snapshotBackupTiming. Phase 94 restores it.
	//
	// The position is the reference's, after the swap above, so this reads the view being
	// switched TO. That looks like the wrong buffer and is the reference's own split of the
	// work: the outgoing one is synced by activateBuffer (Notepad_plus.cpp:5265-5272), which
	// every caller of this method runs next. Both were missing; only one of them loses your
	// text, and qa/phase94 measures which.
	if (nppAppDefaults().isSnapshotMode())
	{
		// Before switching off, synchronize backup file
		MainFileManager.backupCurrentBuffer();
	}

	[self _updateTabBarFocus];
	[self notifyBufferActivated:[_pEditView getCurrentBufferID] view:[self currentView]];
	return oldView;
}

// NppCommands.cpp:3568 IDM_VIEW_SWITCHTO_OTHER_VIEW — verbatim (GetFocus()
// == the window's first responder; the Scintilla edit target is the inner
// SCIContentView, so compare against _pEditView's).
- (void)focusOnAnotherView
{
	int view_to_focus;
	if ([[NSApp keyWindow] firstResponder] == [_pEditView editorContentView])
	{
		view_to_focus = [self otherView];
		if (![self viewVisible:view_to_focus]) view_to_focus = _activeView;
	}
	else
	{
		view_to_focus = [self currentView];
	}
	[self switchEditViewTo:view_to_focus];
}

// Windows: focus on the other view == switchEditViewTo (the notification
// dispatch does it for the interaction that produced the focus, e.g. the
// SCN_MARGINCLICK handler NppNotification.cpp:155).
- (void)editorDidGainFocus:(NppEditorView *)view
{
	if (view == _mainEditor)
		[self switchEditViewTo:MAIN_VIEW];
	else if (view == _subEditor)
		[self switchEditViewTo:SUB_VIEW];
}

// ---------------------------------------------------------------------------
// Show / hide
// ---------------------------------------------------------------------------

// Notepad_plus::showView (Notepad_plus.cpp:4813) — Win32 attaches the sub
// splitter window to the parent; AppKit re-adds the pane to the split view
// (a detached pane == the hidden Windows child window). The tail mirrors
// Windows' "Send sizing info to make windows fit": the divider is centered
// (Windows' first show splits the frame evenly; position is user-draggable
// afterwards).
- (void)showView:(int)whichOne
{
	if ([self viewVisible:whichOne])	//no use making visible view visible
		return;

	// Windows swaps _pMainWindow between _mainSplitter/_subSplitter for the
	// docked user dialog (WindowUserActive — Phase 45); the plain dual-view
	// path just shows the sub splitter.
	if (whichOne == MAIN_VIEW)
	{
		if (_mainPane.superview != _splitView)
			[_splitView addSubview:_mainPane positioned:NSWindowBelow relativeTo:nil]; //index 0 == top pane
	}
	else if (whichOne == SUB_VIEW)
	{
		if (_subPane.superview != _splitView)
			[_splitView addSubview:_subPane];	//sub is the bottom pane
	}

	_mainWindowStatus |= static_cast<UCHAR>((whichOne == MAIN_VIEW) ? WindowMainActive : WindowSubActive);

	[self.splitView layoutSubtreeIfNeeded];
	[self.splitView setPosition:self.splitView.bounds.size.height / 2.0 ofDividerAtIndex:0];
}

// Notepad_plus::hideCurrentView / hideView (Notepad_plus.cpp:4851-4898).
- (void)hideCurrentView
{
	[self hideView:[self currentView]];
}

- (void)hideView:(int)whichOne
{
	if (![self bothActive])	//cannot close if not both views visible
		return;

	// Windows detaches the (sub)splitter window from the parent — AppKit:
	// the pane leaves the split view (its editor becomes window-less, so the
	// seam reports invisible, like IsWindowVisible on the hidden child).
	if (whichOne == MAIN_VIEW)
	{
		[_mainPane removeFromSuperview];
	}
	else if (whichOne == SUB_VIEW)
	{
		[_subPane removeFromSuperview];
	}

	// (resize the main window — NSSplitView refits the remaining pane, no
	// divider drawn: the Windows single-view layout again)

	auto viewToDisable = static_cast<UCHAR>(whichOne == SUB_VIEW ? WindowSubActive : WindowMainActive);
	_mainWindowStatus &= static_cast<UCHAR>(~viewToDisable);
	[self switchEditViewTo:[self otherFromView:whichOne]];
}

// Notepad_plus::canHideView (Notepad_plus.cpp:4900) — verbatim.
- (BOOL)canHideView:(int)whichOne
{
	if (![self viewVisible:whichOne])
		return NO;	//cannot hide hidden view
	if (![self bothActive])
		return NO;	//cannot hide only window
	NppDocTabModel *tabToCheck = [self docTabForView:whichOne];
	Buffer * buf = MainFileManager.getBufferByID(tabToCheck->getBufferByIndex(0));
	bool canHide = ((tabToCheck->nbItem() == 1) && !buf->isDirty() && buf->isUntitled());
	return canHide ? YES : NO;
}

// Notepad_plus::isEmpty (Notepad_plus.cpp:4909) — verbatim.
- (BOOL)isEmpty
{
	if ([self bothActive]) return NO;

	NppDocTabModel *tabToCheck = (_mainWindowStatus & WindowMainActive) ? _mainDocTab.get() : _subDocTab.get();

	Buffer * buf = MainFileManager.getBufferByID(tabToCheck->getBufferByIndex(0));
	bool isEmpty = ((tabToCheck->nbItem() == 1) && !buf->isDirty() && buf->isUntitled());
	return isEmpty ? YES : NO;
}

// ---------------------------------------------------------------------------
// Buffer <-> view
// ---------------------------------------------------------------------------

// Notepad_plus::loadBufferIntoView (Notepad_plus.cpp:4923) — verbatim.
- (void)loadBufferIntoView:(BufferID)id whichOne:(int)whichOne
{
	[self loadBufferIntoView:id whichOne:whichOne dontClose:NO];
}

- (void)loadBufferIntoView:(BufferID)id whichOne:(int)whichOne dontClose:(BOOL)dontClose
{
	NppDocTabModel *tabToOpen = [self docTabForView:whichOne];
	NppEditorView *viewToOpen = [self editViewForView:whichOne];

	//check if buffer exists
	int index = tabToOpen->getIndexByBuffer(id);
	if (index != -1)	//already open, done
		return;

	BufferID idToClose = BUFFER_INVALID;
	//Check if the tab has a single clean buffer. Close it if so
	if (!dontClose && tabToOpen->nbItem() == 1)
	{
		idToClose = tabToOpen->getBufferByIndex(0);
		Buffer * buf = MainFileManager.getBufferByID(idToClose);
		if (buf->isDirty() || !buf->isUntitled())
		{
			idToClose = BUFFER_INVALID;
		}
	}

	MainFileManager.addBufferReference(id, [viewToOpen nppEngine]);

	//close clean doc. Use special logic to prevent flicker of tab showing then hiding
	if (idToClose != BUFFER_INVALID)
	{
		tabToOpen->setBuffer(0, id);	//index 0 since only one open
		[self activateBuffer:id whichOne:whichOne];	//activate. DocTab already activated but not a problem
		MainFileManager.closeBuffer(idToClose, [viewToOpen nppEngine]);	//delete the buffer
		// Notepad_plus.cpp:4952-4954 — the closed clean untitled leaves the
		// Document List too (Phase 46).
		if (_docListCloseItemHook)
			_docListCloseItemHook(idToClose, whichOne);
	}
	else
	{
		tabToOpen->addBuffer(id);
	}
}

// Notepad_plus::removeBufferFromView (Notepad_plus.cpp:4962) — verbatim
// except the _styleMRU task-list branch (plugin WM_GETTASKLISTINFO +
// Preferences._styleMRU default false — Phases 43/47).
- (BOOL)removeBufferFromView:(BufferID)id whichOne:(int)whichOne
{
	NppDocTabModel *tabToClose = [self docTabForView:whichOne];
	NppEditorView *viewToClose = [self editViewForView:whichOne];

	//check if buffer exists
	int index = tabToClose->getIndexByBuffer(id);
	if (index == -1)        //doesn't exist, done
		return NO;

	Buffer * buf = MainFileManager.getBufferByID(id);

	//Cannot close doc if last and clean and not renamed
	if (tabToClose->nbItem() == 1)
	{
		std::wstring newTitle = nppLocalizedStr(L"tab-untitled-string", UNTITLED_STR);
		std::wstring bufFileName = buf->getFullPathName();
		if (!buf->isDirty() && buf->isUntitled() && bufFileName.starts_with(newTitle.c_str()))
		{
			return NO;
		}
	}

	int active = tabToClose->getCurrentTabIndex();
	if (active == index) //need an alternative (close real doc, put empty one back)
	{
		if (tabToClose->nbItem() == 1)  //need alternative doc, add new one. Use special logic to prevent flicker of adding new tab then closing other
		{
			BufferID newID = MainFileManager.newEmptyDocument();
			MainFileManager.addBufferReference(newID, [viewToClose nppEngine]);
			tabToClose->setBuffer(0, newID);        //can safely use id 0, last (only) tab open
			[self activateBuffer:newID whichOne:whichOne];        //activate. DocTab already activated but not a problem
		}
		else
		{
			int toActivate = 0;
			//activate next doc, otherwise prev if not possible
			if (size_t(active) == tabToClose->nbItem() - 1) //prev
			{
				toActivate = active - 1;
			}
			else
			{
				toActivate = active;    //activate the 'active' index. Since we remove the tab first, the indices shift (on the right side)
			}

			// (_styleMRU task-list activation — Phase 43/47, factory default off.)

			tabToClose->deletItemAt((size_t)index); //delete first
			// _isFolding guard — the WM_NOTIFY folding dispatch, Phase 30+.
			[self activateBuffer:tabToClose->getBufferByIndex(toActivate) whichOne:whichOne];     //then activate. The prevent jumpy tab behaviour
		}
	}
	else
	{
		tabToClose->deletItemAt((size_t)index);
	}

	// NppIO.cpp:932 — the sync-scroll state is re-evaluated after every view
	// content change (the plugin "file closed" notify is Phase 47).
	[self checkSyncState];

	MainFileManager.closeBuffer(id, [viewToClose nppEngine]);
	return YES;
}

// Notepad_plus::activateBuffer (Notepad_plus.cpp:5264) — verbatim except the
// snapshot-mode backup (Phase 24, factory default off) and the reload path
// (FileManager::reloadBuffer is Phase 20; getNeedReload() stays false until
// the file-status watch wires it).
- (BOOL)activateBuffer:(BufferID)id whichOne:(int)whichOne
{
	return [self activateBuffer:id whichOne:whichOne force:NO];
}

- (BOOL)activateBuffer:(BufferID)id whichOne:(int)whichOne force:(BOOL)force
{
	// Notepad_plus.cpp:5265-5272 — verbatim, and the call the owner's report of
	// 2026-12-13 21:34 was really about: "restore whatever text I had in there. Even if I
	// didn't actually save them to a specific file." That pre-caching is snapshot mode's
	// backup file, and backupCurrentBuffer() writes only the CURRENT buffer — so this is
	// the only thing that ever saves the text of a tab you switch away from. The 7 s timer
	// (NppBigSwitch.cpp:1010) and the exit path (:2960) both see only the tab you are
	// standing on. Measured without it, on four tabs holding a distinct text each: the
	// session wrote four <File> entries but ONE backup file (the other three entries got an
	// empty backupFilePath — getCurrentOpenedFiles still counts a document that has
	// content, Notepad_plus.cpp:6615-6616), and the relaunch restored ONE tab. Three tabs
	// of text were gone. qa/phase94's `spread` mode is that road.
	bool isSnapshotMode = nppAppDefaults().isSnapshotMode();
	if (isSnapshotMode)
	{
		// Before switching off, synchronize backup file
		MainFileManager.backupCurrentBuffer();
	}

	Buffer * pBuf = MainFileManager.getBufferByID(id);
	bool reload = pBuf->getNeedReload();
	if (reload)
	{
		// MainFileManager.reloadBuffer(id) — Phase 20 (file-change reload).
		pBuf->setNeedReload(false);
	}

	if (whichOne == MAIN_VIEW)
	{
		if (_mainDocTab->activateBuffer(id))	//only activate if possible
			[_mainEditor activateBuffer:id force:force];
		else
			return NO;
	}
	else
	{
		if (_subDocTab->activateBuffer(id))
			[_subEditor activateBuffer:id force:force];
		else
			return NO;
	}

	if (reload)
	{
		// Notepad_plus.cpp:5305-5307 — performPostReload (cdGo2end, Phase 22).
		[self performPostReload:whichOne];
	}

	[self notifyBufferActivated:id view:whichOne];

	return YES;
}

// Notepad_plus::performPostReload (Notepad_plus.cpp:5315) — "scroll to the
// end after reload" (Preferences > MISC "Scroll to current line after
// reload" — _fileAutoDetection & cdGo2end).
- (void)performPostReload:(int)whichOne
{
	if (!(nppAppDefaults()._fileAutoDetection & cdGo2end))
		return;

	NppEditorView *ev = whichOne == MAIN_VIEW ? _mainEditor : _subEditor;
	[ev setPositionRestoreNeeded:NO];
	[ev execute:SCI_DOCUMENTEND];
}

// Notepad_plus::notifyBufferActivated (Notepad_plus.cpp:7025) — the part
// that exists today: recent tag, NPC state, and the app-shell refresh
// (Windows setTitle()/dynamicCheckMenuAndTB()/updateStatusBar() — status bar
// Phase 16, menu/toolbar Phase 11/14).
- (void)notifyBufferActivated:(BufferID)bufid view:(int)view
{
	Buffer * buf = MainFileManager.getBufferByID(bufid);
	buf->increaseRecentTag();

	// Notepad_plus.cpp:7083-7091 — activation-time File Status Auto-Detection
	// (Phase 22): unless a reload is already pending, and the preference is on
	// for the current file, refresh the file state now (this is what pops the
	// "modified by another program" flow when you click a stale tab).
	if (!buf->getNeedReload() && (nppAppDefaults()._fileAutoDetection & cdEnabled4CurrentFile))
		buf->checkFileState();

	// Notepad_plus.cpp:7093 — the activated buffer's visible range needs a
	// fresh link scan (Phase 58, consumed by the SCN_PAINTED seam).
	_linkTriggered = true;

	if (view == MAIN_VIEW)
	{
		// Notepad_plus.cpp:7030-7032 — _autoCompleteMain.setLanguage (the
		// dispatcher's AutoCompletion hook, Phase 40).
		if (_autoCompletionLangHook)
			_autoCompletionLangHook(buf->getLangType(), MAIN_VIEW);
		[_mainEditor maintainStateForNpc];
	}
	else if (view == SUB_VIEW)
	{
		// Notepad_plus.cpp:7035-7037 — _autoCompleteSub.setLanguage.
		if (_autoCompletionLangHook)
			_autoCompletionLangHook(buf->getLangType(), SUB_VIEW);
		[_subEditor maintainStateForNpc];
	}

	if (view != [self currentView])
		return;	//don't care if another view did something

	// Notepad_plus.cpp:7056-7062 — NPPN_BUFFERACTIVATED, the activated buffer as
	// the payload, sent before the Document List and Function List are told
	// about the activation (the reference's order, kept).
	NppPluginsNotify(NPPN_BUFFERACTIVATED, reinterpret_cast<uintptr_t>(bufid));

	// Notepad_plus.cpp:7067-7070 — the Document List follows the activated
	// buffer (activateItem, before the Function List reload below).
	// Notepad_plus.cpp:7069 passes currentView(), not the view parameter —
	// a buffer activated in the other (visible) view while this one stays
	// current still moves the Document List selection to currentView().
	if (_docListActivateItemHook)
		_docListActivateItemHook(bufid, [self currentView]);

	// Notepad_plus.cpp:7077-7081 — the open, visible Function List panel follows
	// the activated buffer (the dispatcher's panel hook, Phase 41).
	if (_funcListReloadHook)
		_funcListReloadHook();

	// Notepad_plus.cpp:7072-7076 — the open, visible Document Map goes back to
	// the activated buffer and re-lexes for it (the dispatcher's panel hook,
	// Phase 50). The reference's guard is the same three-part one the Function
	// List uses, and it is answered inside the hook.
	if (_docMapReloadHook)
		_docMapReloadHook();

	[_delegate viewManagerDidUpdateActiveBuffer:self];
}

// Notepad_plus::doClose (NppIO.cpp:852) — dual-view core. Deferred parts are
// each flagged below; none is reachable in the current app.
- (void)doClose:(BufferID)id whichOne:(int)whichOne
{
	[self doClose:id whichOne:whichOne doDeleteBackup:NO];	// NppIO.h default parameter
}

- (void)doClose:(BufferID)id whichOne:(int)whichOne doDeleteBackup:(BOOL)doDeleteBackup
{
	NppDocTabModel *tabToClose = [self docTabForView:whichOne];
	int i = tabToClose->getIndexByBuffer(id);
	if (i == -1)
		return;

	size_t numInitialOpenBuffers =
		((_mainWindowStatus & WindowMainActive) == WindowMainActive ? _mainDocTab->nbItem() : 0) +
		((_mainWindowStatus & WindowSubActive) == WindowSubActive ? _subDocTab->nbItem() : 0);

	// NppIO.cpp:863-865 — snapshot mode: the caller decided (doDeleteBackup)
	// whether the buffer's backup file dies with it (deleted via
	// FileManager::deleteBufferBackup; the cloned-buffer exception lives in
	// the callers, exactly like the reference).
	if (doDeleteBackup)
		MainFileManager.deleteBufferBackup(id);

	// NppIO.cpp:867-873 — "Notify plugins that current file is about to be
	// closed", the buffer id as the payload. It runs before the monitoring is
	// turned off and before any close work, so a plugin still sees the live
	// buffer (and the live monitor) here.
	NppPluginsNotify(NPPN_FILEBEFORECLOSE, reinterpret_cast<uintptr_t>(id));

	// NppIO.cpp:910-916 — "turn off monitoring" before the close work starts
	// (Phase 22): the dispatcher owns the monitor table (willCloseBufferHook).
	if (_willCloseBufferHook)
	{
		Buffer *bufMon = MainFileManager.getBufferByID(id);
		if (bufMon->isMonitoringOn())
			_willCloseBufferHook(bufMon);
	}

	// NppIO.cpp:879-905 — "Add to recent file history only if file is
	// removed from all the views ... Don't add to recent list unless file is
	// removed from all the views": the path is captured up front (the buffer
	// dies below), only for named files that still exist on disk (the
	// Wow64-redirect retry is Tier-4, NppIO.cpp:886-894/901-906).
	std::wstring fileFullPath;
	{
		Buffer *buf = MainFileManager.getBufferByID(id);
		if (!buf->isUntitled() && nppDoesFileExist(buf->getFullPathName()))
			fileFullPath = buf->getFullPathName();
	}

	size_t nbDocs = whichOne == MAIN_VIEW ? _mainDocTab->nbItem() : _subDocTab->nbItem();

	//Do all the works
	bool isBufRemoved = [self removeBufferFromView:id whichOne:whichOne];
	// NppIO.cpp:920 — the buffer the hidden view ends up showing (index 0 of a
	// view that just lost its only document, i.e. BUFFER_INVALID in practice
	// unless a clone stayed behind).
	BufferID hiddenBufferID = BUFFER_INVALID;
	if (nbDocs == 1 && [self canHideView:whichOne])
	{	//close the view if both visible
		[self hideView:whichOne];
		// NppIO.cpp:931-937 — the hidden view's remaining buffer, and the
		// Document List entry that goes with it when the close itself removed
		// nothing (Phase 46).
		hiddenBufferID = [self docTabForView:whichOne]->getBufferByIndex(0);
		if (!isBufRemoved && hiddenBufferID != BUFFER_INVALID && _docListCloseItemHook)
			_docListCloseItemHook(hiddenBufferID, whichOne);
	}

	// NppIO.cpp:929-954 — NPPN_FILECLOSED notify + File Switcher Panel
	// closeItem (Phase 46: the closed buffer, plus the hidden view's buffer
	// when one is left) + the recent-file add: only when the buffer is gone
	// from every view and the (existing) file is not referenced by any buffer
	// anymore. The notify is inside the same `isBufRemoved` gate the reference
	// uses — a buffer a clone view still holds did not close, so plugins are
	// not told — and it runs before the Document List is told, its order kept.
	if (isBufRemoved)
	{
		NppPluginsNotify(NPPN_FILECLOSED, reinterpret_cast<uintptr_t>(id));

		if (_docListCloseItemHook)
		{
			_docListCloseItemHook(id, whichOne);
			if (hiddenBufferID != BUFFER_INVALID)
				_docListCloseItemHook(hiddenBufferID, whichOne);
		}
	}

	if (isBufRemoved && _recentFileList)
	{
		BufferID buffID = MainFileManager.getBufferFromName(fileFullPath.c_str());
		if (buffID == BUFFER_INVALID && !fileFullPath.empty())
			_recentFileList->add(fileFullPath.c_str());
	}

	// TAB_QUITONEMPTY handling (config.xml, Phase 21; factory default off):
	// numInitialOpenBuffers/isEmpty() are kept above for that port.
	(void)numInitialOpenBuffers;
}

// Notepad_plus::docGotoAnotherEditView (Notepad_plus.cpp:5180) — verbatim
// except the plugin/document-list/monitoring side effects (their phases).
- (void)docGotoAnotherEditView:(FileTransferMode)mode
{
	// Test if it's only doc to transfer on the hidden view
	// If so then do nothing
	if (mode == TransferMove)
	{
		if (_pDocTab->nbItem() == 1)
		{
			NppEditorView* pOtherView = [self getInactiveScintView];
			if (![pOtherView nppEngine]->isVisible()) return;
		}
	}

	//First put the doc in the other view if not present (if it is, activate it).
	//Then if needed close in the original tab
	BufferID current = [_pEditView getCurrentBufferID];
	Buffer* buf = MainFileManager.getBufferByID(current);

	int viewToGo = [self otherView];
	int indexFound = _pNonDocTab->getIndexByBuffer(current);
	if (indexFound != -1)	//activate it
	{
		[self activateBuffer:current whichOne:[self otherView]];
	}
	else	//open the document, also copying the position
	{
		// If both the views are visible then first save the position of non-edit view
		// So that moving document between views does not lose caret position
		if ([_pEditView nppEngine]->isVisible() && [_pNonEditView nppEngine]->isVisible())
		{
			[_pNonEditView saveCurrentPos];
		}

		[self loadBufferIntoView:current whichOne:viewToGo];

		[_pEditView saveCurrentPos];	//allow copying of position
		buf->setPosition(buf->getPosition([_pEditView nppEngine]), [_pNonEditView nppEngine]);
		[_pNonEditView restoreCurrentPosPreStep];	//set position
		[self activateBuffer:current whichOne:viewToGo];
	}

	//Open the view if it was hidden
	int viewToOpen = (viewToGo == SUB_VIEW ? WindowSubActive : WindowMainActive);
	if (!(_mainWindowStatus & viewToOpen))
	{
		[self showView:viewToGo];
	}

	bool monitoringWasOn = false;

	//Close the document if we transfered the document instead of cloning it
	if (mode == TransferMove)
	{
		monitoringWasOn = buf->isMonitoringOn();	//Phase 45: always false today

		//just close the activate document, since thats the one we moved (no search)
		[self doClose:[_pEditView getCurrentBufferID] whichOne:[self currentView]];
	} // else it was cone, so leave it

	//Activate the other view since thats where the document went
	[self switchEditViewTo:viewToGo];

	if (buf->isPinned())
	{
		buf->setPinned(false);
		_pDocTab->tabToStart();
		buf->setPinned(true);
	}

	// monitoringStartOrStop (IDM_VIEW_MONITORING) — Phase 45.
	// Notepad_plus.cpp:5257-5261 — the transferred document keeps its tab
	// colour in the Document List (Phase 46).
	if (_docListSetColorHook)
		_docListSetColorHook(buf);
}

// Notepad_plus.h:495 getInactiveScintView — the non-active editor view.
- (NppEditorView *)getInactiveScintView
{
	return (_activeView == MAIN_VIEW ? _subEditor : _mainEditor);
}

// Notepad_plus::switchToFile (Notepad_plus.cpp:5995) — verbatim. Find the
// buffer in the active view's tab, else the other view's, switch there and
// activate it. Used by IDM_FILE_NEW (fileNew) and friends.
- (BOOL)switchToFile:(BufferID)id
{
	int i = 0;
	int iView = [self currentView];
	if (id == BUFFER_INVALID)
		return NO;

	if ((i = _pDocTab->getIndexByBuffer(id)) != -1)
	{
		iView = [self currentView];
	}
	else if ((i = _pNonDocTab->getIndexByBuffer(id)) != -1)
	{
		iView = [self otherView];
	}

	if (i != -1)
	{
		[self switchEditViewTo:iView];
		[self activateBuffer:id whichOne:[self currentView]];
		return YES;
	}
	return NO;
}

// ---------------------------------------------------------------------------
// Zoom sync
// ---------------------------------------------------------------------------

// Notepad_plus::syncZoom (Notepad_plus.cpp:5940) — verbatim.
- (void)syncZoom
{
	const ScintillaViewParams& svp = nppSharedSvp();
	if (!svp._zoomSync) return;
	if (![self viewVisible:MAIN_VIEW] || ![self viewVisible:SUB_VIEW]) return;

	_isSyncingZoom = true;
	intptr_t zoom = [_pEditView execute:SCI_GETZOOM];
	NppEditorView* otherView = (_pEditView == _mainEditor) ? _subEditor : _mainEditor;
	[otherView execute:SCI_SETZOOM withW:(uptr_t)zoom];
	_isSyncingZoom = false;
}

// ---------------------------------------------------------------------------
// Sync scroll (Phase 13, View menu)
// ---------------------------------------------------------------------------

// Notepad_plus::doSynScroll (Notepad_plus.cpp:6496) — verbatim. `whichView`
// is the view that just painted (its SCN_PAINTED drives the walk); the
// scroll delta is applied to the other view.
- (void)_doSynScrollFrom:(NppEditorView *)whichView
{
	intptr_t column = 0;
	intptr_t line = 0;
	NppEditorView *pView = nil;

	// var for Line
	intptr_t mainCurrentLine, subCurrentLine;
	// var for Column
	intptr_t mxoffset, sxoffset;
	intptr_t pixel;
	intptr_t mainColumn, subColumn;

	if (whichView == _mainEditor)
	{
		if (_syncInfo._isSynScrollV)
		{
			mainCurrentLine = [_mainEditor execute:SCI_GETFIRSTVISIBLELINE];
			subCurrentLine = [_subEditor execute:SCI_GETFIRSTVISIBLELINE];
			line = mainCurrentLine - _syncInfo._line - subCurrentLine;
		}
		if (_syncInfo._isSynScrollH)
		{
			mxoffset = [_mainEditor execute:SCI_GETXOFFSET];
			pixel = [_mainEditor execute:SCI_TEXTWIDTH withW:STYLE_DEFAULT withL:(sptr_t)(uintptr_t)"P"];
			mainColumn = mxoffset / pixel;

			sxoffset = [_subEditor execute:SCI_GETXOFFSET];
			pixel = [_subEditor execute:SCI_TEXTWIDTH withW:STYLE_DEFAULT withL:(sptr_t)(uintptr_t)"P"];
			subColumn = sxoffset / pixel;
			column = mainColumn - _syncInfo._column - subColumn;
		}
		pView = _subEditor;
	}
	else if (whichView == _subEditor)
	{
		if (_syncInfo._isSynScrollV)
		{
			mainCurrentLine = [_mainEditor execute:SCI_GETFIRSTVISIBLELINE];
			subCurrentLine = [_subEditor execute:SCI_GETFIRSTVISIBLELINE];
			line = subCurrentLine + _syncInfo._line - mainCurrentLine;
		}
		if (_syncInfo._isSynScrollH)
		{
			mxoffset = [_mainEditor execute:SCI_GETXOFFSET];
			pixel = [_mainEditor execute:SCI_TEXTWIDTH withW:STYLE_DEFAULT withL:(sptr_t)(uintptr_t)"P"];
			mainColumn = mxoffset / pixel;

			sxoffset = [_subEditor execute:SCI_GETXOFFSET];
			pixel = [_subEditor execute:SCI_TEXTWIDTH withW:STYLE_DEFAULT withL:(sptr_t)(uintptr_t)"P"];
			subColumn = sxoffset / pixel;
			column = subColumn + _syncInfo._column - mainColumn;
		}
		pView = _mainEditor;
	}
	else
		return;

	[pView scrollColumn:column line:line];
}

// NppCommands.cpp:2797 IDM_VIEW_SYNSCROLLV — verbatim (checkMenuItem/
// _toolBar.setCheck are the validateMenuItem: state pair on macOS).
- (void)toggleSynScrollV
{
	bool isSynScrollV = !_syncInfo._isSynScrollV;
	_syncInfo._isSynScrollV = isSynScrollV;
	if (_syncInfo._isSynScrollV)
	{
		intptr_t mainCurrentLine = [_mainEditor execute:SCI_GETFIRSTVISIBLELINE];
		intptr_t subCurrentLine = [_subEditor execute:SCI_GETFIRSTVISIBLELINE];
		_syncInfo._line = mainCurrentLine - subCurrentLine;
	}
}

// NppCommands.cpp:2815 IDM_VIEW_SYNSCROLLH — verbatim.
- (void)toggleSynScrollH
{
	bool isSynScrollH = !_syncInfo._isSynScrollH;
	_syncInfo._isSynScrollH = isSynScrollH;
	if (_syncInfo._isSynScrollH)
	{
		intptr_t mxoffset = [_mainEditor execute:SCI_GETXOFFSET];
		intptr_t pixel = [_mainEditor execute:SCI_TEXTWIDTH withW:STYLE_DEFAULT withL:(sptr_t)(uintptr_t)"P"];
		intptr_t mainColumn = mxoffset / pixel;

		intptr_t sxoffset = [_subEditor execute:SCI_GETXOFFSET];
		pixel = [_subEditor execute:SCI_TEXTWIDTH withW:STYLE_DEFAULT withL:(sptr_t)(uintptr_t)"P"];
		intptr_t subColumn = sxoffset / pixel;
		_syncInfo._column = mainColumn - subColumn;
	}
}

- (BOOL)isSynScrollV { return _syncInfo._isSynScrollV ? YES : NO; }
- (BOOL)isSynScrollH { return _syncInfo._isSynScrollH ? YES : NO; }

// Notepad_plus::checkSyncState (Notepad_plus.cpp:2850) — the state-reset
// half; the enableCommand/checkMenuItem halves are the port's
// validateMenuItem: (menu enablement/checking is AppKit's pull model).
- (void)checkSyncState
{
	const BOOL canDoSync = [self viewVisible:MAIN_VIEW] && [self viewVisible:SUB_VIEW];
	if (!canDoSync)
	{
		_syncInfo._isSynScrollV = false;
		_syncInfo._isSynScrollH = false;
	}
	else
	{
		[self syncZoom];
	}
}

// ---------------------------------------------------------------------------
// Document activation (Window menu / IDC_NEXT_DOC)
// ---------------------------------------------------------------------------

// Notepad_plus::activateDoc (Notepad_plus.cpp:4426) — verbatim.
- (void)activateDoc:(size_t)pos
{
	size_t nbDoc = _pDocTab->nbItem();
	if (pos == static_cast<size_t>(_pDocTab->getCurrentTabIndex()))
	{
		Buffer * buf = [_pEditView getCurrentBuffer];
		buf->increaseRecentTag();
		return;
	}

	if (pos < nbDoc)
	{
		BufferID id = _pDocTab->getBufferByIndex(pos);
		[self activateBuffer:id whichOne:[self currentView]];
	}
}

// Notepad_plus::activateNextDoc (Notepad_plus.cpp:4399) — verbatim. `direction`
// is the Windows bool: dirUp (true) walks to the previous tab (IDC_PREV_DOC),
// dirDown to the next (IDC_NEXT_DOC); both wrap into the other view at the ends.
- (void)activateNextDoc:(BOOL)direction
{
	int nbDoc = static_cast<int>(_pDocTab->nbItem());

	int curIndex = _pDocTab->getCurrentTabIndex();
	curIndex += (direction == dirUp) ? -1 : 1;

	if (curIndex >= nbDoc)
	{
		if ([self viewVisible:[self otherView]])
			[self switchEditViewTo:[self otherView]];
		curIndex = 0;
	}
	else if (curIndex < 0)
	{
		if ([self viewVisible:[self otherView]])
		{
			[self switchEditViewTo:[self otherView]];
			nbDoc = static_cast<int>(_pDocTab->nbItem());
		}
		curIndex = nbDoc - 1;
	}

	BufferID id = _pDocTab->getBufferByIndex(curIndex);
	[self activateBuffer:id whichOne:[self currentView]];
}

// ---------------------------------------------------------------------------
// Phase 58 — the clickable-link hot-spot engine (Notepad_plus.cpp:3678-3782).
// ---------------------------------------------------------------------------

// Notepad_plus::removeAllHotSpot (:3678-3694) — verbatim: the two DocTabViews
// walked, only buffers that allow clickable links cleared (the reference's
// own comment: nothing to clear where links are not allowed).
- (void)removeAllHotSpot
{
	NppDocTabModel *twoDocTab[] { _mainDocTab.get(), _subDocTab.get() };
	for (NppDocTabModel *pDocTab : twoDocTab)
	{
		for (size_t i = 0; i < pDocTab->nbItem(); ++i)
		{
			BufferID id = pDocTab->getBufferByIndex(i);
			Buffer *buf = FileManager::getInstance().getBufferByID(id);

			if (buf->allowClickableLink()) // if it's not allowed clickabled link in the buffer, there's nothing to be cleared
			{
				FileManager::getInstance().removeHotSpot(buf);
			}
		}
	}
}

// Notepad_plus::addHotSpot (:3696-3782) — verbatim, the documented Tier-2
// codepage hops folded in: the reference's MultiByteToWideChar(cp)/
// WideCharToMultiByte(cp) pair over the document code page is the port's
// UTF-8 <-> UTF-32 pair (the port's documents are always SC_CP_UTF8,
// NppCommon.h), applied over the explicit-length byte span so embedded NULs
// survive exactly like they do through the reference's +1/NUL-1 conversion
// dance. The bad_alloc guards become the plain std::vector/std::string
// allocations (the reference's early returns on OOM are unreachable here).
- (void)addHotSpot:(NppEditorView *)view
{
	if (_attemptingCloseOnQuit)
		return; // don't recalculate URLs when shutting down

	NppEditorView *pView = view ? view : [self editView];
	Buffer *currentBuf = [pView getCurrentBuffer];

	const int urlAction = static_cast<int>(NppParameters::getInstance().getNppGUI()._styleURL);
	sptr_t indicStyle = (urlAction == urlNoUnderLineFg) || (urlAction == urlNoUnderLineBg) ? INDIC_HIDDEN : INDIC_PLAIN;
	sptr_t indicHoverStyle = (urlAction == urlNoUnderLineBg) || (urlAction == urlUnderLineBg) ? INDIC_FULLBOX : INDIC_EXPLORERLINK;
	const sptr_t indicStyleCur = [pView execute:SCI_INDICGETSTYLE withW:(uptr_t)URL_INDIC];
	const sptr_t indicHoverStyleCur = [pView execute:SCI_INDICGETHOVERSTYLE withW:(uptr_t)URL_INDIC];

	if ((indicStyleCur != indicStyle) || (indicHoverStyleCur != indicHoverStyle))
	{
		[pView execute:SCI_INDICSETSTYLE withW:(uptr_t)URL_INDIC withL:indicStyle];
		[pView execute:SCI_INDICSETHOVERSTYLE withW:(uptr_t)URL_INDIC withL:indicHoverStyle];
		[pView execute:SCI_INDICSETALPHA withW:(uptr_t)URL_INDIC withL:70];
		[pView execute:SCI_INDICSETFLAGS withW:(uptr_t)URL_INDIC withL:SC_INDICFLAG_VALUEFORE];
	}

	intptr_t startPos = 0;
	intptr_t endPos = -1;
	[pView getVisibleStartAndEndPosition:&startPos endPos:&endPos];
	if (startPos >= endPos) return;
	[pView execute:SCI_SETINDICATORCURRENT withW:(uptr_t)URL_INDIC];

	if (urlAction == urlDisable || !currentBuf->allowClickableLink())
	{
		[pView execute:SCI_INDICATORCLEARRANGE withW:(uptr_t)startPos withL:endPos - startPos];
		return;
	}

	const sptr_t indicFore = [pView execute:SCI_STYLEGETFORE withW:(uptr_t)STYLE_DEFAULT];
	[pView execute:SCI_SETINDICATORVALUE withW:(uptr_t)indicFore];

	// getText(char*, start, end) (ScintillaEditView.cpp:2717-2724) straight
	// onto the buffer, then the UTF-8 -> wide hop. The reference converts
	// endPos - startPos + 1 bytes (the NUL included) and subtracts 1 from the
	// result; converting the exact span and taking its length is the same.
	std::vector<char> encodedText(static_cast<size_t>(endPos - startPos + 1), '\0');
	Sci_TextRangeFull tr{};
	tr.chrg.cpMin = static_cast<Sci_PositionCR>(startPos);
	tr.chrg.cpMax = static_cast<Sci_PositionCR>(endPos);
	tr.lpstrText = encodedText.data();
	[pView execute:SCI_GETTEXTRANGEFULL withW:0 withL:(sptr_t)&tr];

	std::wstring wideText = string2wstring(std::string(encodedText.data(),
	                                                   static_cast<size_t>(endPos - startPos)));
	const int wideTextLen = static_cast<int>(wideText.size());
	if (wideTextLen > 0)
	{
		int startWide = 0;
		int lenWide = 0;
		int startEncoded = 0;
		int lenEncoded = 0;
		while (true)
		{
			const bool r = nppIsUrl(&wideText[0], wideTextLen, startWide, &lenWide);
			if (lenWide <= 0)
				break;
			assert((startWide + lenWide) <= wideTextLen);
			// WideCharToMultiByte(cp, ..., NULL, 0, ...) — the UTF-8 byte
			// count of the same wide segment.
			lenEncoded = static_cast<int>(wstring2string(
				std::wstring(wideText.begin() + startWide,
				             wideText.begin() + startWide + lenWide)).size());
			if (r)
				[pView execute:SCI_INDICATORFILLRANGE withW:(uptr_t)(startEncoded + startPos) withL:lenEncoded];
			else
				[pView execute:SCI_INDICATORCLEARRANGE withW:(uptr_t)(startEncoded + startPos) withL:lenEncoded];
			startWide += lenWide;
			startEncoded += lenEncoded;

			if ((startWide >= wideTextLen) || ((startEncoded + startPos) >= endPos))
				break;
		}
	}
}

@end
