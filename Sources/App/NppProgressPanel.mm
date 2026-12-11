// NppProgressPanel.mm — see the header. Geometry follows Progress::setCtrlsPos
// (padding 5, path 18, Hits row 18, bar 10, button 80x25, client 565x95).
//
// Copyright (C)2025 Notepad++ macOS port contributors.
// SPDX-License-Identifier: GPL-3.0-or-later (derivative of Notepad++, GPL-3.0).

#import "NppProgressPanel.h"

#include "NppCommon.h"   // string2wstring / wstring2string

static NSString *NppNSStringFromW(const std::wstring &w)
{
	return [NSString stringWithUTF8String:wstring2string(w).c_str()];
}

@implementation NppProgressPanel
{
	NSWindow *_window;
	NSTextField *_pathText;        // _hPathText (SS_PATHELLIPSIS)
	NSTextField *_hitsStatic;      // _hRunningHitsStaticText ("Hits:")
	NSTextField *_hitsText;        // _hRunningHitsText
	NSProgressIndicator *_pbar;    // _hPBar (PBS_SMOOTH)
	NSButton *_cancelBtn;          // _hBtn
	NSModalSession _session;       // the pump handle (nil = not open)
	BOOL _cancelled;
	BOOL _pumping;                 // re-entry guard (the Cancel action runs inside a pump)
}

- (instancetype)init
{
	self = [super init];
	if (!self)
		return nil;

	// Client 565x95 (Progress::_szClient); the caption rides on top
	// (WS_POPUP | WS_CAPTION — no close/minimize boxes).
	const CGFloat w = 565;
	const CGFloat h = 95;
	_window = [[NSWindow alloc]
		initWithContentRect:NSMakeRect(0, 0, w, h)
				  styleMask:(NSWindowStyleMaskTitled)
					backing:NSBackingStoreBuffered
					  defer:NO];
	[_window setReleasedWhenClosed:NO];
	[_window setRestorable:NO];
	[_window setExcludedFromWindowsMenu:YES];
	[_window setMovableByWindowBackground:YES];

	NSView *content = [_window contentView];

	// setCtrlsPos: padding 5; path row y=5 h=18; hits row y=23 h=18; bar
	// y=41 h=10; button y=59 (80x25 centered). Windows y-down; the flipped
	// content view keeps the same coordinates.
	const CGFloat padding = 5;
	const CGFloat xClientPadded = w - padding * 2;

	_pathText = [[NSTextField alloc]
		initWithFrame:NSMakeRect(padding, h - 5 - 18, xClientPadded, 18)];
	[_pathText setBezeled:NO];
	[_pathText setDrawsBackground:NO];
	[_pathText setEditable:NO];
	[_pathText setSelectable:NO];
	[_pathText setLineBreakMode:NSLineBreakByTruncatingMiddle];  // SS_PATHELLIPSIS
	[content addSubview:_pathText];

	const CGFloat xTextHits = 150;
	_hitsStatic = [[NSTextField alloc]
		initWithFrame:NSMakeRect((xClientPadded - padding) / 2 - xTextHits, h - 23 - 18, xTextHits, 18)];
	[_hitsStatic setBezeled:NO];
	[_hitsStatic setDrawsBackground:NO];
	[_hitsStatic setEditable:NO];
	[_hitsStatic setSelectable:NO];
	[_hitsStatic setAlignment:NSTextAlignmentRight];            // SS_RIGHT
	[_hitsStatic setStringValue:@"Hits:"];                       // progress-hits-title
	[content addSubview:_hitsStatic];

	_hitsText = [[NSTextField alloc]
		initWithFrame:NSMakeRect((xClientPadded + padding) / 2, h - 23 - 18, xTextHits, 18)];
	[_hitsText setBezeled:NO];
	[_hitsText setDrawsBackground:NO];
	[_hitsText setEditable:NO];
	[_hitsText setSelectable:NO];
	[content addSubview:_hitsText];

	_pbar = [[NSProgressIndicator alloc]
		initWithFrame:NSMakeRect(padding, h - 41 - 10, xClientPadded, 10)];
	[_pbar setStyle:NSProgressIndicatorStyleBar];
	[_pbar setMinValue:0];
	[_pbar setMaxValue:100];
	[_pbar setIndeterminate:NO];
	[content addSubview:_pbar];

	_cancelBtn = [[NSButton alloc]
		initWithFrame:NSMakeRect((xClientPadded - 80) / 2, h - 59 - 25, 80, 25)];
	[_cancelBtn setTitle:@"Cancel"];                             // common-cancel
	[_cancelBtn setBezelStyle:NSBezelStyleRounded];
	[_cancelBtn setTarget:self];
	[_cancelBtn setAction:@selector(cancelClicked:)];
	[_cancelBtn setKeyEquivalent:@"\u001b"];                      // Escape cancels
	[content addSubview:_cancelBtn];

	return self;
}

// Progress::open — header as caption, centered over the caller window, then
// the modal session the search loop pumps.
- (void)openWithHeader:(const wchar_t *)header parent:(NSWindow *)parent
{
	if (_session)
		return;	// reference refCount guard — never nested here

	std::wstring title = header && *header ? std::wstring(header) : std::wstring(L"Operation progress...");
	[_window setTitle:NppNSStringFromW(title)];

	_pathText.stringValue = @"";
	_hitsText.stringValue = @"";
	[_pbar setDoubleValue:0];
	[_cancelBtn setEnabled:YES];
	_cancelled = NO;

	NSRect frame = [_window frame];
	NSWindow *anchor = parent ?: NSApp.keyWindow;
	if (anchor) {
		const NSRect a = [anchor frame];
		frame.origin.x = a.origin.x + (a.size.width - frame.size.width) / 2;
		frame.origin.y = a.origin.y + (a.size.height - frame.size.height) / 2;
		[_window setFrameOrigin:frame.origin];
	} else {
		[_window center];
	}

	[_window orderFront:nil];
	_session = [NSApp beginModalSessionForWindow:_window];
	// The first pump makes the window key (the reference's progress window
	// owns the UI while the main thread is inside the search loop).
	[self processEvents];
}

// Progress::close.
- (void)close
{
	if (_session) {
		[NSApp endModalSession:_session];
		_session = nil;
	}
	[_window orderOut:nil];
}

// Progress::isCancelled — the reset event handle ≡ the Cancel click. A
// panel that was never opened was never cancelled (the reference's
// _hwnd == NULL branch).
- (BOOL)isCancelled
{
	return _cancelled && _session != nil;
}

// Progress::setPercent — bar position + path + hits (PostMessage/SendMessage
// cross-thread → direct label updates + one pump here).
- (void)setPercent:(int)percent fileName:(const wchar_t *)fileName hits:(int)nbHitsSoFar
{
	if (!_session)
		return;
	[_pbar setDoubleValue:percent];
	_pathText.stringValue = NppNSStringFromW(fileName ? fileName : L"");
	_hitsText.stringValue = [NSString stringWithFormat:@"%d", nbHitsSoFar];
	[self processEvents];
}

// Progress::setInfo — path (+ hits unless -1).
- (void)setInfo:(const wchar_t *)info hits:(int)nbHitsSoFar
{
	if (!_session)
		return;
	_pathText.stringValue = NppNSStringFromW(info ? info : L"");
	if (nbHitsSoFar != -1)
		_hitsText.stringValue = [NSString stringWithFormat:@"%d", nbHitsSoFar];
	[self processEvents];
}

// Tier-3 pump: runModalSession processes the panel's events (Cancel!) and
// returns immediately otherwise — the search loop keeps running. The Cancel
// button's action dispatches inside the pump, hence the re-entry guard.
- (void)processEvents
{
	if (!_session || _pumping)
		return;
	_pumping = YES;
	[NSApp runModalSession:_session];
	_pumping = NO;
}

// wndProc BN_CLICKED branch: ResetEvent + disable + "Cancelling...".
- (void)cancelClicked:(id)sender
{
	_cancelled = YES;
	[_cancelBtn setEnabled:NO];
	_pathText.stringValue = NppNSStringFromW(L"Cancelling operation, please wait...");
}

@end
