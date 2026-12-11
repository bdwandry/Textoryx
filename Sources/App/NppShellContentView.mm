// NppShellContentView.mm — see NppShellContentView.h.
//
// Copyright (C)2025 Notepad++ macOS port contributors.
// SPDX-License-Identifier: GPL-3.0-or-later
#import "NppShellContentView.h"

#import "NppToolbarView.h"

#include "Parameters.h"   // FindHistory._incrementalSearchBarAtTop (Phase 27 band side)

@implementation NppShellContentView
{
	NSView *_content;
	NSView *_incSearchBar;   // Phase 27 — NppIncrementalSearchBar band
}

- (instancetype)initWithMenuBar:(NppMenuBarView *)menuBar
                        toolbar:(NSView *)toolbar
                      statusBar:(NSView *)statusBar
                        content:(NSView *)content
{
	const CGFloat h = [NppMenuBarView barHeight]
		+ (toolbar ? [toolbar frame].size.height : 0)
		+ (statusBar ? [statusBar frame].size.height : 0);
	self = [super initWithFrame:NSMakeRect(0, 0, content.frame.size.width,
	                                       content.frame.size.height + h)];
	if (self)
	{
		_menuBar = menuBar;
		_toolbar = toolbar;
		_statusBar = statusBar;
		_content = content;

		// Non-flipped: y grows up, so the menu bar / toolbar sit at the TOP
		// (max y), the status bar at the BOTTOM (y = 0) and the content fills
		// the middle — matching the Windows client area (menu + rebar on top,
		// status control along the bottom edge).
		menuBar.autoresizingMask = NSViewWidthSizable | NSViewMinYMargin;
		toolbar.autoresizingMask = NSViewWidthSizable | NSViewMinYMargin;
		statusBar.autoresizingMask = NSViewWidthSizable | NSViewMaxYMargin;
		content.autoresizingMask = NSViewWidthSizable | NSViewHeightSizable;

		[self addSubview:content];
		if (toolbar)
			[self addSubview:toolbar];
		[self addSubview:menuBar];
		if (statusBar)
			[self addSubview:statusBar];

		[self relayoutBars];

		// Phase 68 — the window accepts file drops, which is what
		// WS_EX_ACCEPTFILES on the reference's main window (Notepad_plus_Window.cpp:103)
		// means: the shell's whole client area is a drop target, and the drop is
		// answered by Notepad_plus::dropFiles (see -performDragOperation: below).
		//
		// Subviews that register their own dragged types are consulted first, which
		// reproduces the reference's ChildWindowFromPointEx hit test
		// (Notepad_plus.cpp:4711-4719): the Scintilla view (a drop over the document
		// area → SCN_URIDROPPED) and the tab bars (a drop over a strip → dropFiles
		// with that bar's view) each claim their own area, and everything this view
		// still receives — the menu strip, the toolbar band, the status bar, the
		// splitters, the docking chrome — is the hit test's "else: do not change the
		// current Notepad++ edit-view" case, i.e. intoView:-1.
		[self registerForDraggedTypes:@[NSPasteboardTypeFileURL]];

		// Toolbar icon-set switch changes the strip height (Windows:
		// ToolBar::reset → rebar reNew → NppBigSwitch.cpp:821 re-move).
		if (toolbar)
		{
			[NSNotificationCenter.defaultCenter addObserver:self
				selector:@selector(relayoutBars)
				name:NppToolbarHeightDidChangeNotification
				object:toolbar];
		}
	}
	return self;
}

- (instancetype)initWithMenuBar:(NppMenuBarView *)menuBar toolbar:(NSView *)toolbar content:(NSView *)content
{
	return [self initWithMenuBar:menuBar toolbar:toolbar statusBar:nil content:content];
}

- (instancetype)initWithMenuBar:(NppMenuBarView *)menuBar content:(NSView *)content
{
	return [self initWithMenuBar:menuBar toolbar:nil statusBar:nil content:content];
}

- (void)dealloc
{
	[NSNotificationCenter.defaultCenter removeObserver:self];
}

// AppKit calls -layout on the window-resize / setNeedsLayout passes — the
// WM_SIZE re-stack of the bands (the incremental search bar's show/hide and
// top/bottom toggle run through here, like the rebar's band re-insert).
- (void)layout
{
	[super layout];
	[self relayoutBars];
}

- (void)setIncrementalSearchBar:(NSView *)bar
{
	if (_incSearchBar == bar)
		return;

	[_incSearchBar removeFromSuperview];
	_incSearchBar = bar;
	if (bar)
	{
		bar.autoresizingMask = NSViewWidthSizable | NSViewMaxYMargin;
		// Below the menu bar/toolbar in z-order (the rebar band draws with
		// the window background, no overlap concerns).
		[self addSubview:bar positioned:NSWindowBelow relativeTo:nil];
	}
	[self relayoutBars];
}

- (NSView *)incrementalSearchBar
{
	return _incSearchBar;
}

- (void)relayoutBars
{
	const CGFloat w = self.bounds.size.width;
	// The menu strip only takes its row while shown (NPPM_HIDEMENU —
	// NppBigSwitch.cpp:3511-3527 SetMenu(hwnd, NULL): the work area gains the
	// menu's row, which the port's in-window strip gives back here).
	const CGFloat menuH = _menuBar.hidden ? 0 : [NppMenuBarView barHeight];
	// The toolbar band only takes its row while shown — NPPM_HIDETOOLBAR
	// (NppBigSwitch.cpp:3497-3504) toggles the rebar band's visibility and
	// WM_SIZE hands the freed row to the document area (Phase 53).
	const CGFloat tbH = (_toolbar && !_toolbar.hidden)
		? [NppToolbarView barHeightForIconSet:[(NppToolbarView *)_toolbar iconSet]] : 0;
	// Status bar height only counts while shown (NPPM_HIDESTATUSBAR shrinks
	// the document area — NppBigSwitch.cpp:3545 display + WM_SIZE).
	const CGFloat sbH = (_statusBar && !_statusBar.hidden) ? _statusBar.frame.size.height : 0;

	// The incremental search band takes a row of its own while visible — the
	// rebar band behaviour (RBBS_BREAK row; bottom rebar by default, top rebar
	// per FindHistory._incrementalSearchBarAtTop, NppBigSwitch.cpp:2771).
	const BOOL incVisible = _incSearchBar && !_incSearchBar.hidden;
	const BOOL incAtTop = NppParameters::getInstance().getFindHistory()._incrementalSearchBarAtTop;
	const CGFloat incH = incVisible ? _incSearchBar.frame.size.height : 0;

	// Top-down: menu bar at the very top, toolbar below it; status bar along
	// the bottom edge; content fills the middle (flipped arithmetic: y
	// measured from the bottom).
	_menuBar.frame = NSMakeRect(0, self.bounds.size.height - [NppMenuBarView barHeight], w,
	                           [NppMenuBarView barHeight]);
	if (_toolbar)
		_toolbar.frame = NSMakeRect(0, self.bounds.size.height - menuH - tbH, w, tbH);
	if (_statusBar)
		_statusBar.frame = NSMakeRect(0, 0, w, _statusBar.frame.size.height);
	if (_incSearchBar)
	{
		// top band: below the toolbar; bottom band: above the status bar.
		const CGFloat y = incAtTop ? (self.bounds.size.height - menuH - tbH - incH) : sbH;
		_incSearchBar.frame = NSMakeRect(0, y, w, _incSearchBar.frame.size.height);
	}
	_content.frame = NSMakeRect(0, sbH + (incVisible && !incAtTop ? incH : 0), w,
	                            self.bounds.size.height - menuH - tbH - sbH
	                                - (incVisible ? incH : 0));
}

// Windows accelerator pre-pass (Notepad_plus_Window::run_message_loop checks
// the accelerator table before dispatching WM_KEYDOWN). AppKit calls this on
// the view hierarchy before any keyDown reaches the first responder.
- (BOOL)performKeyEquivalent:(NSEvent *)event
{
	if (_dispatcher)
	{
		const NSInteger cmd = NppAcceleratorCommandForEvent(event);
		if (cmd != 0)
		{
			[_dispatcher command:cmd];
			return YES;
		}
	}
	return [super performKeyEquivalent:event];
}

// ---- Phase 68 — a drop on the window chrome (see the registration above) -----
//
// Windows: the shell hands the drop to the nearest ancestor with WS_EX_ACCEPTFILES,
// which is the main window, and the reference answers WM_DROPFILES with
// Notepad_plus::dropFiles(hdrop) (the WM_DROPFILES case of its message loop). Here
// the same drop reaches this view, and the same function runs on the same list.
//
// intoView:-1 is the reference's hit-test miss: neither edit view nor a tab strip
// owned the drop point, so dropFiles leaves the active view alone and only does
// what the dropped names ask for (open the files, or hand the folders to
// launchFileBrowser, or the both-kinds warning).

- (NSDragOperation)draggingEntered:(id<NSDraggingInfo>)sender
{
	return [self _dropOperationFor:sender];
}

- (NSDragOperation)draggingUpdated:(id<NSDraggingInfo>)sender
{
	return [self _dropOperationFor:sender];
}

// The reference has no "can this drop land here" step at all — WS_EX_ACCEPTFILES
// accepts every file drop and dropFiles then decides (its first branch is literally
// "invalid paths, do nothing"). The closest AppKit answer is to promise the copy
// whenever the pasteboard carries file URLs, so the cursor says "drop here" for the
// drops dropFiles can act on and nothing else.
- (NSDragOperation)_dropOperationFor:(id<NSDraggingInfo>)sender
{
	NSPasteboard *pb = [sender draggingPasteboard];
	if (_dispatcher && [[pb types] containsObject:NSPasteboardTypeFileURL])
		return NSDragOperationCopy;
	return NSDragOperationNone;
}

- (BOOL)performDragOperation:(id<NSDraggingInfo>)sender
{
	NSArray<NSURL *> *urls = [[sender draggingPasteboard]
	    readObjectsForClasses:@[NSURL.class] options:nil];
	if (urls.count == 0)
		return NO;   // the reference's "invalid paths, do nothing"

	[self.dispatcher dropURLs:urls intoView:-1];
	return YES;
}

@end
