// NppColourPicker.mm — see NppColourPicker.h for the reference map.
// Copyright (C)2025 Notepad++ macOS port contributors.
// SPDX-License-Identifier: GPL-3.0-or-later (derivative of Notepad++, GPL-3.0).
#import "NppColourPicker.h"

#import "NppColourPopup.h"
#include "NppDarkMode.h"   // isEnabled() + getDlgBackgroundColor() (Phase 55)

// WM_ENABLE(FALSE) / COLOR_3DFACE light-scheme value (ColourPicker.cpp:198).
// COLOR_3DFACE and COLOR_BTNFACE are the SAME index (1) in the Windows system
// colour table, which is why the reference's disabled swatch always vanishes
// into the page it sits on. The port paints its dialog pages with that one
// surface colour too — #F5F5F5, the value measured on the reference's own
// capture (PageBackground(), NppPreferenceDialog.mm:66-71) — so the swatch
// takes the same value here rather than the literal Windows #F0F0F0, which on
// this side would have read as a slightly darker square than its page
// (PLATFORM_MAPPING "System colours").
static constexpr COLORREF k3DFACE = RGB(0xF5, 0xF5, 0xF5);

static NSColor *NppPickerNSColorFrom(COLORREF c)
{
	// COLORREF is 0x00BBGGRR (NppColors.h).
	return [NSColor colorWithSRGBRed:(c & 0xFF) / 255.0
	                           green:((c >> 8) & 0xFF) / 255.0
	                            blue:((c >> 16) & 0xFF) / 255.0
	                           alpha:1.0];
}

@implementation NppColourPicker
{
	COLORREF _currentColour;
	NppColourPopup *_pColourPopup;
}

- (instancetype)initWithFrame:(NSRect)frameRect
{
	self = [super initWithFrame:frameRect];
	if (self)
	{
		_currentColour = RGB(0xFF, 0x00, 0x00);	// ColourPicker.h:46
		_isEnabled = YES;				// ColourPicker.h:47
		_windowEnabled = YES;			// WM_ENABLE state (Phase 38)
		_disableRightClick = NO;			// ColourPicker.h:48
	}
	return self;
}

- (BOOL)acceptsFirstMouse:(NSEvent *)event { return YES; }

// WM_ERASEBKGND → drawBackground (ColourPicker.cpp:52-74): fill the client
// with _currentColour, then Rectangle() outlines it with the selected pen —
// NppDarkMode::getEdgePen() (NppDarkMode.cpp:767, i.e. the theme's edge
// colour) when dark mode is on, the stock DC_PEN (black) otherwise. The stroke
// is inset by half its width so the 1pt frame sits INSIDE the client rect like
// GDI's Rectangle() does — stroking the bounds would bleed half a point
// outside and make the 25x25 swatch measure 26x26.
// WM_PAINT → drawForeground (:76-97): the disabled hatch overlay.
- (void)drawRect:(NSRect)dirtyRect
{
	NSRect rc = self.bounds;

	[NppPickerNSColorFrom(_currentColour) setFill];
	NSRectFill(rc);
	const COLORREF edgeClr = NppDarkMode::isEnabled() ? NppDarkMode::getEdgeColor()
	                                                 : RGB(0, 0, 0);
	[NppPickerNSColorFrom(edgeClr) setStroke];
	NSBezierPath *edge = [NSBezierPath bezierPathWithRect:NSInsetRect(rc, 0.5, 0.5)];
	edge.lineWidth = 1;
	[edge stroke];

	if (_isEnabled)
		return;

	// drawForeground: white strikeout when the swatch is dark (the
	// R+G+B < 200 rule, ColourPicker.cpp:85-86), HS_FDIAGONAL hatch.
	COLORREF strikeOut = RGB(0, 0, 0);
	if (((_currentColour) & 0xFF) +
		((_currentColour >> 8) & 0xFF) +
		((_currentColour >> 16) & 0xFF) < 200)
		strikeOut = RGB(0xFF, 0xFF, 0xFF);

	[NppPickerNSColorFrom(strikeOut) setStroke];
	NSBezierPath *hatch = [NSBezierPath bezierPath];
	hatch.lineWidth = 1;
	// HS_FDIAGONAL: 45° "/" lines; the GDI pattern repeats every 4px.
	for (CGFloat x = -NSHeight(rc); x < NSWidth(rc); x += 4.0)
	{
		[hatch moveToPoint:NSMakePoint(x, 0)];
		[hatch lineToPoint:NSMakePoint(x + NSHeight(rc), NSHeight(rc))];
	}
	[NSGraphicsContext saveGraphicsState];
	NSRectClip(rc);
	[hatch stroke];
	[NSGraphicsContext restoreGraphicsState];
}

- (COLORREF)colour { return _currentColour; }

- (void)setColour:(COLORREF)c
{
	// ColourPicker.h:32-34 — plain assignment, no repaint (1:1).
	_currentColour = c;
}

+ (COLORREF)disabledColourForDarkMode:(BOOL)isDark
{
	// WM_ENABLE(FALSE) (ColourPicker.cpp:198) — `NppDarkMode::isEnabled() ?
	// getDlgBackgroundColor() : GetSysColor(COLOR_3DFACE)`, with the flag left to
	// the caller because the reference reads the engine latch in WM_ENABLE
	// (:198) but the _darkmode._isEnabled field in the Dark Mode page's
	// epilogue (preferenceDlg.cpp:2979).
	return isDark ? NppDarkMode::getDlgBackgroundColor() : k3DFACE;
}

- (void)grayOutForWindowDisable
{
	// WM_ENABLE(FALSE) (ColourPicker.cpp:194-202) — the reference's one line
	// picks the palette's dialog colour when dark mode is on and COLOR_3DFACE
	// otherwise, so the disabled swatch always matches the surface it sits on.
	_currentColour = [NppColourPicker disabledColourForDarkMode:NppDarkMode::isEnabled()];
	[self setNeedsDisplay:YES];
}

- (void)setWindowEnabled:(BOOL)on
{
	_windowEnabled = on;
	if (!on)
	{
		// WM_ENABLE(FALSE) (ColourPicker.cpp:196-199). WM_ENABLE(TRUE) has no
		// else branch in the reference — the swatch colour comes back through
		// the owner's setColour, which always runs first.
		[self grayOutForWindowDisable];
	}
}

- (NppColourPopup *)colourPopup { return _pColourPopup; }

// WM_LBUTTONDOWN/WM_LBUTTONDBLCLK (ColourPicker.cpp:124-151): destroy the
// popup, then create one seeded with the current colour and place its
// top-left at the client (left+2, bottom) screen point.
- (void)openColourPopup
{
	// A disabled Win32 control never sees the click (WM_ENABLE gate).
	if (!_windowEnabled)
		return;

	[_pColourPopup dismiss];
	_pColourPopup = nil;

	const NSRect winRect = [self convertRect:self.bounds toView:nil];
	NppColourPopup *popup = [[NppColourPopup alloc] initWithColour:_currentColour];
	__weak NppColourPicker *me = self;
	popup.onPick = ^(COLORREF colour) { [me pickupColour:colour]; };
	_pColourPopup = popup;
	[popup popupBelowRect:winRect inWindow:self.window];
}

- (void)mouseDown:(NSEvent *)event
{
	[self openColourPopup];
}

// WM_RBUTTONDOWN (ColourPicker.cpp:153-161): flip the enabled state,
// notify the parent (CPN_COLOURPICKED), redraw.
- (void)rightMouseDown:(NSEvent *)event
{
	if (_disableRightClick)
		return;

	_isEnabled = !_isEnabled;
	[self setNeedsDisplay:YES];
	if (self.onColourChanged)
		self.onColourChanged(_currentColour);
}

// WM_PICKUP_COLOR (ColourPicker.cpp:173-185): destroy the popup, and only
// when the colour actually changed set it + notify + redraw. The popup
// already dismissed itself before invoking the block.
- (void)pickupColour:(COLORREF)clr
{
	_pColourPopup = nil;

	if (_currentColour != clr)
	{
		_currentColour = clr;
		[self setNeedsDisplay:YES];
		if (self.onColourChanged)
			self.onColourChanged(clr);
	}
}

@end
