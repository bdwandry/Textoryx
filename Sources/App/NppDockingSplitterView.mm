// NppDockingSplitterView.mm — see NppDockingSplitterView.h.
// DockingSplitter.cpp port map: create/reSizeTo :37-105 (lazy Win32 window
// creation is implicit on macOS), runProc :127-182 (WM_LBUTTONDOWN capture,
// WM_LBUTTONUP release, WM_MOUSEMOVE → DMM_MOVE_SPLITTER with the old−new
// delta, WM_ERASEBKGND COLOR_3DFACE fill).
//
// Copyright (C)2025 Notepad++ macOS port contributors.
// SPDX-License-Identifier: GPL-3.0-or-later (derivative of Notepad++, GPL-3.0).
#import "NppDockingSplitterView.h"

#import "NppDockingManager.h"
#import "NppDocking.h"   // NppDockSplitterWidth

@implementation NppDockingSplitterView
{
	BOOL _horizontal;
	BOOL _isLeftButtonDown;
	NSPoint _ptOldPos;   // screen, y-down (GetCursorPos equivalent)
}

- (instancetype)initWithHorizontal:(BOOL)horizontal
{
	self = [super initWithFrame:NSMakeRect(0, 0, NppDockSplitterWidth, NppDockSplitterWidth)];
	if (self)
		_horizontal = horizontal;
	return self;
}

- (BOOL)isFlipped { return YES; }   // y-down, so the Windows delta signs hold

- (BOOL)horizontal { return _horizontal; }

// wc.hCursor = IDC_SIZENS / IDC_SIZEWE (:49/:55)
- (void)resetCursorRects
{
	[super resetCursorRects];
	[self addCursorRect:self.bounds
	             cursor:(_horizontal ? [NSCursor resizeUpDownCursor] : [NSCursor resizeLeftRightCursor])];
}

- (void)drawRect:(NSRect)dirtyRect
{
	// WM_ERASEBKGND — ::GetSysColorBrush(COLOR_3DFACE) (:68)
	[[NSColor colorWithSRGBRed:240/255.0 green:240/255.0 blue:240/255.0 alpha:1] setFill];
	NSRectFill(self.bounds);
}

// Screen point of the current mouse, Windows y-down.
- (NSPoint)mouseScreenPointDown
{
	NSEvent *ev = NSApp.currentEvent;
	const CGFloat primaryH = NSScreen.screens.firstObject.frame.size.height;
	if (!ev || !ev.window)
	{
		const NSPoint md = NSEvent.mouseLocation;
		return NSMakePoint(md.x, primaryH - md.y);
	}
	const NSRect scr = [ev.window convertRectToScreen:NSMakeRect(ev.locationInWindow.x, ev.locationInWindow.y, 0, 0)];
	return NSMakePoint(scr.origin.x, primaryH - scr.origin.y);
}

- (void)mouseDown:(NSEvent *)event
{
	// WM_LBUTTONDOWN — SetCapture + remember the position (:131-136)
	_isLeftButtonDown = YES;
	_ptOldPos = [self mouseScreenPointDown];
}

- (void)mouseUp:(NSEvent *)event
{
	// WM_LBUTTONUP — ReleaseCapture (:137-142)
	_isLeftButtonDown = NO;
}

- (void)mouseDragged:(NSEvent *)event
{
	// WM_MOUSEMOVE (:145-165): SendMessage(_hMessage, DMM_MOVE_SPLITTER,
	// old − new, splitter). The manager receives the CONT_* index directly.
	if (!_isLeftButtonDown)
		return;
	const NSPoint pt = [self mouseScreenPointDown];
	if (_horizontal && _ptOldPos.y != pt.y)
		[(NppDockingManager *)_manager dmmMoveSplitter:_containerIndex
		                                        offset:(NSInteger)(_ptOldPos.y - pt.y)];
	else if (!_horizontal && _ptOldPos.x != pt.x)
		[(NppDockingManager *)_manager dmmMoveSplitter:_containerIndex
		                                        offset:(NSInteger)(_ptOldPos.x - pt.x)];
	_ptOldPos = pt;
}

@end
