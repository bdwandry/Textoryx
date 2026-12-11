// NppColourPopup.mm — see NppColourPopup.h for the reference map.
// Copyright (C)2025 Notepad++ macOS port contributors.
// SPDX-License-Identifier: GPL-3.0-or-later (derivative of Notepad++, GPL-3.0).
#import "NppColourPopup.h"

#import <cmath>
#import <vector>

// Windows light-mode system colours consumed by WM_DRAWITEM (the classic
// scheme values, the same fixed palette the Phase-18 popup renderer uses).
static constexpr COLORREF k3DFACE        = RGB(0xF0, 0xF0, 0xF0);
static constexpr COLORREF kBTNSHADOW     = RGB(0x80, 0x80, 0x80);
static constexpr COLORREF kBTN_HIGHLIGHT = RGB(0xFF, 0xFF, 0xFF);
static constexpr COLORREF kBLACK         = RGB(0x00, 0x00, 0x00);

static NSColor *NppNSColorFrom(COLORREF c)
{
	// COLORREF is 0x00BBGGRR (NppColors.h).
	return [NSColor colorWithSRGBRed:(c & 0xFF) / 255.0
	                           green:((c >> 8) & 0xFF) / 255.0
	                            blue:((c >> 16) & 0xFF) / 255.0
	                           alpha:1.0];
}

static COLORREF NppCOLORREFFromNS(NSColor *color)
{
	NSColor *rgb = [color colorUsingColorSpace:NSColorSpace.sRGBColorSpace];
	return RGB((unsigned char)lround(rgb.redComponent * 255.0),
	           (unsigned char)lround(rgb.greenComponent * 255.0),
	           (unsigned char)lround(rgb.blueComponent * 255.0));
}

// IDD_COLOUR_POPUP 132×113 DLU at the DLU×1.5 convention (the rc's FONT 8
// base units — the Phase-32 dialog convention).
static constexpr CGFloat kPopupW = 198.0;	// 132 × 1.5
static constexpr CGFloat kPopupH = 170.0;	// 113 × 1.5 (169.5 rounded up)
// IDC_COLOUR_LIST 7,7,117,79 DLU.
static constexpr CGFloat kGridX = 11.0, kGridY = 11.0, kGridW = 175.0, kGridH = 119.0;
// DEFPUSHBUTTON "More Colors..." 30,92,72,14 DLU.
static constexpr CGFloat kBtnX = 45.0, kBtnY = 138.0, kBtnW = 108.0, kBtnH = 21.0;

// The grid view — WM_DRAWITEM (ColourPopup.cpp:151-226) ported:
// ODA_DRAWENTIRE fills the swatch inset -3 with a 1px black frame;
// ODA_SELECT draws the 3D border (BTNSHADOW up the left and across the
// top, BTN_HIGHLIGHT down the right and across the bottom — the reference
// comment "lighted/darkened" naming kept as-is) or the COLOR_3DFACE frame
// when unselected. LBN_SELCHANGE fires on mouse-down in the Win32 listbox
// → mouseDown picks here.
@interface NppColourGridView : NSView
@property (nonatomic) NSInteger hotIndex;	// the ODS_SELECTED row
@property (nonatomic, copy) void (^onPickIndex)(NSInteger index);
@end

@implementation NppColourGridView
{
	std::vector<NSRect> _cells;	// 48 swatch rects (the MEASUREITEM 8×6 grid)
}

- (instancetype)initWithFrame:(NSRect)frameRect
{
	self = [super initWithFrame:frameRect];
	if (self)
	{
		_hotIndex = -1;
		[self layoutCells];
	}
	return self;
}

- (BOOL)isFlipped { return YES; }	// keep the rc's top-left coordinates
- (BOOL)acceptsFirstMouse:(NSEvent *)event { return YES; }

// WM_MEASUREITEM (ColourPopup.cpp:76-85): itemHeight = rc.height / 6,
// itemWidth = rc.width / 8 — 8 columns × 6 rows.
- (void)layoutCells
{
	_cells.clear();
	const CGFloat itemW = NSWidth(self.bounds) / 8;
	const CGFloat itemH = NSHeight(self.bounds) / 6;
	for (NSInteger row = 0; row < 6; ++row)
		for (NSInteger col = 0; col < 8; ++col)
			_cells.push_back(NSMakeRect(col * itemW, row * itemH, itemW, itemH));
}

- (void)resizeSubviewsWithOldSize:(NSSize)oldSize { [self layoutCells]; }

- (void)drawRect:(NSRect)dirtyRect
{
	const auto &items = [NppColourPopup colorItems];
	for (NSUInteger i = 0; i < _cells.size(); ++i)
	{
		NSRect rc = _cells[i];

		// ODA_DRAWENTIRE: InflateRect(-3, -3), FillRect(colour),
		// FrameRect(black).
		NSRect swatch = NSInsetRect(rc, 3, 3);
		[NppNSColorFrom(items[i]) setFill];
		NSRectFill(swatch);
		[NppNSColorFrom(kBLACK) setStroke];
		NSFrameRect(swatch);

		// ODA_SELECT.
		if ((NSInteger)i == _hotIndex)
		{
			NSRect sel = rc;
			sel.size.height -= 1;	// rc.bottom--, rc.right--
			sel.size.width -= 1;
			// "Draw the lighted side" — BTNSHADOW up the left, across the top.
			[NppNSColorFrom(kBTNSHADOW) setStroke];
			NSBezierPath *leftTop = [NSBezierPath bezierPath];
			[leftTop moveToPoint:NSMakePoint(NSMinX(sel), NSMaxY(sel))];
			[leftTop lineToPoint:NSMakePoint(NSMinX(sel), NSMinY(sel))];
			[leftTop lineToPoint:NSMakePoint(NSMaxX(sel), NSMinY(sel))];
			[leftTop setLineWidth:1];
			[leftTop stroke];
			// "Draw the darkened side" — BTN_HIGHLIGHT down the right,
			// across the bottom.
			[NppNSColorFrom(kBTN_HIGHLIGHT) setStroke];
			NSBezierPath *rightBottom = [NSBezierPath bezierPath];
			[rightBottom moveToPoint:NSMakePoint(NSMaxX(sel), NSMinY(sel))];
			[rightBottom lineToPoint:NSMakePoint(NSMaxX(sel), NSMaxY(sel))];
			[rightBottom lineToPoint:NSMakePoint(NSMinX(sel), NSMaxY(sel))];
			[rightBottom setLineWidth:1];
			[rightBottom stroke];
		}
		else
		{
			// Unselected: FrameRect with COLOR_3DFACE over the cell margin.
			[NppNSColorFrom(k3DFACE) setStroke];
			NSBezierPath *face = [NSBezierPath bezierPathWithRect:rc];
			[face setLineWidth:1];
			[face stroke];
		}
	}
}

- (NSInteger)indexAt:(NSPoint)pt
{
	for (NSUInteger i = 0; i < _cells.size(); ++i)
		if (NSPointInRect(pt, _cells[i]))
			return (NSInteger)i;
	return -1;
}

// LBN_SELCHANGE (ColourPopup.cpp:248-259) — the Win32 listbox selects on
// mouse-down, so the pick fires there.
- (void)mouseDown:(NSEvent *)event
{
	const NSInteger idx = [self indexAt:[self convertPoint:event.locationInWindow fromView:nil]];
	if (idx >= 0 && self.onPickIndex)
		self.onPickIndex(idx);
}

@end

// Borderless windows need the key override to receive the grid clicks and
// the deactivate notification the reference's WA_INACTIVE path maps to.
@interface NppColourPopupPanel : NSWindow
@end
@implementation NppColourPopupPanel
- (BOOL)canBecomeKeyWindow { return YES; }
@end

// The "More Colors..." path delivers the NSColorPanel result through
// windowWillClose: (the ChooseColorW modal loop's Tier-3 equivalent).
@interface NppColourPopup () <NSWindowDelegate>
@end

@implementation NppColourPopup
{
	NppColourPopupPanel *_panel;
	NppColourGridView *_grid;
	NSButton *_moreButton;
	COLORREF _colour;
	NSColor *_panelSeed;	// the ChooseColor CC_RGBINIT value for the compare
}

+ (const std::array<COLORREF, 48>&)colorItems
{
	// ColourPopup.cpp:39-50 — verbatim (the duplicated RGB(64,0,64) pair at
	// indices 36/37 is the reference's own table, kept).
	static const std::array<COLORREF, 48> items{ {
		RGB(  0,   0,   0), RGB( 64,   0,   0), RGB(128,   0,   0), RGB(128,  64,  64), RGB(255,   0,   0), RGB(255, 128, 128),
		RGB(255, 255, 128), RGB(255, 255,   0), RGB(255, 128,  64), RGB(255, 128,   0), RGB(128,  64,   0), RGB(128, 128,   0),
		RGB(128, 128,  64), RGB(  0,  64,   0), RGB(  0, 128,   0), RGB(  0, 255,   0), RGB(128, 255,   0), RGB(128, 255, 128),
		RGB(  0, 255, 128), RGB(  0, 255,  64), RGB(  0, 128, 128), RGB(  0, 128,  64), RGB(  0,  64,  64), RGB(128, 128, 128),
		RGB( 64, 128, 128), RGB(  0,   0, 128), RGB(  0,   0, 255), RGB(  0,  64, 128), RGB(  0, 255, 255), RGB(128, 255, 255),
		RGB(  0, 128, 255), RGB(  0, 128, 192), RGB(128, 128, 255), RGB(  0,   0, 160), RGB(  0,   0,  64), RGB(192, 192, 192),
		RGB( 64,   0,  64), RGB( 64,   0,  64), RGB(128,   0, 128), RGB(128,   0,  64), RGB(128, 128, 192), RGB(255, 128, 192),
		RGB(255, 128, 255), RGB(255,   0, 255), RGB(255,   0, 128), RGB(128,   0, 255), RGB( 64,   0, 128), RGB(255, 255, 255),
	} };
	return items;
}

- (instancetype)initWithColour:(COLORREF)colour
{
	self = [super init];
	if (self)
	{
		_colour = colour;

		// WS_POPUP | WS_BORDER: borderless window + a 1px black outline
		// drawn by the content view's background.
		_panel = [[NppColourPopupPanel alloc]
			initWithContentRect:NSMakeRect(0, 0, kPopupW, kPopupH)
					  styleMask:NSWindowStyleMaskBorderless
						backing:NSBackingStoreBuffered
						  defer:NO];
		_panel.releasedWhenClosed = NO;
		_panel.excludedFromWindowsMenu = YES;
		_panel.hasShadow = YES;
		_panel.backgroundColor = NppNSColorFrom(k3DFACE);

		NSView *content = [[NSView alloc] initWithFrame:NSMakeRect(0, 0, kPopupW, kPopupH)];
		content.wantsLayer = YES;
		content.layer.borderColor = NppNSColorFrom(kBLACK).CGColor;	// WS_BORDER
		content.layer.borderWidth = 1.0;

		// IDC_COLOUR_LIST (rc y 7 → flipped Cocoa y = 170 − 10.5 − 118.5).
		_grid = [[NppColourGridView alloc]
			initWithFrame:NSMakeRect(kGridX, kPopupH - kGridY - kGridH, kGridW, kGridH)];
		__weak NppColourPopup *me = self;
		_grid.onPickIndex = ^(NSInteger index) { [me pickIndex:index]; };
		[content addSubview:_grid];

		// DEFPUSHBUTTON "More Colors..." (rc 30,92,72,14 → default button).
		_moreButton = [[NSButton alloc]
			initWithFrame:NSMakeRect(kBtnX, kPopupH - kBtnY - kBtnH, kBtnW, kBtnH)];
		_moreButton.title = @"More Colors...";
		_moreButton.bezelStyle = NSBezelStyleRounded;
		_moreButton.keyEquivalent = @"\r";	// DEFPUSHBUTTON
		_moreButton.target = self;
		_moreButton.action = @selector(moreColors:);
		[content addSubview:_moreButton];

		_panel.contentView = content;
	}
	return self;
}

- (COLORREF)colour { return _colour; }
- (BOOL)isVisible { return _panel.isVisible; }

- (void)popupBelowRect:(NSRect)controlRect inWindow:(NSWindow *)window
{
	// ColourPicker.cpp:129-137: client rect inflated -2, anchor
	// (left, top + bottom) → screen. The popup's TOP-LEFT lands at the
	// swatch's bottom edge, 2px in from its left.
	const NSPoint winP = NSMakePoint(NSMinX(controlRect) + 2.0, NSMinY(controlRect));
	const NSPoint scrP = [window convertRectToScreen:NSMakeRect(winP.x, winP.y, 0, 0)].origin;
	const NSRect setFrame = NSMakeRect(scrP.x, scrP.y - kPopupH, kPopupW, kPopupH);
	[_panel setFrameOrigin:setFrame.origin];

	// WM_ACTIVATE/WA_INACTIVE destroy (ColourPopup.cpp:263-271).
	[NSNotificationCenter.defaultCenter removeObserver:self
		name:NSWindowDidResignKeyNotification object:_panel];
	[NSNotificationCenter.defaultCenter addObserver:self
		selector:@selector(panelResigned:)
		name:NSWindowDidResignKeyNotification object:_panel];

	[_panel orderFront:nil];
	[_panel makeKeyWindow];
}

- (void)panelResigned:(NSNotification *)note
{
	[self dismiss];
}

- (void)dismiss
{
	if (_panel.isVisible)
		[_panel orderOut:nil];
}

// LBN_SELCHANGE body (ColourPopup.cpp:248-259): read the item data, hide,
// WM_PICKUP_COLOR to the owner.
- (void)pickIndex:(NSInteger)index
{
	const auto &items = [NppColourPopup colorItems];
	if (index < 0 || (size_t)index >= items.size())
		return;
	_colour = items[index];
	[self dismiss];
	if (self.onPick)
		self.onPick(_colour);
}

- (void)moreColors:(id)sender
{
	[self showMoreColours];
}

// IDOK body (ColourPopup.cpp:222-246): display(false) first, then the
// colour chooser with CC_RGBINIT, then WM_PICKUP_COLOR(rgbResult). Tier-3:
// NSColorPanel replaces ChooseColorW (the file-dialog precedent); the
// result is delivered when the panel closes, and only when it changed
// (the Windows Cancel path sends no message). The 16 "Define Custom
// Colour" slots have no NSColorPanel counterpart — the config chapter
// round-trips untouched (documented in NppColourPopup.h).
- (void)showMoreColours
{
	[self dismiss];

	NSColorPanel *panel = [NSColorPanel sharedColorPanel];
	[panel makeKeyAndOrderFront:nil];
	panel.color = NppNSColorFrom(_colour);
	_panelSeed = panel.color;

	panel.delegate = self;	// windowWillClose below (the port is the panel's
				// only delegate — documented adaptation)
}

- (void)windowWillClose:(NSNotification *)notification
{
	if (notification.object != [NSColorPanel sharedColorPanel] || !_panelSeed)
		return;

	NSColor *picked = [NSColorPanel sharedColorPanel].color;
	if (![picked isEqual:_panelSeed])
	{
		_colour = NppCOLORREFFromNS(picked);
		if (self.onPick)
			self.onPick(_colour);
	}
	_panelSeed = nil;
}

@end
