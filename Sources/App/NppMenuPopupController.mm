// NppMenuPopupController.mm — see NppMenuPopupController.h.
//
// Windows menu anatomy reproduced here (Win32 light menu, 96 dpi — measured
// from the live reference at 100% scaling):
//   [glyph col 20][text col][gap 5][accel col, left-aligned][arrow col 13]
//   [right margin 5]   row 17, separator 9, padV 2, 1px #A6A6A6 border,
//   square corners, flat white fill.
// Tracking = TrackPopupMenu semantics: modal loop over the whole menu tree
// (stack of borderless key windows), SM_SUBMENUSHOWDELAY (400 ms) for the
// first child of a row, immediate sibling switch while a submenu is open,
// sticky menus (stay open when the pointer leaves), slide-along on the menu
// bar, arrows/Enter/Esc/type-ahead keyboard model.
//
// Copyright (C)2025 Notepad++ macOS port contributors.
// SPDX-License-Identifier: GPL-3.0-or-later (derivative of Notepad++, GPL-3.0).
#import "NppMenuPopupController.h"

#include <vector>
#include <objc/runtime.h>
#include "NppDpiManager.h"
#include "NppDarkMode.h"	// Phase 55 — the dark menu scheme

// ---------------------------------------------------------------------------
// Palette — single tuning point for the whole renderer. Windows LIGHT menu
// values (the factory scheme), measured pixel-by-pixel from the reference:
// COLOR_MENU #FFFFFF, menu border/separator #A6A6A6, item text + accelerator
// #000000, disabled #808080, selection band (COLOR_HIGHLIGHT) #4F94F3 with
// white text; the menu-bar active title uses the same band.
//
// The DARK scheme is the reference's UAH menu-bar subclass (NppDarkMode.cpp:
// 3991-4009 paintMenuBar fills the bar with getDlgBackgroundBrush();
// 4055-4117 paintMenuBarItems fills MBI_NORMAL/MBI_DISABLED with the same
// brush, MBI_HOT with getHotBackgroundBrush() and MBI_PUSHED with
// getCtrlBackgroundBrush(), and draws the label in getTextColor() /
// getDisabledTextColor()). The dropdown windows themselves are OS-themed on
// Windows (VSCLASS_MENU, NppDarkMode.cpp:4226), whose exact surface is not part
// of the Notepad++ palette; the port keeps them on the same palette entries as
// the bar, which is the Tier-1 mapping recorded in docs/PLATFORM_MAPPING.md.
// autoSubclassWindowMenuBar is wired at WM_CREATE (NppBigSwitch.cpp:273), so
// the bar follows the mode for the whole life of the main window.
// ---------------------------------------------------------------------------
// The reference's GDI colors are untagged device values: whatever Windows
// sets (e.g. COLOR_HIGHLIGHT #4F94F3) is what lands raw in the display
// buffer, which is what a screenshot reads. An sRGB-tagged NSColor gets
// gamut-mapped to the display profile first (measured #4F94F3 -> #5F90E9 in
// the capture), so the palette is authored directly in the display's color
// space — the same pass-through the reference enjoys.
static NSColorSpace *NppDisplayColorSpace(void)
{
	static NSColorSpace *cs;
	static dispatch_once_t once;
	dispatch_once(&once, ^{
		CGColorSpaceRef d = CGDisplayCopyColorSpace(CGMainDisplayID());
		if (d)
		{
			cs = [[NSColorSpace alloc] initWithCGColorSpace:d];
			CGColorSpaceRelease(d);
		}
		if (!cs)
			cs = NSColorSpace.sRGBColorSpace;
	});
	return cs;
}
static NSColor *MpHex3(unsigned r, unsigned g, unsigned b)
{
	const CGFloat c[4] = { r / 255.0, g / 255.0, b / 255.0, 1.0 };
	return [NSColor colorWithColorSpace:NppDisplayColorSpace() components:c count:4];
}
// A palette COLORREF (0x00BBGGRR) in the same display-space pass-through.
static NSColor *MpPalette(COLORREF c)
{
	return MpHex3((c >> 16) & 0xFF, (c >> 8) & 0xFF, c & 0xFF);
}
// Every entry answers the live mode: the strip and the open popups are redrawn
// by refreshDarkModeChrome: (AppDelegate) when the mode changes, and a popup
// that is open across a mode change repaints with the new scheme on its next
// draw pass, exactly like the reference's subclass reading isEnabled() per
// WM_UAHDRAWMENUITEM. The light side stays the plain 0xRRGGBB bytes the Phase-18
// measurements authored (HEXRGB() would swap R and B here).
static NSColor *MpLight(unsigned r, unsigned g, unsigned b, COLORREF dark)
{
	return NppDarkMode::isEnabled() ? MpPalette(dark) : MpHex3(r, g, b);
}
static NSColor *mpBg()       { return MpLight(0xFF, 0xFF, 0xFF, NppDarkMode::getDlgBackgroundColor()); }
static NSColor *mpBorder()   { return MpLight(0xA6, 0xA6, 0xA6, NppDarkMode::getEdgeColor()); }
static NSColor *mpText()     { return MpLight(0x00, 0x00, 0x00, NppDarkMode::getTextColor()); }
static NSColor *mpAccel()    { return MpLight(0x00, 0x00, 0x00, NppDarkMode::getTextColor()); }
static NSColor *mpDisabled() { return MpLight(0x80, 0x80, 0x80, NppDarkMode::getDisabledTextColor()); }
static NSColor *mpBand()     { return MpLight(0x4F, 0x94, 0xF3, NppDarkMode::getHotBackgroundColor()); }
static NSColor *mpSep()      { return MpLight(0xA6, 0xA6, 0xA6, NppDarkMode::getEdgeColor()); }
static NSColor *mpGlyph()    { return MpLight(0x00, 0x00, 0x00, NppDarkMode::getTextColor()); }
static NSColor *mpGlyphDis() { return MpLight(0x80, 0x80, 0x80, NppDarkMode::getDisabledTextColor()); }
// The strip's active title is the MBI_PUSHED state (the port tracks the title
// from mouse-down, i.e. while its menu is open), so it takes the pushed brush.
static NSColor *mpTitleBox() { return MpLight(0x4F, 0x94, 0xF3, NppDarkMode::getCtrlBackgroundColor()); }
static NSColor *mpTitleBoxText() { return MpLight(0xFF, 0xFF, 0xFF, NppDarkMode::getTextColor()); }

// ---------------------------------------------------------------------------
// Metrics — authored at 96 dpi, scaled through the dpiManagerV2 seam.
// ---------------------------------------------------------------------------
static CGFloat MpS(int v) { return (CGFloat)nppDpiManager().scale(v); }
static CGFloat kRowH()     { return MpS(17); }   // menu item height (ref: 34px @2x)
static CGFloat kSepH()     { return MpS(9); }    // separator band (center-to-center 26 - row 17)
static CGFloat kGlyphCol() { return MpS(20); }   // check/icon column = text x (ref: text at x=20)
static CGFloat kGapTA()    { return MpS(5); }    // text col → accelerator col gap (ref: 237-(20+212))
static CGFloat kArrowCol() { return MpS(13); }   // submenu arrow column (gap 8 + glyph 4.5)
static CGFloat kRightMg()  { return MpS(5); }    // right margin (ref: arrow right edge at width-4.5)
static CGFloat kPadV()     { return MpS(2); }    // top/bottom padding
static CGFloat kMinW()     { return MpS(100); }  // Windows menu minimum width
static CGFloat kScrollH()  { return MpS(17); }   // scroll button height
static const NSTimeInterval kSubShowDelay = 0.400;   // SM_SUBMENUSHOWDELAY

// The screen containing a point (fallback: main).
@interface NSScreen (NppMenuPopup)
+ (nullable NSScreen *)nppScreenContainingPoint:(NSPoint)p;
@end
@implementation NSScreen (NppMenuPopup)
+ (NSScreen *)nppScreenContainingPoint:(NSPoint)p
{
	for (NSScreen *s in NSScreen.screens)
		if (NSPointInRect(p, s.frame))
		return s;
	return NSScreen.mainScreen ?: NSScreen.screens.firstObject;
}
@end

// ---------------------------------------------------------------------------
// Popup window — borderless, square, can be key (keyboard model).
// ---------------------------------------------------------------------------
@interface NppMenuPopupWindow : NSWindow
@end
@implementation NppMenuPopupWindow
- (BOOL)canBecomeKeyWindow { return YES; }
@end

// ---------------------------------------------------------------------------
// Row + level models
// ---------------------------------------------------------------------------
@class NppMenuPopupHostView;

@interface NppMenuRow : NSObject
@property (nonatomic, strong) NSMenuItem *item;
@property (nonatomic, assign) NSRect rect;       // level model coords (y from level top)
@property (nonatomic, assign) BOOL separator;
@property (nonatomic, assign) BOOL enabled;
@end
@implementation NppMenuRow
@end

@interface NppMenuLevel : NSObject
@property (nonatomic, strong) NSMenu *menu;
@property (nonatomic, strong) NppMenuPopupWindow *window;
@property (nonatomic, strong) NppMenuPopupHostView *hostView;   // flipped, owner-drawn
@property (nonatomic, copy) NSArray<NppMenuRow *> *rows;
@property (nonatomic, assign) NSInteger hover;           // -1 = none
@property (nonatomic, assign) CGFloat scroll;            // px scrolled from top
@property (nonatomic, assign) CGFloat totalH;            // content height
@property (nonatomic, assign) CGFloat visH;              // window height
@property (nonatomic, assign) CGFloat accelX;            // accelerator column left edge (Windows column model)
@property (nonatomic, strong, nullable) NppMenuLevel *child;
@end
@implementation NppMenuLevel
- (instancetype)init { self = [super init]; if (self) { _hover = -1; } return self; }
@end

// Forwarding view: draws through the controller (the single owner of state).
@interface NppMenuPopupController ()
- (void)drawLevel:(NSInteger)i;
@end

@interface NppMenuPopupHostView : NSView
@property (nonatomic, weak) id owner;       // NppMenuPopupController
@property (nonatomic, assign) NSInteger levelIndex;
@end
@implementation NppMenuPopupHostView
- (BOOL)isFlipped { return YES; }
- (void)drawRect:(NSRect)dirtyRect { [(NppMenuPopupController *)self.owner drawLevel:self.levelIndex]; }
@end

// ---------------------------------------------------------------------------
// Controller
// ---------------------------------------------------------------------------
@interface NppMenuPopupController ()
{
	NSMutableArray<NppMenuLevel *> *_levels;      // stack; 0 = root
	NSArray<NSValue *> *_titleRects;              // screen rects (menu-bar mode)
	NSInteger _activeTitle;
	NSWindow *_parent;
	BOOL _done;
	NSInteger _slideOut;
	NSPoint _lastMouse;
	BOOL _sawHover;                               // pointer entered a popup at least once
	BOOL _openFromRightDown;                      // context-menu first rightUp ignored
	NSDate *_subDeadline;                         // pending submenu open
	NppMenuLevel *_subDeadlineLevel;
	NppMenuRow *_subDeadlineRow;
	NSMenuItem *_pendingExecItem;                 // chosen row, dispatched after teardown
	NSTimeInterval _frontAt;                      // last frontmost-app poll (see -_frontmostIsUs)
	BOOL _frontIsUs;                              // its cached answer
}
@end

@implementation NppMenuPopupController

+ (NSColor *)colorBackground { return mpBg(); }
+ (NSColor *)colorBorder     { return mpBorder(); }
+ (NSColor *)colorText       { return mpText(); }
+ (NSColor *)colorAccelerator{ return mpAccel(); }
+ (NSColor *)colorDisabled   { return mpDisabled(); }
+ (NSColor *)colorHoverBand  { return mpBand(); }
+ (NSColor *)colorSeparator  { return mpSep(); }
+ (NSColor *)colorGlyph      { return mpGlyph(); }
+ (NSColor *)colorGlyphDisabled { return mpGlyphDis(); }
+ (NSColor *)colorTitleBox   { return mpTitleBox(); }
+ (NSColor *)colorTitleBoxText { return mpTitleBoxText(); }

+ (NSFont *)menuFont { return [NSFont systemFontOfSize:12]; }   // Segoe UI 9pt = 12 px em @96 dpi

// ---------------------------------------------------------------------------
// Mnemonics — the '&' access-key underline the reference draws on every label
// that carries an unescaped '&' (positions from the generated NppMenuMnemonics
// table; the port's titles keep the marker stripped, Windows-display form).
// ---------------------------------------------------------------------------
static const void *kNppMnemonicKey = &kNppMnemonicKey;

void NppMenuItemSetMnemonic(NSMenuItem *item, NSInteger index)
{
	objc_setAssociatedObject(item, kNppMnemonicKey, @(index), OBJC_ASSOCIATION_RETAIN_NONATOMIC);
}

NSInteger NppMenuItemMnemonic(NSMenuItem *item)
{
	NSNumber *n = objc_getAssociatedObject(item, kNppMnemonicKey);
	return n ? n.integerValue : -1;
}

+ (NSAttributedString *)mnemonicString:(NSString *)title
                                 index:(NSInteger)index
                                  font:(NSFont *)font
                                 color:(NSColor *)color
{
	NSDictionary *attrs = @{
		NSFontAttributeName : font,
		NSForegroundColorAttributeName : color,
	};
	NSMutableAttributedString *s = [[NSMutableAttributedString alloc] initWithString:title
	                                                                      attributes:attrs];
	// Windows draws the underline under the access-key character only.
	if (index >= 0 && (NSUInteger)index < title.length)
		[s addAttribute:NSUnderlineStyleAttributeName value:@(NSUnderlineStyleSingle)
		                  range:NSMakeRange((NSUInteger)index, 1)];
	return s;
}

// ---------------------------------------------------------------------------
// Windows accelerator formatting (the port maps Windows Ctrl→⌘ / Alt→⌥, so
// the display side maps back: ⌘/⌃ → "Ctrl", ⌥ → "Alt", ⌥… order Ctrl+Alt+
// Shift+Key, as the reference .rc strings spell them).
// ---------------------------------------------------------------------------
+ (NSString *)windowsAcceleratorForItem:(NSMenuItem *)item
{
	unichar key = 0;
	if (item.keyEquivalent.length == 0)
		return @"";
	key = [item.keyEquivalent characterAtIndex:0];
	if (key == 0)
		return @"";

	// Non-printable function keys (AppKit private-use range).
	NSString *keyName = nil;
	switch (key)
	{
		case NSLeftArrowFunctionKey:  keyName = @"Left";   break;
		case NSRightArrowFunctionKey: keyName = @"Right";  break;
		case NSUpArrowFunctionKey:    keyName = @"Up";     break;
		case NSDownArrowFunctionKey:  keyName = @"Down";   break;
		case NSHomeFunctionKey:       keyName = @"Home";   break;
		case NSEndFunctionKey:        keyName = @"End";    break;
		case NSPageUpFunctionKey:     keyName = @"PgUp";   break;
		case NSPageDownFunctionKey:   keyName = @"PgDn";   break;
		case NSDeleteFunctionKey:     keyName = @"Del";    break;
		case NSBackspaceCharacter:    keyName = @"BkS";    break;
		case 27:  keyName = @"Esc";   break;
		case 9:   keyName = @"Tab";   break;
		case 32:  keyName = @"Space"; break;
		default: break;
	}
	if (!keyName && key >= 0xF704 && key <= 0xF722)   // F1..F31 (F1 = 0xF704)
		keyName = [NSString stringWithFormat:@"F%u", key - 0xF704 + 1];
	if (!keyName)
	{
		if (key < 128)
			keyName = [[[NSString stringWithFormat:@"%C", key] uppercaseString]
			           stringByReplacingOccurrencesOfString:@" " withString:@"Space"];
		else
			return @"";
	}

	const NSEventModifierFlags m = item.keyEquivalentModifierMask;
	NSMutableString *s = [NSMutableString string];
	if (m & (NSEventModifierFlagCommand | NSEventModifierFlagControl))
		[s appendString:@"Ctrl+"];
	if (m & NSEventModifierFlagOption)
		[s appendString:@"Alt+"];
	if (m & NSEventModifierFlagShift)
		[s appendString:@"Shift+"];
	[s appendString:keyName];
	return s;
}

+ (NSArray<NSDictionary *> *)describeMenu:(NSMenu *)menu
{
	[menu update];
	NSMutableArray *out = [NSMutableArray array];
	for (NSMenuItem *it in menu.itemArray)
	{
		if (it.isHidden)
			continue;
		[out addObject:@{
			@"title": it.isSeparatorItem ? @"" : it.title,
			@"separator": @(it.isSeparatorItem),
			@"enabled": @(it.isEnabled),
			@"submenu": @(it.submenu != nil),
			@"accel": [self windowsAcceleratorForItem:it],
			@"checked": @(it.state == NSControlStateValueOn),
			@"mnemonic": @(NppMenuItemMnemonic(it)),
		}];
	}
	return out;
}

// ---------------------------------------------------------------------------
// Public entry points
// ---------------------------------------------------------------------------
+ (NppMenuPopupResult)trackMenu:(NSMenu *)menu
                     atScreenTop:(NSPoint)topLeft
                    parentWindow:(NSWindow *)parentWindow
              menuBarTitleRects:(NSArray<NSValue *> *)menuBarTitleRects
               activeTitleIndex:(NSInteger)activeTitleIndex
                    slideToTitle:(NSInteger *)slideOut
{
	NppMenuPopupController *ctl = [[NppMenuPopupController alloc] init];
	const NppMenuPopupResult r = [ctl _trackMenu:menu atScreenTop:topLeft
	                                parentWindow:parentWindow
	                               titleRects:menuBarTitleRects activeTitle:activeTitleIndex];
	if (slideOut)
		*slideOut = ctl->_slideOut;
	return r;
}

+ (void)trackContextMenu:(NSMenu *)menu inWindow:(NSWindow *)parentWindow
{
	// TrackPopupMenu at the cursor: the popup's top-left lands on the pointer.
	NppMenuPopupController *ctl = [[NppMenuPopupController alloc] init];
	[ctl _trackMenu:menu atScreenTop:[NSEvent mouseLocation]
	       parentWindow:parentWindow titleRects:nil activeTitle:NSNotFound];
}

- (instancetype)init
{
	self = [super init];
	if (self)
	{
		_levels = [NSMutableArray array];
		_slideOut = NSNotFound;
	}
	return self;
}

- (NppMenuPopupResult)_trackMenu:(NSMenu *)menu
                      atScreenTop:(NSPoint)topLeft
                     parentWindow:(NSWindow *)parent
                        titleRects:(NSArray<NSValue *> *)titleRects
                       activeTitle:(NSInteger)activeTitle
{
	if (!menu)
		return NppMenuPopupClosed;
	_parent = parent;
	_titleRects = titleRects;
	_activeTitle = activeTitle;

	// The opening event is a mouse-down already consumed by the caller.
	_openFromRightDown = NSApp.currentEvent.type == NSEventTypeRightMouseDown;

	NppMenuLevel *root = [self _buildLevel:menu anchoredTop:topLeft];
	[root.window makeKeyAndOrderFront:nil];
	[_levels addObject:root];

	// QA seam (build_and_screenshot.sh): auto-open one submenu of the ROOT
	// level so the tool can capture the two-level layout without a pointer.
	NSString *qaRow = NSProcessInfo.processInfo.environment[@"NPP_QA_MENU_ROW"];
	if (qaRow != nil)
	{
		const NSInteger r = qaRow.integerValue;
		if (r >= 0 && r < (NSInteger)root.rows.count && root.rows[(NSUInteger)r].item.submenu)
		{
			[root.window display];
			[self _openChildOfLevel:root row:root.rows[(NSUInteger)r]];
		}
	}
	[self _showLevel:0];
	[self _qaDumpLevel:root];

	[self _runLoop];

	for (NppMenuLevel *l in _levels)
		[l.window orderOut:nil];
	[_levels removeAllObjects];
	if (_parent)
		[_parent makeKeyAndOrderFront:nil];
	// The chosen row's command runs here, after the parent is back on top, and
	// not at the moment of selection inside -execute:. The order is the whole
	// point: an action that opens a window (About, Preferences, Find, Run)
	// would otherwise have that window ordered behind the main one by the
	// restore just above — makeKeyAndOrderFront: raises the frame above
	// whatever the action had just spawned, which is exactly the defect the
	// user reported on 2026-12-12 ("every window spawns behind the main
	// application window"). Restoring first and executing second makes the
	// menu path spawn a dialog where the toolbar and key-equivalent paths
	// already spawn it: in front.
	if (_pendingExecItem.action)
		[NSApp sendAction:_pendingExecItem.action to:_pendingExecItem.target
		            from:_pendingExecItem];
	_pendingExecItem = nil;
	return _slideOut != NSNotFound ? NppMenuPopupSlide : NppMenuPopupClosed;
}

// ---------------------------------------------------------------------------
// Level construction — measure the live NSMenu, build the window.
// ---------------------------------------------------------------------------
- (NppMenuLevel *)_buildLevel:(NSMenu *)menu anchoredTop:(NSPoint)topLeft
{
	// AppKit's -[NSMenu update] only asks the delegate when the menu is
	// on-screen/validating; for our owner-drawn (always closed) popups the
	// model refresh is invoked explicitly — the Windows WM_INITMENUPOPUP
	// equivalent (dynamicCheckMenuAndTB + LastRecentFileList::updateMenu
	// ran on every popup open). validateMenuItem: enablement still rides
	// the standard update pass below.
	if ([menu.delegate respondsToSelector:@selector(menuNeedsUpdate:)])
		[menu.delegate menuNeedsUpdate:menu];
	[menu update];   // validateMenuItem: enablement

	NSMutableArray<NppMenuRow *> *rows = [NSMutableArray array];
	CGFloat textW = 0, accelW = 0;
	BOOL hasSub = NO;
	for (NSMenuItem *it in menu.itemArray)
	{
		if (it.isHidden)
			continue;
		NppMenuRow *row = [[NppMenuRow alloc] init];
		row.item = it;
		row.separator = it.isSeparatorItem;
		row.enabled = row.separator ? NO : it.isEnabled;
		[rows addObject:row];
		if (row.separator)
			continue;
		const NSSize ts = [it.title sizeWithAttributes:@{ NSFontAttributeName : [NppMenuPopupController menuFont] }];
		textW = MAX(textW, ts.width);
		const NSString *acc = [NppMenuPopupController windowsAcceleratorForItem:it];
		if (acc.length)
		{
			const NSSize as = [acc sizeWithAttributes:@{ NSFontAttributeName : [NppMenuPopupController menuFont] }];
			accelW = MAX(accelW, as.width);
		}
		if (it.submenu)
			hasSub = YES;
	}

	CGFloat w = kGlyphCol() + ceil(textW) + (accelW > 0 ? kGapTA() + ceil(accelW) : 0)
	          + (hasSub ? kArrowCol() : 0) + kRightMg();
	w = MAX(w, kMinW());

	CGFloat y = kPadV();
	for (NppMenuRow *row in rows)
	{
		const CGFloat h = row.separator ? kSepH() : kRowH();
		row.rect = NSMakeRect(0, y, w, h);
		y += h;
	}
	const CGFloat totalH = y + kPadV();

	// Fit to the screen of the anchor; overflow → scroll buttons.
	NSScreen *scr = [NSScreen nppScreenContainingPoint:topLeft];
	const NSRect vf = scr.visibleFrame;
	const CGFloat maxH = NSHeight(vf) - MpS(8);
	CGFloat visH = totalH;
	const BOOL needsScroll = totalH > maxH;
	if (needsScroll)
		visH = maxH;

	// Position: clamp horizontally; vertical clamp keeps the top visible.
	CGFloat x = topLeft.x;
	if (x + w > NSMaxX(vf))
		x = NSMaxX(vf) - w;
	if (x < NSMinX(vf))
		x = NSMinX(vf);
	CGFloat top = MIN(topLeft.y, NSMaxY(vf));

	NppMenuPopupWindow *win = [[NppMenuPopupWindow alloc]
		initWithContentRect:NSMakeRect(x, top - visH, w, visH)
		          styleMask:NSWindowStyleMaskBorderless
		            backing:NSBackingStoreBuffered
		              defer:NO];
	win.releasedWhenClosed = NO;
	win.hasShadow = YES;
	win.level = NSPopUpMenuWindowLevel;
	win.backgroundColor = [NSColor clearColor];
	win.opaque = NO;

	NppMenuPopupHostView *view = [[NppMenuPopupHostView alloc]
		initWithFrame:NSMakeRect(0, 0, w, visH)];
	view.owner = self;
	[win setContentView:view];

	NppMenuLevel *lvl = [[NppMenuLevel alloc] init];
	lvl.menu = menu;
	lvl.window = win;
	lvl.hostView = view;
	lvl.rows = rows;
	lvl.totalH = totalH;
	lvl.visH = visH;
	// Windows aligns the accelerator column to one fixed left edge (measured:
	// every accel in the File menu starts at x=237 = gutter 20 + text column
	// 212 + gap 5), not right-aligned per row.
	lvl.accelX = kGlyphCol() + ceil(textW) + kGapTA();
	view.levelIndex = _levels.count;
	return lvl;
}

- (void)_showLevel:(NSInteger)i
{
	// Synchronous redraw: the tracking loop runs outside the normal run-loop
	// draw cycle, so flush the level window immediately.
	NppMenuLevel *l = _levels[(NSUInteger)i];
	l.hostView.needsDisplay = YES;
	[l.window display];
}

- (void)_showAll
{
	for (NSUInteger i = 0; i < _levels.count; ++i)
		[self _showLevel:(NSInteger)i];
}

// QA dump (qa/phase95): the rows a level actually built, in the coordinate space a
// pointer is posted in. The harness that walks the owner's submenu road has to aim
// at a row the port really made, not at its own idea of where a row is: this layout
// is kPadV + kRowH over the live menu's items with kSepH bands where the menu has
// separators, and the Language menu mixes separators in early — so a harness that
// assumed "row n sits at 2 + 17n" would be clicking a picture of the menu, which is
// exactly the mistake that made an earlier version of this harness measure a submenu
// that was not there.
//
// Cocoa's screen space has its origin at the bottom-left of the display the menu bar
// is on; CGEvent posting and the window server's kCGWindowBounds use the top-left of
// that same display. Both are printed, the flip is against its height, and the row
// rect is the window's x with the row's model y minus the level's scroll.
- (void)_qaDumpLevel:(NppMenuLevel *)lvl
{
	if (NSProcessInfo.processInfo.environment[@"NPP_QA_POPUP_DUMP"] == nil)
		return;
	const NSRect f = lvl.window.frame;
	const CGFloat tall = NSScreen.screens.firstObject.frame.size.height;
	NSLog(@"p95lvl: x=%.1f y=%.1f w=%.1f h=%.1f cg-x=%.1f cg-y=%.1f cg-right=%.1f "
	      @"cg-bottom=%.1f scroll=%.1f rows=%ld",
	      f.origin.x, f.origin.y, f.size.width, f.size.height,
	      f.origin.x, tall - NSMaxY(f), NSMaxX(f), tall - f.origin.y,
	      lvl.scroll, (long)lvl.rows.count);
	for (NSUInteger i = 0; i < lvl.rows.count; ++i)
	{
		const NppMenuRow *r = lvl.rows[i];
		const NSRect rc = NSMakeRect(NSMinX(f), NSMaxY(f) - (NSMaxY(r.rect) - lvl.scroll),
		                             NSWidth(r.rect), NSHeight(r.rect));
		const BOOL vis = NSMaxY(r.rect) > lvl.scroll
		              && r.rect.origin.y < lvl.scroll + lvl.visH;
		NSLog(@"p95row: index=%lu sub=%d enabled=%d sep=%d visible=%d cg-x=%.1f cg-y=%.1f "
		      @"cg-right=%.1f cg-bottom=%.1f title=%@",
		      (unsigned long)i, (int)(r.item.submenu != nil), (int)r.enabled,
		      (int)r.separator, (int)vis,
		      rc.origin.x, tall - NSMaxY(rc), NSMaxX(rc), tall - rc.origin.y,
		      r.item.title);
	}
}

// Child level of a submenu row: right edge of the parent, top aligned with
// the row; flips left when the right side is too narrow.
- (void)_openChildOfLevel:(NppMenuLevel *)parent row:(NppMenuRow *)row
{
	if (!row.item.submenu)
		return;
	[self _closeChildOf:parent];

	const NSRect pf = parent.window.frame;
	const CGFloat rowTopWin = NSMaxY(pf) - (row.rect.origin.y - parent.scroll);
	NppMenuLevel *child = [self _buildLevel:row.item.submenu anchoredTop:NSMakePoint(NSMinX(pf), rowTopWin)];

	// Re-anchor at the parent edge (buildLevel only clamped to the screen).
	const NSRect vf = [NSScreen nppScreenContainingPoint:NSMakePoint(NSMidX(pf), NSMidY(pf))].visibleFrame;
	const CGFloat cw = NSWidth(child.window.frame);
	const CGFloat ch = NSHeight(child.window.frame);
	CGFloat x = NSMaxX(pf);
	if (x + cw > NSMaxX(vf))
		x = NSMinX(pf) - cw;
	CGFloat y = MIN(rowTopWin, NSMaxY(vf)) - ch;
	if (y < NSMinY(vf))
		y = NSMinY(vf);
	[child.window setFrameOrigin:NSMakePoint(x, y)];

	child.hostView.levelIndex = (NSInteger)_levels.count;
	[_levels addObject:child];
	parent.child = child;
	[child.window makeKeyAndOrderFront:nil];
	[self _showLevel:(NSInteger)_levels.count - 1];
	[self _qaDumpLevel:child];
}

- (void)_closeChildOf:(NppMenuLevel *)lvl
{
	if (!lvl.child)
		return;
	[self _closeLevelsDeeperThan:lvl];
	lvl.child = nil;
}

- (void)_closeLevelsDeeperThan:(NppMenuLevel *)lvl
{
	// Remove + hide every level after `lvl` in the stack.
	NSUInteger keep = [_levels indexOfObject:lvl] + 1;
	while (_levels.count > keep)
	{
		NppMenuLevel *l = _levels.lastObject;
		[l.window orderOut:nil];
		[_levels removeLastObject];
	}
}

- (void)_trimToLevel:(NSInteger)i
{
	[self _trimToLevel:i keepingRowChild:NO];
}

// Drop every level deeper than `i`, keeping the child of `i`'s hovered row when
// asked. The two callers differ in exactly the way the user's report of
// 2026-12-14 turned out to be about:
//
//   A press in a shallower level, and Left on the keyboard, are Windows' own
//   "go back one" actions: the submenu the pointer/keyboard is leaving goes
//   away, whatever row it lands on. That is the plain -trimToLevel:.
//
//   A HOVER inside the parent is not a "go back" action. Windows tears a submenu
//   down when the pointer is on a DIFFERENT row, never merely because the pointer
//   is inside the parent window — and the rule for the row is -setHoverInLevel:at:
//   already owns. Trimming on window containment pre-empts it: the submenu the
//   pointer was on its way to vanished on the first pixel of that move, and since
//   the row had not changed, -setHoverInLevel:at: returned early and never
//   re-armed the open, so it could not come back without leaving the row and
//   returning to it. Measured (qa/phase95): with the trim on containment, a 1 px
//   move inside the parent took the submenu off the screen; standing still, the
//   same submenu stayed up for as long as the pointer rested, which is the two
//   halves of what the owner described.
- (void)_trimToLevel:(NSInteger)i keepingRowChild:(BOOL)keepRowChild
{
	NppMenuLevel *lvl = _levels[(NSUInteger)i];
	// The child belongs to the hovered row when the row's own submenu is the menu
	// that child was built from — which is what -openChildOfLevel:row: stored.
	NppMenuLevel *keep = nil;
	if (keepRowChild && lvl.child != nil && lvl.hover >= 0
	    && (NSUInteger)lvl.hover < lvl.rows.count
	    && lvl.rows[(NSUInteger)lvl.hover].item.submenu == lvl.child.menu)
		keep = lvl.child;

	const NSInteger keepIdx = keep != nil ? (NSInteger)[_levels indexOfObject:keep] : i;
	while ((NSInteger)_levels.count > keepIdx + 1)
	{
		NppMenuLevel *l = _levels.lastObject;
		[l.window orderOut:nil];
		[_levels removeLastObject];
	}
	// Whichever level the cut was made under stops owning a child that is no
	// longer in the stack.
	NppMenuLevel *cut = keep != nil ? keep : lvl;
	cut.child = nil;
	[self _showLevel:i];
}

// ---------------------------------------------------------------------------
// Modal tracking loop (polling — the NppDockGripper precedent; no reliance
// on tracking areas / timers / monitors).
// ---------------------------------------------------------------------------
- (void)_runLoop
{
	_done = NO;
	_lastMouse = [NSEvent mouseLocation];
	_frontAt = 0;
	_frontIsUs = YES;
	const NSEventMask mask = NSEventMaskLeftMouseDown | NSEventMaskRightMouseDown
	                       | NSEventMaskLeftMouseUp | NSEventMaskRightMouseUp
	                       | NSEventMaskKeyDown | NSEventMaskScrollWheel;

	while (!_done)
	{
		NSEvent *ev = [NSApp nextEventMatchingMask:mask
		                                 untilDate:[NSDate dateWithTimeIntervalSinceNow:0.016]
		                                    inMode:NSDefaultRunLoopMode
		                                   dequeue:YES];
		if (ev)
			[self _handleEvent:ev];

		const NSPoint p = [NSEvent mouseLocation];
		if (p.x != _lastMouse.x || p.y != _lastMouse.y)
		{
			[self _hoverAt:p];
			_lastMouse = p;
		}
		[self _checkDeadline];

		// Another app in front — the menu goes away, the way Windows' track menu
		// is cancelled by the system when focus leaves it. The NSApp.isActive
		// check that used to sit here never fired: inside this modal loop
		// AppKit's activation bookkeeping is starved (isActive stayed YES and
		// the DidResignActive notification never posted while another app took
		// the front — measured 2026-12-25). -_frontmostIsUs asks the question
		// of the workspace instead, which answers live.
		if (!NSApp.isActive || ![self _frontmostIsUs])
			[self _closeAll];
	}
}

// Is Textoryx the frontmost application right now? NSApp.isActive is not a
// usable answer inside the tracking loop: see the check in -_runLoop. The
// workspace query is a live read, so it is the signal that moves; it is a
// cross-process read, so it is asked ~10x a second, not every pass of a loop
// that spins ~60x. Compared by pid, not bundle identifier, so a second running
// instance of the port is "another application" here too, the way Windows sees
// it. A nil answer (no front application yet) is not evidence against us, so it
// keeps the menu open rather than closing on a gap.
- (BOOL)_frontmostIsUs
{
	NSTimeInterval now = [NSDate timeIntervalSinceReferenceDate];
	if (now - _frontAt < 0.1)
		return _frontIsUs;
	_frontAt = now;
	NSRunningApplication *front = [NSWorkspace sharedWorkspace].frontmostApplication;
	if (front == nil)
		return YES;
	_frontIsUs = front.processIdentifier == [NSProcessInfo processInfo].processIdentifier;
	return _frontIsUs;
}

- (void)_checkDeadline
{
	if (!_subDeadline)
		return;
	if ([[NSDate date] compare:_subDeadline] == NSOrderedAscending)
		return;
	NppMenuLevel *lvl = _subDeadlineLevel;
	NppMenuRow *row = _subDeadlineRow;
	_subDeadline = nil;
	// Open only if the pointer is still on the row.
	if (lvl && row && lvl.hover >= 0 && lvl.rows[(NSUInteger)lvl.hover] == row)
		[self _openChildOfLevel:lvl row:row];
}

// ---------------------------------------------------------------------------
// Hover / slide / submenu state machine
// ---------------------------------------------------------------------------
- (void)_hoverAt:(NSPoint)p
{
	for (NSInteger i = (NSInteger)_levels.count - 1; i >= 0; --i)
	{
		if (NSPointInRect(p, _levels[(NSUInteger)i].window.frame))
		{
			// Being inside the parent is not a reason to close the submenu it is
			// showing: see -trimToLevel:keepingRowChild:. The row decides.
			if (i < (NSInteger)_levels.count - 1)
				[self _trimToLevel:i keepingRowChild:YES];
			_sawHover = YES;
			[self _setHoverInLevel:(NSInteger)i at:p];
			return;
		}
	}

	// Outside every popup: slide-along when a neighbour title is hovered.
	if (_titleRects.count)
	{
		for (NSUInteger j = 0; j < _titleRects.count; ++j)
		{
			if ((NSInteger)j == _activeTitle)
				continue;
			if (NSPointInRect(p, _titleRects[j].rectValue))
			{
				_slideOut = (NSInteger)j;
				_done = YES;
				return;
			}
		}
	}
	// Elsewhere: sticky — the menu stays open (Windows behaviour).
}

- (void)_setHoverInLevel:(NSInteger)i at:(NSPoint)p
{
	NppMenuLevel *lvl = _levels[(NSUInteger)i];
	const CGFloat y = NSMaxY(lvl.window.frame) - p.y + lvl.scroll;   // model coords
	NSInteger idx = -1;
	for (NSUInteger k = 0; k < lvl.rows.count; ++k)
	{
		if (y >= lvl.rows[k].rect.origin.y && y < NSMaxY(lvl.rows[k].rect))
		{
			idx = (NSInteger)k;
			break;
		}
	}
	if (idx == lvl.hover)
		return;

	const BOOL hadChild = lvl.child != nil;
	const NSInteger old = lvl.hover;
	lvl.hover = idx;
	if (old >= 0 && old != idx && lvl.child)
	{
		// Moving off a submenu row closes its child (immediate).
		NppMenuRow *row = lvl.rows[(NSUInteger)idx];
		if (!row || row.separator || !row.item.submenu)
			[self _closeChildOf:lvl];
	}
	_subDeadline = nil;

	if (idx >= 0)
	{
		NppMenuRow *row = lvl.rows[(NSUInteger)idx];
		if (!row.separator && row.item.submenu && row.enabled)
		{
			if (hadChild)
				[self _openChildOfLevel:lvl row:row];       // sibling switch: immediate
			else
			{
				_subDeadline = [NSDate dateWithTimeIntervalSinceNow:kSubShowDelay];
				_subDeadlineLevel = lvl;
				_subDeadlineRow = row;
			}
		}
	}
	[self _showLevel:i];
}

// ---------------------------------------------------------------------------
// Event handling
// ---------------------------------------------------------------------------
- (void)_handleEvent:(NSEvent *)ev
{
	switch (ev.type)
	{
		case NSEventTypeLeftMouseDown:  [self _mouseDown:[NSEvent mouseLocation] right:NO];  break;
		case NSEventTypeRightMouseDown: [self _mouseDown:[NSEvent mouseLocation] right:YES];  break;
		case NSEventTypeLeftMouseUp:    [self _mouseUp:[NSEvent mouseLocation]];              break;
		case NSEventTypeRightMouseUp:
			if (_openFromRightDown && !_sawHover)   // the opening right-click's release
				_openFromRightDown = NO;
			else
				[self _mouseDown:[NSEvent mouseLocation] right:YES];
			break;
		case NSEventTypeScrollWheel:    [self _scroll:ev];                                    break;
		case NSEventTypeKeyDown:        [self _keyDown:ev];                                   break;
		default: break;
	}
}

- (NSInteger)_levelIndexAt:(NSPoint)p
{
	for (NSInteger i = (NSInteger)_levels.count - 1; i >= 0; --i)
		if (NSPointInRect(p, _levels[(NSUInteger)i].window.frame))
			return i;
	return -1;
}

- (void)_mouseDown:(NSPoint)p right:(BOOL)right
{
	if (right)
	{
		[self _closeAll];
		return;
	}

	const NSInteger i = [self _levelIndexAt:p];
	if (i >= 0)
	{
		NppMenuLevel *lvl = _levels[(NSUInteger)i];
		if (i < (NSInteger)_levels.count - 1)
		{
			[self _trimToLevel:i];
		}
		const CGFloat y = NSMaxY(lvl.window.frame) - p.y + lvl.scroll;

		// scroll buttons
		if (lvl.totalH > lvl.visH)
		{
			if (y < lvl.scroll + kScrollH())          // top button zone
			{
				[self _scrollLevel:lvl by:-kRowH() * 3];
				return;
			}
			if (y > lvl.scroll + lvl.visH - kScrollH())
			{
				[self _scrollLevel:lvl by:kRowH() * 3];
				return;
			}
		}

		for (NppMenuRow *row in lvl.rows)
		{
			if (y < row.rect.origin.y || y >= NSMaxY(row.rect))
				continue;
			_sawHover = YES;
			lvl.hover = (NSInteger)[lvl.rows indexOfObject:row];
			[self _showLevel:i];
			if (row.separator || !row.enabled)
				return;                                  // Windows: click does nothing
			if (row.item.submenu)
			{
				[self _openChildOfLevel:lvl row:row];   // re-open is idempotent
				return;
			}
			[self _execute:row];
			return;
		}
		return;   // inside the popup but not on a row — keep open
	}

	// Outside every popup:
	if (_titleRects.count)
	{
		for (NSUInteger j = 0; j < _titleRects.count; ++j)
		{
			if (!NSPointInRect(p, _titleRects[j].rectValue))
				continue;
			if ((NSInteger)j == _activeTitle)
				[self _closeAll];          // click the active title closes the menu
			else
			{
				_slideOut = (NSInteger)j;  // click a neighbour title slides
				_done = YES;
			}
			return;
		}
	}
	[self _closeAll];   // click outside dismisses (the click is consumed)
}

- (void)_mouseUp:(NSPoint)p
{
	// Sticky-open semantics: release right after the opening press.
	if (!_sawHover)
	{
		if (_titleRects.count && NSPointInRect(p, _titleRects[(NSUInteger)_activeTitle].rectValue))
			return;                       // click-to-open: the menu stays (Windows)
		if (_titleRects.count)
		{
			const NSInteger i = [self _levelIndexAt:p];
			if (i >= 0)
			{
				// released over the freshly opened menu (dragged down) — select
				_sawHover = YES;
				[self _mouseDown:p right:NO];
				return;
			}
			[self _closeAll];
			return;
		}
		// context menu: release over an item selects it
		const NSInteger i = [self _levelIndexAt:p];
		if (i >= 0)
		{
			_sawHover = YES;
			[self _mouseDown:p right:NO];
			return;
		}
		return;   // release outside a context menu — Windows keeps it open
	}

	const NSInteger i = [self _levelIndexAt:p];
	if (i >= 0)
	{
		[self _mouseDown:p right:NO];     // same hit handling as press
		return;
	}
	if (_titleRects.count && NSPointInRect(p, _titleRects[(NSUInteger)_activeTitle].rectValue))
		return;                           // released back on the title — sticky
	// released outside: sticky menus keep open (Windows). Only presses close.
}

- (void)_scroll:(NSEvent *)ev
{
	const NSInteger i = [self _levelIndexAt:[NSEvent mouseLocation]];
	if (i < 0)
		return;
	[self _scrollLevel:_levels[(NSUInteger)i] by:ev.scrollingDeltaY];
}

- (void)_scrollLevel:(NppMenuLevel *)lvl by:(CGFloat)dy
{
	const CGFloat maxScroll = MAX(0, lvl.totalH - lvl.visH);
	const CGFloat n = MIN(maxScroll, MAX(0, lvl.scroll - dy));
	if (n == lvl.scroll)
		return;
	lvl.scroll = n;
	if (lvl.hover >= 0)
	{
		const NppMenuRow *r = lvl.rows[(NSUInteger)lvl.hover];
		if (r.rect.origin.y < lvl.scroll || NSMaxY(r.rect) > lvl.scroll + lvl.visH)
			lvl.hover = -1;
	}
	[self _showLevel:(NSInteger)[_levels indexOfObject:lvl]];
}

// ---------------------------------------------------------------------------
// Keyboard model (arrows / Enter / Esc / type-ahead)
// ---------------------------------------------------------------------------
- (void)_keyDown:(NSEvent *)ev
{
	NppMenuLevel *lvl = _levels.lastObject;
	const unichar c = ev.charactersIgnoringModifiers.length ? [ev.charactersIgnoringModifiers characterAtIndex:0] : 0;

	if (c == 0x1B)   // Esc
	{
		[self _closeAll];
		return;
	}
	if (c == NSLeftArrowFunctionKey)   // Left
	{
		if (_levels.count > 1)
		{
			[self _trimToLevel:(NSInteger)_levels.count - 2];
			[((NppMenuLevel *)_levels[_levels.count - 1]).window makeKeyAndOrderFront:nil];
		}
		else if (_titleRects.count && _activeTitle > 0)
		{
			_slideOut = _activeTitle - 1;
			_done = YES;
		}
		return;
	}
	if (c == NSRightArrowFunctionKey)  // Right
	{
		if (lvl.hover >= 0)
		{
			NppMenuRow *row = lvl.rows[(NSUInteger)lvl.hover];
			if (row.item.submenu && row.enabled)
			{
				[self _openChildOfLevel:lvl row:row];
				return;
			}
		}
		if (_levels.count == 1 && _titleRects.count && _activeTitle + 1 < (NSInteger)_titleRects.count)
		{
			_slideOut = _activeTitle + 1;
			_done = YES;
		}
		return;
	}
	if (c == NSUpArrowFunctionKey) { [self _moveHover:-1]; return; }
	if (c == NSDownArrowFunctionKey) { [self _moveHover:1]; return; }
	if (c == 0x0D || c == ' ')          // Enter / space
	{
		if (lvl.hover >= 0)
		{
			NppMenuRow *row = lvl.rows[(NSUInteger)lvl.hover];
			if (!row.separator && row.enabled)
			{
				if (row.item.submenu)
					[self _openChildOfLevel:lvl row:row];
				else
					[self _execute:row];
			}
		}
		return;
	}

	// Type-ahead: Windows matches the typed character against each item's
	// mnemonic (underlined) character; items without one fall back to their
	// first character (the dynamic lists — recent files, Window entries —
	// carry the BuildMenuFileName "&" prefix, which the port stores as
	// mnemonic 0).
	if (c >= 32 && c < 127)
	{
		NSMutableArray<NppMenuRow *> *matches = [NSMutableArray array];
		for (NppMenuRow *row in lvl.rows)
		{
			if (row.separator || !row.enabled)
				continue;
			const NSString *t = row.item.title;
			const NSInteger mn = NppMenuItemMnemonic(row.item);
			const unichar key = (mn >= 0 && (NSUInteger)mn < t.length)
			                    ? [t characterAtIndex:(NSUInteger)mn]
			                    : (t.length ? [t characterAtIndex:0] : 0);
			if (key && toupper(key) == toupper(c))
				[matches addObject:row];
		}
		if (matches.count == 1)
		{
			[self _execute:matches.firstObject];   // Windows: unique match fires
			return;
		}
		if (matches.count > 1)
		{
			const NSInteger from = lvl.hover;
			for (NSInteger k = 1; k <= (NSInteger)lvl.rows.count; ++k)
			{
				const NSInteger idx = (from + k + (NSInteger)lvl.rows.count) % (NSInteger)lvl.rows.count;
				if ([matches containsObject:lvl.rows[(NSUInteger)idx]])
				{
					lvl.hover = idx;
					[self _showLevel:(NSInteger)_levels.count - 1];
					return;
				}
			}
		}
	}
}

- (void)_moveHover:(NSInteger)dir
{
	NppMenuLevel *lvl = _levels.lastObject;
	const NSInteger n = (NSInteger)lvl.rows.count;
	if (n == 0)
		return;
	NSInteger idx = lvl.hover < 0 ? (dir > 0 ? -1 : n) : lvl.hover;
	for (NSInteger k = 0; k < n; ++k)
	{
		idx = (idx + dir + n) % n;
		NppMenuRow *row = lvl.rows[(NSUInteger)idx];
		if (!row.separator && row.enabled)
		{
			lvl.hover = idx;
			// Windows: arrow movement never auto-opens a submenu; it only
			// closes a stale child when the hovered row has no submenu.
			if (lvl.child && !row.item.submenu)
				[self _closeChildOf:lvl];
			break;
		}
	}
	[self _showLevel:(NSInteger)_levels.count - 1];
}

// ---------------------------------------------------------------------------
// Execution + dismissal
// ---------------------------------------------------------------------------
- (void)_execute:(NppMenuRow *)row
{
	[self _closeAll];
	_done = YES;
	// The action is not sent here. -_trackMenu:...:atScreenTop:... restores the
	// parent window first and executes this item afterwards (see the teardown
	// there), so a dialog the command opens lands in front of the main window
	// instead of being buried by the restore.
	_pendingExecItem = row.item;
}

- (void)_closeAll
{
	for (NppMenuLevel *l in _levels)
		[l.window orderOut:nil];
	_done = YES;
}

// ---------------------------------------------------------------------------
// Drawing (called from the level host views)
// ---------------------------------------------------------------------------
- (void)drawLevel:(NSInteger)i
{
	// A popup that is gone has nothing left to paint. The teardown (-_trackMenu:…'s
	// tail, and -_closeAll) orders the level windows out and empties _levels, but
	// `orderOut:` does not clear a display flag the window already carries, and the
	// level's host view keeps its `levelIndex` — so AppKit can ask a dead level to
	// draw again, from its own pass, at any later moment it wants the window
	// recomposed. That is the user's report of 2026-12-13 18:37: File ▸ Open, and
	// the death is here on this line, not in the Open panel.
	//
	//   1. -[_trackMenu:…] tears down: orderOut: each level, `_levels removeAllObjects`.
	//   2. It sends the chosen row's action (the deliberate order — see the comment
	//      there: the parent must be back on top before an action spawns a window).
	//   3. -[NppCommandDispatcher fileOpen] enters -[NSOpenPanel runModal].
	//   4. The modal loop services the display the ordered-out popup still wants:
	//      -[NppMenuPopupHostView drawRect:] → -drawLevel:0 → `_levels[0]` on an
	//      empty array → `-[__NSArrayM objectAtIndexedSubscript:]` raises
	//      NSRangeException → uncaught through AppKit's draw pass → the process
	//      dies. Measured on a build without this guard: the launcher reports 133
	//      (SIGTRAP) within a second of the click, and under lldb the stop is
	//      EXC_BREAKPOINT at the throw — which is why the report said "hard crash"
	//      and named fileOpen while the panel was fine.
	//
	// The panel itself is innocent — measured: the same panel code from the same
	// build, driven without the popup's teardown race, opens and closes cleanly.
	// Every owner-drawn popup shares this paint path — the thirteen menu-bar
	// titles, the toolbar's two menus, the tab-strip and the tray popups — so the
	// guard belongs here, at the one entry, and not at the File menu.
	if (i < 0 || (NSUInteger)i >= _levels.count)
		return;

	NppMenuLevel *lvl = _levels[(NSUInteger)i];
	const NSRect b = lvl.hostView.bounds;
	const BOOL deepest = (NSUInteger)i == _levels.count - 1;

	[mpBg() setFill];
	NSRectFill(b);

	for (NppMenuRow *row in lvl.rows)
	{
		const CGFloat y = row.rect.origin.y - lvl.scroll;
		if (y + row.rect.size.height < 0 || y > b.size.height)
			continue;
		const NSRect r = NSMakeRect(0, y, b.size.width, row.rect.size.height);

		if (row.separator)
		{
			// Reference: the separator spans the full dropdown width (border
			// to border), 1px #A6A6A6.
			[mpSep() setFill];
			NSRectFill(NSMakeRect(0, NSMidY(r), b.size.width, 1));
			continue;
		}

		const BOOL hovered = deepest && lvl.hover == (NSInteger)[lvl.rows indexOfObject:row];
		const BOOL onBand = hovered && row.enabled;
		if (onBand)
		{
			[mpBand() setFill];
			NSRectFill(r);
		}
		// Windows: on the selection band everything (text, accelerator,
		// check, arrow) turns white.
		NSColor *fg = onBand ? mpTitleBoxText() : (row.enabled ? mpText() : mpDisabled());
		NSColor *glyphC = onBand ? mpTitleBoxText() : (row.enabled ? mpGlyph() : mpGlyphDis());

		// glyph column: check / radio dot / image
		const NSPoint gc = NSMakePoint(kGlyphCol() / 2.0, NSMidY(r));
		if (row.item.state == NSControlStateValueOn)
		{
			[glyphC setStroke];
			NSBezierPath *ck = [NSBezierPath bezierPath];
			[ck moveToPoint:NSMakePoint(gc.x - MpS(5), gc.y + MpS(0.5))];
			[ck lineToPoint:NSMakePoint(gc.x - MpS(1.5), gc.y + MpS(4))];
			[ck lineToPoint:NSMakePoint(gc.x + MpS(5.5), gc.y - MpS(4))];
			[ck setLineWidth:MpS(1.5)];
			[ck setLineCapStyle:NSLineCapStyleRound];
			[ck setLineJoinStyle:NSLineJoinStyleRound];
			[ck stroke];
		}
		else if (row.item.state == NSControlStateValueMixed)
		{
			[glyphC setFill];
			const CGFloat d = MpS(4);
			NSRectFill(NSMakeRect(gc.x - d / 2, gc.y - d / 2, d, d));
		}
		else if (row.item.image)
		{
			const CGFloat isz = MpS(16);
			[row.item.image drawInRect:NSMakeRect(gc.x - isz / 2, gc.y - isz / 2, isz, isz)
			                  fromRect:NSZeroRect operation:NSCompositingOperationSourceOver
			                   fraction:row.enabled ? 1.0 : 0.35];
		}

		// text (+ the Windows mnemonic underline)
		const NSAttributedString *ts = [NppMenuPopupController mnemonicString:row.item.title
		                                                              index:NppMenuItemMnemonic(row.item)
		                                                               font:[NppMenuPopupController menuFont]
		                                                              color:fg];
		[ts drawAtPoint:NSMakePoint(kGlyphCol(), NSMidY(r) - ts.size.height / 2.0)];

		// accelerator column (one fixed left edge, Windows column model)
		const BOOL hasSub = row.item.submenu != nil;
		const NSString *acc = [NppMenuPopupController windowsAcceleratorForItem:row.item];
		if (acc.length)
		{
			NSDictionary *aa = @{ NSFontAttributeName : [NppMenuPopupController menuFont],
			                            NSForegroundColorAttributeName : fg };
			[acc drawAtPoint:NSMakePoint(lvl.accelX, NSMidY(r) - [acc sizeWithAttributes:aa].height / 2.0)
			      withAttributes:aa];
		}

		// submenu arrow (right-aligned: reference puts the glyph's right edge
		// ~4.5 px from the menu's inner border)
		if (hasSub)
		{
			[glyphC setStroke];
			const CGFloat ax = b.size.width - kRightMg() - MpS(4);
			NSBezierPath *ch = [NSBezierPath bezierPath];
			[ch moveToPoint:NSMakePoint(ax, NSMidY(r) - MpS(4))];
			[ch lineToPoint:NSMakePoint(ax + MpS(4), NSMidY(r))];
			[ch lineToPoint:NSMakePoint(ax, NSMidY(r) + MpS(4))];
			[ch setLineWidth:MpS(1.5)];
			[ch setLineJoinStyle:NSLineJoinStyleRound];
			[ch stroke];
		}
	}

	// scroll buttons when the menu overflows the screen
	if (lvl.totalH > lvl.visH)
	{
		[mpBg() setFill];
		NSRectFill(NSMakeRect(0, 0, b.size.width, kScrollH()));
		NSRectFill(NSMakeRect(0, b.size.height - kScrollH(), b.size.width, kScrollH()));
		[mpGlyph() setFill];
		// up triangle
		NSBezierPath *up = [NSBezierPath bezierPath];
		[up moveToPoint:NSMakePoint(MpS(6), kScrollH() / 2 + MpS(2))];
		[up lineToPoint:NSMakePoint(b.size.width / 2, kScrollH() / 2 - MpS(2))];
		[up lineToPoint:NSMakePoint(b.size.width - MpS(6), kScrollH() / 2 + MpS(2))];
		[up closePath];
		[up fill];
		// down triangle
		NSBezierPath *dn = [NSBezierPath bezierPath];
		[dn moveToPoint:NSMakePoint(MpS(6), b.size.height - kScrollH() / 2 - MpS(2))];
		[dn lineToPoint:NSMakePoint(b.size.width / 2, b.size.height - kScrollH() / 2 + MpS(2))];
		[dn lineToPoint:NSMakePoint(b.size.width - MpS(6), b.size.height - kScrollH() / 2 - MpS(2))];
		[dn closePath];
		[dn fill];
	}

	// 1px border (square corners)
	[mpBorder() setStroke];
	const NSRect fr = NSInsetRect(b, 0.5, 0.5);
	NSBezierPath *border = [NSBezierPath bezierPathWithRect:fr];
	[border setLineWidth:1];
	[border stroke];
}

@end
